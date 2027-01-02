import Foundation

enum Simulation {
    /// Upper bound so a corrupted save or huge skip cannot spin forever.
    static let maxAdvanceSeconds: Double = 48 * 3600
    static let maxAdvanceSteps: Int = 12_000
    static let skipSearchBudget = 48
    static let skipAssignBudget = 48
    static var builderPathCache: [String: [GridPoint]] = [:]
    static let builderPathLock = NSLock()
    /// True while `skipOffline` / offline catch-up is advancing a snapshot.
    static var fastForwarding = false

    static func advance(_ state: inout GameState, delta: Double, fastForward: Bool = false) {
        guard delta.isFinite, delta > 0 else { return }
        guard state.phase == .playing || state.phase == .mapSelect else { return }
        if !state.mapLocked { return }
        DesirePaths.migrate(&state, seedLegacyIfMissing: false)

        let previousFastForward = fastForwarding
        fastForwarding = fastForward
        defer { fastForwarding = previousFastForward }

        var remaining = min(delta, maxAdvanceSeconds)
        var steps = 0
        while remaining > 0.0001 && steps < maxAdvanceSteps {
            let step = macroStep(remaining: remaining, fastForward: fastForward)
            let untilPhase = DayNightCycle.secondsUntilPhaseChange(at: state.gameTime)
            let dt = min(step, remaining, untilPhase)
            if fastForward {
                Pathfinding.beginTickBudget(skipSearchBudget)
            }
            tick(&state, dt: dt)
            if fastForward {
                Pathfinding.endTickBudget()
            }
            remaining -= dt
            steps += 1
        }
        if remaining > 0.0001 {
            // Finish leftover time without extra pathfinding so +24h / 48h catch-up always ends.
            state.gameTime += remaining
            state.villageAgeSeconds += remaining
        }
        if fastForward {
            spawnWildlifeIfNeeded(&state)
        }
        sanitize(&state)
    }

    static func macroStep(remaining: Double, fastForward: Bool = false) -> Double {
        if fastForward {
            if remaining > 600 {
                return 180
            }
            if remaining > 60 {
                return 20
            }
            return min(1.0, remaining)
        }
        if remaining > 12 * 3600 {
            return 45
        }
        if remaining > 6 * 3600 {
            return 30
        }
        if remaining > 600 {
            return 12
        }
        if remaining > 60 {
            return 2
        }
        return min(1.0, remaining)
    }

    static func tick(_ state: inout GameState, dt: Double) {
        let safeDT = dt.isFinite ? max(0, dt) : 0
        state.tick += 1
        state.gameTime += safeDT
        if state.mapLocked {
            state.villageAgeSeconds += safeDT
        }
        consumeFood(&state, dt: safeDT)
        growPopulation(&state, dt: safeDT)
        releasePausedWorkplaces(&state)
        assignWorkers(&state)
        assignDonkeys(&state)
        ForestEcology.advanceGrowth(&state.map, dt: safeDT)
        if !fastForwarding {
            tickWildlife(&state, dt: safeDT)
        }
        if !fastForwarding, state.wildlife.isEmpty || state.tick % 8 == 0 {
            spawnWildlifeIfNeeded(&state)
        }
        let civiliansAwake = VillageLife.civiliansMayWork(state)
        if civiliansAwake {
            runHunters(&state, dt: safeDT)
            runProduction(&state, dt: safeDT)
            WheatFields.tickFarms(&state, dt: safeDT)
        } else {
            parkCiviliansForNight(&state)
        }
        if !fastForwarding {
            tickFieldUnits(&state, dt: safeDT)
        }
        if civiliansAwake {
            let haulPasses = fastForwarding ? 2 : 1
            for _ in 0..<haulPasses {
                enqueueHauls(&state)
                // Finish arrived drop-off paths before new haul searches spend the tick budget.
                moveCarriers(&state, dt: safeDT)
                assignCarriers(&state)
            }
            if !fastForwarding {
                runBuilders(&state, dt: safeDT)
            }
            runConstruction(&state, dt: safeDT)
        }
        runTraining(&state, dt: safeDT)
        maybeProduceDonkeysNeed(&state)
        tickPathDecay(&state, dt: safeDT)
        if !fastForwarding {
            TutorialLogic.refresh(&state)
        }
        if state.haulQueue.count > 400 {
            state.haulQueue = Array(state.haulQueue.prefix(400))
        }
        if state.wildlife.count > VillageLife.wildlifeCap {
            state.wildlife = Array(state.wildlife.prefix(VillageLife.wildlifeCap))
        }
    }

    static func sanitize(_ state: inout GameState) {
        if !state.gameTime.isFinite || state.gameTime < 0 {
            state.gameTime = 0
        }
        if !state.villageAgeSeconds.isFinite || state.villageAgeSeconds < 0 {
            state.villageAgeSeconds = max(0, state.gameTime)
        }
        if !state.foodTimer.isFinite || state.foodTimer < 0 {
            state.foodTimer = 0
        }
        for i in state.people.indices {
            if !state.people[i].x.isFinite { state.people[i].x = 50 }
            if !state.people[i].y.isFinite { state.people[i].y = 50 }
        }
        for i in state.wildlife.indices {
            if !state.wildlife[i].x.isFinite { state.wildlife[i].x = state.wildlife[i].homeX }
            if !state.wildlife[i].y.isFinite { state.wildlife[i].y = state.wildlife[i].homeY }
            if !state.wildlife[i].wanderAngle.isFinite { state.wildlife[i].wanderAngle = 0 }
        }
        for i in state.fieldUnits.indices {
            if !state.fieldUnits[i].x.isFinite { state.fieldUnits[i].x = 50 }
            if !state.fieldUnits[i].y.isFinite { state.fieldUnits[i].y = 50 }
        }
        for i in state.buildings.indices {
            if !state.buildings[i].progress.isFinite { state.buildings[i].progress = 0 }
            if !state.buildings[i].productionProgress.isFinite { state.buildings[i].productionProgress = 0 }
            state.buildings[i].deliveredPlanks = max(0, state.buildings[i].deliveredPlanks)
            state.buildings[i].deliveredStone = max(0, state.buildings[i].deliveredStone)
        }
        state.treasury = max(0, state.treasury)
        state.donkeys = max(0, state.donkeys)
        let pathCount = DesirePaths.tileCount(for: state.map)
        if state.pathWear.count != pathCount || state.pathGrade.count != pathCount || state.pathIdle.count != pathCount {
            DesirePaths.sanitize(&state)
        }
    }

    static func tickPathDecay(_ state: inout GameState, dt: Double) {
        guard state.mapLocked else { return }
        DesirePaths.ensureStorage(&state)
        state.pathDecayElapsed += dt
        guard state.pathDecayElapsed >= Catalog.pathDecayIntervalSeconds else { return }
        DesirePaths.decayUnused(&state, elapsed: state.pathDecayElapsed)
        state.pathDecayElapsed = 0
    }

    static func consumeFood(_ state: inout GameState, dt: Double) {
        state.foodTimer += dt
        while state.foodTimer >= Catalog.foodIntervalSeconds {
            state.foodTimer -= Catalog.foodIntervalSeconds
            for i in state.people.indices {
                if eatOneMeal(&state) {
                    state.people[i].missedMeals = 0
                } else {
                    state.people[i].missedMeals += 1
                }
            }
            for _ in state.soldiers {
                if !eatOneMeal(&state) {
                    break
                }
            }
        }
    }

    static func hasFood(_ state: GameState) -> Bool {
        state.castleStorage.amount(of: .bread) + state.castleStorage.amount(of: .meat) + state.castleStorage.amount(of: .fish) > 0
    }

    static func eatOneMeal(_ state: inout GameState) -> Bool {
        for good in [Good.bread, .meat, .fish] {
            if state.castleStorage.remove(good, 1) {
                return true
            }
        }
        return false
    }

    /// Houses fill to capacity immediately. Soldiers use the separate barracks
    /// cap and never consume a civilian housing slot.
    static func growPopulation(_ state: inout GameState, dt: Double) {
        _ = dt
        fillHousing(&state)
    }

    static func fillHousing(_ state: inout GameState) {
        let cap = state.civilianCap
        guard cap > 0 else { return }
        while state.people.count < cap {
            spawnPerson(&state)
        }
        if state.people.count >= cap {
            state.houseGrowth.removeAll()
        }
    }

    static func spawnPerson(_ state: inout GameState) {
        let origin = bestCastleAccess(state) ?? GridPoint(50, 50)
        let id = state.allocatePersonID()
        state.people.append(Person(id: id, x: Double(origin.x), y: Double(origin.y)))
    }

    static func bestCastleAccess(_ state: GameState) -> GridPoint? {
        guard let castle = state.castle else { return nil }
        let mask = state.carrierBlockedMask()
        let tiles = accessTiles(for: castle, state: state)
        return tiles.max { reachableCount(from: $0, mask: mask, map: state.map) < reachableCount(from: $1, mask: mask, map: state.map) }
    }

    static func reachableCount(from start: GridPoint, mask: [Bool], map: GameMap) -> Int {
        guard map.inBounds(start), !mask[map.index(start)] else { return 0 }
        var seen: Set<GridPoint> = [start]
        var queue = [start]
        var index = 0
        while index < queue.count && seen.count < 400 {
            let current = queue[index]
            index += 1
            for neighbor in current.neighbors4 {
                guard map.inBounds(neighbor), !mask[map.index(neighbor)], seen.insert(neighbor).inserted else { continue }
                queue.append(neighbor)
            }
        }
        return seen.count
    }

    static func releasePausedWorkplaces(_ state: inout GameState) {
        for building in state.buildings where building.isPaused && building.isOperational {
            releaseWorkplaceStaff(&state, buildingID: building.id)
        }
    }

    static func assignWorkers(_ state: inout GameState) {
        let ordered = state.buildings.sorted { $0.buildOrder < $1.buildOrder }
        let living = Set(state.people.map(\.id))
        for building in ordered where building.canStaffWorkers {
            let needed = Catalog.workers(for: building.kind, level: building.level)
            guard needed > 0, let profession = building.definition.profession else { continue }
            guard let bIndex = state.buildingIndex(id: building.id) else { continue }
            state.buildings[bIndex].workerIDs.removeAll { !living.contains($0) }
            while state.buildings[bIndex].workerIDs.count < needed {
                guard let personIndex = bestIdleWorker(state: state, profession: profession) else { break }
                let personID = state.people[personIndex].id
                state.people[personIndex].profession = profession
                state.people[personIndex].buildingID = building.id
                state.buildings[bIndex].workerIDs.append(personID)
            }
        }
    }

    static func bestIdleWorker(state: GameState, profession: Profession) -> Int? {
        let idle = state.people.enumerated().filter { $0.element.isIdleCivilian }
        return idle.max { lhs, rhs in
            let l = lhs.element.experience[profession.rawValue, default: 0]
            let r = rhs.element.experience[profession.rawValue, default: 0]
            if l == r { return lhs.element.id > rhs.element.id }
            return l < r
        }?.offset
    }

    static func assignDonkeys(_ state: inout GameState) {
        let carrierIDs = state.people.filter(\.isIdleCivilian).map(\.id)
        state.assignedDonkeyPersonIDs.removeAll { !carrierIDs.contains($0) }
        for id in carrierIDs where state.assignedDonkeyPersonIDs.count < state.donkeys {
            if !state.assignedDonkeyPersonIDs.contains(id) {
                state.assignedDonkeyPersonIDs.append(id)
            }
        }
        if state.assignedDonkeyPersonIDs.count > state.donkeys {
            state.assignedDonkeyPersonIDs = Array(state.assignedDonkeyPersonIDs.prefix(state.donkeys))
        }
    }

    static func runProduction(_ state: inout GameState, dt: Double) {
        var peopleIndex: [Int: Int] = [:]
        peopleIndex.reserveCapacity(state.people.count)
        for (index, person) in state.people.enumerated() {
            peopleIndex[person.id] = index
        }
        for i in state.buildings.indices {
            guard state.buildings[i].isOperational, !state.buildings[i].isPaused else { continue }
            let def = state.buildings[i].definition
            guard !def.recipes.isEmpty else { continue }
            let workers = state.buildings[i].workerIDs
            guard !workers.isEmpty else { continue }

            let recipeIndex = min(state.selectedRecipe[state.buildings[i].id, default: state.buildings[i].recipeIndex], def.recipes.count - 1)
            let recipe = def.recipes[max(0, recipeIndex)]
            state.buildings[i].recipeIndex = max(0, recipeIndex)

            if recipe.producesDonkey {
                let carriers = state.people.filter(\.isIdleCivilian).count
                if state.donkeys >= carriers && carriers > 0 { continue }
                if carriers == 0 && state.donkeys >= Catalog.startingCivilians { continue }
            }

            let outputSpace = Catalog.bufferCapacity(base: def.outputBufferBase, level: state.buildings[i].level)
            if !recipe.outputs.isEmpty && state.buildings[i].outputBuffer.total >= outputSpace {
                continue
            }

            if !recipe.inputs.isEmpty && !state.buildings[i].inputBuffer.has(recipe.inputs) {
                continue
            }

            var speed = 0.0
            for workerID in workers {
                if let personIndex = peopleIndex[workerID], let profession = def.profession {
                    let person = state.people[personIndex]
                    let level = person.experienceLevel(for: profession)
                    speed += Catalog.experienceSpeedMultiplier(level: level) * person.efficiency
                }
            }
            speed *= Catalog.productionMultiplier(level: state.buildings[i].level)
            speed *= state.castleProductionMultiplier
            if speed <= 0 { continue }

            var cycle = recipe.cycleSeconds
            if state.buildings[i].kind == .hunter || state.buildings[i].kind == .wheatFarm {
                continue
            }
            if !def.gatherTerrain.isEmpty {
                let distance = Placement.nearestSourceDistance(building: state.buildings[i], map: state.map)
                cycle += Double(distance) * 2.0
            }

            state.buildings[i].productionProgress += (dt * speed) / cycle

            for workerID in workers {
                if let pIndex = peopleIndex[workerID], let profession = def.profession {
                    state.people[pIndex].experience[profession.rawValue, default: 0] += dt
                    if !fastForwarding {
                        animateWorker(&state, personIndex: pIndex, building: state.buildings[i], dt: dt)
                    }
                }
            }

            var completedCycles = 0
            while state.buildings[i].productionProgress >= 1 && completedCycles < 64 {
                completedCycles += 1
                let latestOutputSpace = Catalog.bufferCapacity(base: def.outputBufferBase, level: state.buildings[i].level)
                if !recipe.outputs.isEmpty && state.buildings[i].outputBuffer.total >= latestOutputSpace {
                    state.buildings[i].productionProgress = min(state.buildings[i].productionProgress, 0.999)
                    break
                }
                if !recipe.inputs.isEmpty && !state.buildings[i].inputBuffer.has(recipe.inputs) {
                    state.buildings[i].productionProgress = min(state.buildings[i].productionProgress, 0.999)
                    break
                }
                state.buildings[i].productionProgress -= 1
                completeCycle(&state, buildingIndex: i, recipe: recipe)
            }
        }
    }

    static func completeCycle(_ state: inout GameState, buildingIndex: Int, recipe: Recipe) {
        if !recipe.inputs.isEmpty {
            _ = state.buildings[buildingIndex].inputBuffer.consume(recipe.inputs)
        }
        if recipe.producesDonkey {
            state.donkeys += 1
            return
        }
        if state.buildings[buildingIndex].kind == .forester {
            plantTree(&state, near: state.buildings[buildingIndex])
            return
        }
        if state.buildings[buildingIndex].kind == .hunter {
            return
        }
        if state.buildings[buildingIndex].kind == .woodcutter {
            if !cutNearestTree(&state, near: state.buildings[buildingIndex]) {
                return
            }
        }
        for (good, amount) in recipe.outputs {
            if good == .coins {
                state.treasury += amount
            } else {
                state.buildings[buildingIndex].outputBuffer.add(good, amount)
            }
        }
    }

    @discardableResult
    static func cutNearestTree(_ state: inout GameState, near building: Building) -> Bool {
        guard let tree = ForestEcology.nearestMatureTree(on: state.map, from: building.center) else {
            return false
        }
        return ForestEcology.fell(&state.map, treeID: tree.id) != nil
    }

    static func plantTree(_ state: inout GameState, near building: Building) {
        var candidates: [GridPoint] = []
        let roads = DesirePaths.establishedTiles(state)
        if let zone = state.plantingZone(for: building.id) {
            for dy in -zone.radius...zone.radius {
                for dx in -zone.radius...zone.radius {
                    let point = GridPoint(zone.center.x + dx, zone.center.y + dy)
                    guard zone.contains(point), state.map.inBounds(point) else { continue }
                    if (state.map.terrain(at: point) == .plains || state.map.terrain(at: point) == .forest)
                        && state.building(at: point) == nil
                        && !roads.contains(point)
                        && ForestEcology.livingTrees(on: state.map, at: point).count < 3 {
                        candidates.append(point)
                    }
                }
            }
        } else {
            let origin = building.center
            for dy in -16...16 {
                for dx in -16...16 {
                    let point = GridPoint(origin.x + dx, origin.y + dy)
                    guard state.map.inBounds(point) else { continue }
                    if state.map.terrain(at: point) == .plains
                        && state.building(at: point) == nil
                        && !roads.contains(point) {
                        let adjacentForest = point.neighbors8.contains { state.map.inBounds($0) && (state.map.terrain(at: $0) == .forest || state.map.hasTree(at: $0)) }
                        if adjacentForest || building.center.manhattan(to: point) <= 12 {
                            candidates.append(point)
                        }
                    }
                }
            }
        }
        let anchor = state.plantingZone(for: building.id)?.center ?? building.center
        if let chosen = candidates.min(by: { anchor.manhattan(to: $0) < anchor.manhattan(to: $1) }) {
            _ = ForestEcology.plantSapling(&state.map, at: chosen, planted: true)
        }
    }

    static func spawnWildlifeIfNeeded(_ state: inout GameState) {
        if state.wildlife.isEmpty {
            seedWildlife(&state)
        }
        let clusters = VillageLife.forestClusters(on: state.map)
        guard !clusters.isEmpty else { return }
        var rng = SeededRNG(seed: state.map.seed &+ UInt64(state.tick) &+ 17)
        let plantedTiles = Set(state.map.treeEntities.filter { $0.planted && $0.stage == .mature }.map(\.tile))
        let clusterSets = clusters.map { Set($0) }
        var homes = state.wildlife.map { VillageLife.wildlifeHomeClusterIndex(animal: $0, clusterSets: clusterSets) }
        var counts = Array(repeating: 0, count: clusters.count)
        for home in homes {
            if let home { counts[home] += 1 }
        }
        let order = clusters.indices.sorted { lhs, rhs in
            if counts[lhs] != counts[rhs] { return counts[lhs] < counts[rhs] }
            let leftPlanted = clusters[lhs].contains { plantedTiles.contains($0) }
            let rightPlanted = clusters[rhs].contains { plantedTiles.contains($0) }
            if leftPlanted != rightPlanted { return leftPlanted && !rightPlanted }
            return lhs < rhs
        }
        for index in order {
            let cluster = clusters[index]
            if state.wildlife.count >= VillageLife.wildlifeCap {
                let plantedCluster = cluster.contains { plantedTiles.contains($0) }
                if plantedCluster && counts[index] == 0, cluster.count >= 4 {
                    if let donor = state.wildlife.indices.max(by: { lhs, rhs in
                        let left = homes[lhs] ?? -1
                        let right = homes[rhs] ?? -1
                        let leftCount = left >= 0 ? counts[left] : 0
                        let rightCount = right >= 0 ? counts[right] : 0
                        return leftCount < rightCount
                    }) {
                        let tile = cluster[rng.int(in: 0..<cluster.count)]
                        state.wildlife[donor].x = Double(tile.x) + 0.5
                        state.wildlife[donor].y = Double(tile.y) + 0.5
                        state.wildlife[donor].homeX = state.wildlife[donor].x
                        state.wildlife[donor].homeY = state.wildlife[donor].y
                        if let previous = homes[donor] { counts[previous] -= 1 }
                        homes[donor] = index
                        counts[index] += 1
                    }
                }
                continue
            }
            guard cluster.count >= 4, counts[index] < Catalog.wildlifePerForestCluster else { continue }
            let tile = cluster[rng.int(in: 0..<cluster.count)]
            let kind: WildlifeKind = rng.bool() ? .deer : .rabbit
            let id = state.allocateWildlifeID()
            let spawned = Wildlife(id: id, kind: kind, x: Double(tile.x) + 0.5, y: Double(tile.y) + 0.5)
            state.wildlife.append(spawned)
            let home = VillageLife.wildlifeHomeClusterIndex(animal: spawned, clusterSets: clusterSets)
            homes.append(home)
            if let home { counts[home] += 1 }
        }
        spawnWildlifeInPlantedForests(&state, rng: &rng)
        if state.wildlife.count > VillageLife.wildlifeCap {
            state.wildlife = Array(state.wildlife.prefix(VillageLife.wildlifeCap))
        }
    }

    static func spawnWildlifeInPlantedForests(_ state: inout GameState, rng: inout SeededRNG) {
        for cluster in VillageLife.plantedForestClusters(on: state.map) {
            guard VillageLife.shouldSpawnWildlifeInPlantedForest(cluster: cluster, wildlife: state.wildlife) else { continue }
            let tile = cluster[rng.int(in: 0..<cluster.count)]
            let kind: WildlifeKind = rng.bool() ? .deer : .rabbit
            if state.wildlife.count >= VillageLife.wildlifeCap {
                if let donor = state.wildlife.indices.max(by: { lhs, rhs in
                    VillageLife.wildlifeNear(tiles: cluster, wildlife: [state.wildlife[lhs]])
                        < VillageLife.wildlifeNear(tiles: cluster, wildlife: [state.wildlife[rhs]])
                }) {
                    state.wildlife[donor].x = Double(tile.x) + 0.5
                    state.wildlife[donor].y = Double(tile.y) + 0.5
                    state.wildlife[donor].homeX = state.wildlife[donor].x
                    state.wildlife[donor].homeY = state.wildlife[donor].y
                }
                continue
            }
            let id = state.allocateWildlifeID()
            state.wildlife.append(Wildlife(id: id, kind: kind, x: Double(tile.x) + 0.5, y: Double(tile.y) + 0.5))
        }
    }

    static func seedWildlife(_ state: inout GameState) {
        var rng = SeededRNG(seed: state.map.seed &+ 404)
        let tiles = state.map.treePoints()
        guard !tiles.isEmpty else { return }
        let count = min(18, max(6, tiles.count / 40))
        for i in 0..<count {
            let tile = tiles[rng.int(in: 0..<tiles.count)]
            let kind: WildlifeKind = i % 2 == 0 ? .deer : .rabbit
            let id = state.allocateWildlifeID()
            state.wildlife.append(Wildlife(id: id, kind: kind, x: Double(tile.x) + 0.45, y: Double(tile.y) + 0.55))
        }
    }

    static func tickWildlife(_ state: inout GameState, dt: Double) {
        var rng = SeededRNG(seed: state.map.seed &+ UInt64(max(0, state.tick)) &+ 91)
        for i in state.wildlife.indices {
            state.wildlife[i].wanderAngle += (rng.bool() ? 0.7 : -0.55) * dt
            let speed = state.wildlife[i].kind == .rabbit ? 0.85 : 0.55
            let nx = state.wildlife[i].x + cos(state.wildlife[i].wanderAngle) * speed * dt
            let ny = state.wildlife[i].y + sin(state.wildlife[i].wanderAngle) * speed * dt
            let tile = GridPoint(Int(floor(nx)), Int(floor(ny)))
            if state.map.inBounds(tile), state.map.hasTree(at: tile) || state.map.terrain(at: tile) == .forest {
                state.wildlife[i].x = nx
                state.wildlife[i].y = ny
            } else {
                state.wildlife[i].wanderAngle += .pi * 0.6
                let home = GridPoint(Int(state.wildlife[i].homeX.rounded()), Int(state.wildlife[i].homeY.rounded()))
                if state.map.inBounds(home), state.map.hasTree(at: home) {
                    state.wildlife[i].x += (state.wildlife[i].homeX - state.wildlife[i].x) * min(1, dt)
                    state.wildlife[i].y += (state.wildlife[i].homeY - state.wildlife[i].y) * min(1, dt)
                }
            }
        }
        state.wildlife.removeAll { animal in
            let tile = GridPoint(Int(floor(animal.x)), Int(floor(animal.y)))
            return !state.map.inBounds(tile) || (!state.map.hasTree(at: tile) && ForestEcology.matureClusterCount(on: state.map, around: tile, radius: 3) == 0)
        }
    }

    static func runHunters(_ state: inout GameState, dt: Double) {
        let hunterBuildings = state.buildings.filter { $0.kind == .hunter && $0.canStaffWorkers }
        for building in hunterBuildings {
            for workerID in building.workerIDs {
                if !state.hunterOutings.contains(where: { $0.personID == workerID }) {
                    state.hunterOutings.append(HunterOuting(personID: workerID, buildingID: building.id))
                }
            }
        }
        state.hunterOutings.removeAll { outing in
            !state.people.contains(where: { $0.id == outing.personID && $0.buildingID == outing.buildingID })
        }

        for i in state.hunterOutings.indices {
            tickHunter(&state, index: i, dt: dt)
        }
    }

    static func tickHunter(_ state: inout GameState, index: Int, dt: Double) {
        guard let personIndex = state.people.firstIndex(where: { $0.id == state.hunterOutings[index].personID }),
              let building = state.building(id: state.hunterOutings[index].buildingID) else { return }
        if followHunterOrder(&state, outingIndex: index, personIndex: personIndex, dt: dt) {
            return
        }
        state.hunterOutings[index].phaseTime += dt
        if let profession = building.definition.profession {
            state.people[personIndex].experience[profession.rawValue, default: 0] += dt
        }

        switch state.hunterOutings[index].phase {
        case .atLodge:
            state.people[personIndex].x = Double(building.center.x)
            state.people[personIndex].y = Double(building.center.y)
            if let prey = nearestWildlife(state, from: building.center) {
                state.hunterOutings[index].targetWildlifeID = prey.id
                state.hunterOutings[index].phase = .leavingLodge
                state.hunterOutings[index].phaseTime = 0
                assignHunterPath(&state, outingIndex: index, to: GridPoint(Int(prey.x.rounded()), Int(prey.y.rounded())))
            }
        case .leavingLodge, .stalking:
            followHunterPath(&state, outingIndex: index, personIndex: personIndex, dt: dt, speed: Catalog.hunterWalkSpeed)
            if let preyID = state.hunterOutings[index].targetWildlifeID,
               let prey = state.wildlife.first(where: { $0.id == preyID }) {
                let dist = hypot(state.people[personIndex].x - prey.x, state.people[personIndex].y - prey.y)
                if dist < 1.3 {
                    state.hunterOutings[index].phase = .hunting
                    state.hunterOutings[index].phaseTime = 0
                } else if hunterArrived(state.hunterOutings[index]) {
                    assignHunterPath(&state, outingIndex: index, to: GridPoint(Int(prey.x.rounded()), Int(prey.y.rounded())))
                    state.hunterOutings[index].phase = .stalking
                }
            } else if hunterArrived(state.hunterOutings[index]) {
                state.hunterOutings[index].phase = .returning
                assignHunterPath(&state, outingIndex: index, to: building.center)
            }
        case .hunting:
            if state.hunterOutings[index].phaseTime >= Catalog.hunterHuntSeconds {
                if let preyID = state.hunterOutings[index].targetWildlifeID {
                    state.wildlife.removeAll { $0.id == preyID }
                }
                state.hunterOutings[index].carryingGame = true
                state.hunterOutings[index].phase = .returning
                state.hunterOutings[index].phaseTime = 0
                assignHunterPath(&state, outingIndex: index, to: building.center)
            }
        case .returning:
            followHunterPath(&state, outingIndex: index, personIndex: personIndex, dt: dt, speed: Catalog.hunterWalkSpeed)
            if hunterArrived(state.hunterOutings[index]) || building.center.manhattan(to: GridPoint(Int(state.people[personIndex].x.rounded()), Int(state.people[personIndex].y.rounded()))) <= 1 {
                state.people[personIndex].x = Double(building.center.x)
                state.people[personIndex].y = Double(building.center.y)
                state.hunterOutings[index].phase = .processing
                state.hunterOutings[index].phaseTime = 0
            }
        case .processing:
            state.people[personIndex].x = Double(building.center.x)
            state.people[personIndex].y = Double(building.center.y)
            if state.hunterOutings[index].phaseTime >= Catalog.hunterProcessSeconds {
                if state.hunterOutings[index].carryingGame, let bIndex = state.buildingIndex(id: building.id) {
                    let space = Catalog.bufferCapacity(base: building.definition.outputBufferBase, level: building.level)
                    if state.buildings[bIndex].outputBuffer.total < space {
                        state.buildings[bIndex].outputBuffer.add(.meat, 1)
                    }
                }
                state.hunterOutings[index].carryingGame = false
                state.hunterOutings[index].targetWildlifeID = nil
                state.hunterOutings[index].phase = .atLodge
                state.hunterOutings[index].phaseTime = 0
            }
        }
    }

    static func nearestWildlife(_ state: GameState, from origin: GridPoint) -> Wildlife? {
        state.wildlife.min { lhs, rhs in
            origin.manhattan(to: GridPoint(Int(lhs.x.rounded()), Int(lhs.y.rounded())))
                < origin.manhattan(to: GridPoint(Int(rhs.x.rounded()), Int(rhs.y.rounded())))
        }
    }

    static func followHunterOrder(_ state: inout GameState, outingIndex: Int, personIndex: Int, dt: Double) -> Bool {
        let personID = state.people[personIndex].id
        guard let destination = state.hunterOrders[personID] else { return false }
        let here = GridPoint(Int(state.people[personIndex].x.rounded()), Int(state.people[personIndex].y.rounded()))
        if here == destination {
            state.people[personIndex].x = Double(destination.x)
            state.people[personIndex].y = Double(destination.y)
            state.hunterOrders[personID] = nil
            state.hunterOutings[outingIndex].path = []
            return true
        }
        if state.hunterOutings[outingIndex].path.last != destination {
            assignHunterPath(&state, outingIndex: outingIndex, to: destination)
        }
        let hunterTile = GridPoint(Int(state.people[personIndex].x.rounded()), Int(state.people[personIndex].y.rounded()))
        let hunterSpeed = Catalog.hunterWalkSpeed * DesirePaths.speedMultiplier(on: state, at: hunterTile)
        followHunterPath(&state, outingIndex: outingIndex, personIndex: personIndex, dt: dt, speed: hunterSpeed)
        if hunterArrived(state.hunterOutings[outingIndex]) {
            state.people[personIndex].x = Double(destination.x)
            state.people[personIndex].y = Double(destination.y)
            state.hunterOrders[personID] = nil
            state.hunterOutings[outingIndex].path = []
        }
        return true
    }

    static func assignHunterPath(_ state: inout GameState, outingIndex: Int, to goal: GridPoint) {
        let start = GridPoint(
            Int(state.people.first(where: { $0.id == state.hunterOutings[outingIndex].personID })?.x.rounded() ?? Double(goal.x)),
            Int(state.people.first(where: { $0.id == state.hunterOutings[outingIndex].personID })?.y.rounded() ?? Double(goal.y))
        )
        if fastForwarding {
            state.hunterOutings[outingIndex].path = start == goal ? [start] : [start, goal]
        } else {
            let mask = state.unitBlockedMask()
            if let path = Pathfinding.findPath(from: start, to: goal, state: state, blockedMask: mask, allowGoalBlocked: true) {
                state.hunterOutings[outingIndex].path = path
            } else {
                state.hunterOutings[outingIndex].path = [start, goal]
            }
        }
        state.hunterOutings[outingIndex].pathIndex = 0
        state.hunterOutings[outingIndex].moveProgress = 0
        DesirePaths.recordStep(&state, at: start)
    }

    static func followHunterPath(_ state: inout GameState, outingIndex: Int, personIndex: Int, dt: Double, speed: Double) {
        guard !state.hunterOutings[outingIndex].path.isEmpty else { return }
        state.hunterOutings[outingIndex].moveProgress += speed * dt
        while state.hunterOutings[outingIndex].moveProgress >= 1
            && state.hunterOutings[outingIndex].pathIndex < state.hunterOutings[outingIndex].path.count - 1 {
            state.hunterOutings[outingIndex].moveProgress -= 1
            state.hunterOutings[outingIndex].pathIndex += 1
            let stepped = state.hunterOutings[outingIndex].path[state.hunterOutings[outingIndex].pathIndex]
            DesirePaths.recordStep(&state, at: stepped)
        }
        let pose = Motion.interpolate(
            path: state.hunterOutings[outingIndex].path,
            pathIndex: state.hunterOutings[outingIndex].pathIndex,
            moveProgress: state.hunterOutings[outingIndex].moveProgress
        )
        state.people[personIndex].x = pose.x
        state.people[personIndex].y = pose.y
    }

    static func followWorldPath(
        _ state: inout GameState,
        personIndex: Int,
        path: [GridPoint],
        dt: Double,
        speed: Double
    ) {
        guard path.count >= 2 else { return }
        var remaining = max(0, speed * dt)
        var x = state.people[personIndex].x
        var y = state.people[personIndex].y
        var cursor = 0
        while cursor < path.count - 1 && remaining > 0.0001 {
            let next = path[cursor + 1]
            let dx = Double(next.x) - x
            let dy = Double(next.y) - y
            let distance = hypot(dx, dy)
            if distance <= 0.001 {
                x = Double(next.x)
                y = Double(next.y)
                DesirePaths.recordStep(&state, at: next)
                cursor += 1
                continue
            }
            if remaining >= distance {
                x = Double(next.x)
                y = Double(next.y)
                remaining -= distance
                DesirePaths.recordStep(&state, at: next)
                cursor += 1
            } else {
                x += dx / distance * remaining
                y += dy / distance * remaining
                remaining = 0
            }
        }
        state.people[personIndex].x = x
        state.people[personIndex].y = y
    }

    static func hunterArrived(_ outing: HunterOuting) -> Bool {
        outing.path.isEmpty || outing.pathIndex >= max(0, outing.path.count - 1)
    }

    static func tickFieldUnits(_ state: inout GameState, dt: Double) {
        for i in state.fieldUnits.indices {
            guard let destination = state.fieldUnits[i].destination else { continue }
            if state.fieldUnits[i].path.isEmpty {
                let start = GridPoint(Int(state.fieldUnits[i].x.rounded()), Int(state.fieldUnits[i].y.rounded()))
                let mask = state.unitBlockedMask()
                if let path = Pathfinding.findPath(from: start, to: destination, state: state, blockedMask: mask, allowGoalBlocked: true) {
                    state.fieldUnits[i].path = path
                } else {
                    state.fieldUnits[i].destination = nil
                    continue
                }
                state.fieldUnits[i].pathIndex = 0
                state.fieldUnits[i].moveProgress = 0
                DesirePaths.recordStep(&state, at: start)
            }
            let stealth = state.fieldUnits[i].kind == .scout && state.fieldUnits[i].stealth
            let base = stealth ? Catalog.scoutStealthSpeed : (state.fieldUnits[i].kind == .scout ? Catalog.scoutWalkSpeed : Catalog.soldierWalkSpeed)
            let tile = GridPoint(Int(state.fieldUnits[i].x.rounded()), Int(state.fieldUnits[i].y.rounded()))
            let speed = base * DesirePaths.speedMultiplier(on: state, at: tile)
            state.fieldUnits[i].moveProgress += speed * dt
            while state.fieldUnits[i].moveProgress >= 1 && state.fieldUnits[i].pathIndex < state.fieldUnits[i].path.count - 1 {
                state.fieldUnits[i].moveProgress -= 1
                state.fieldUnits[i].pathIndex += 1
                let stepped = state.fieldUnits[i].path[state.fieldUnits[i].pathIndex]
                DesirePaths.recordStep(&state, at: stepped)
            }
            let pose = Motion.interpolate(
                path: state.fieldUnits[i].path,
                pathIndex: state.fieldUnits[i].pathIndex,
                moveProgress: state.fieldUnits[i].moveProgress
            )
            state.fieldUnits[i].x = pose.x
            state.fieldUnits[i].y = pose.y
            if pose.moving {
                state.fieldUnits[i].facing = pose.facing
            }
            if state.fieldUnits[i].pathIndex >= max(0, state.fieldUnits[i].path.count - 1) {
                state.fieldUnits[i].destination = nil
                state.fieldUnits[i].path = []
            }
        }
    }

    static func animateWorker(_ state: inout GameState, personIndex: Int, building: Building, dt: Double) {
        let before = GridPoint(
            Int(state.people[personIndex].x.rounded()),
            Int(state.people[personIndex].y.rounded())
        )
        let outing = VillageLife.workerOuting(
            person: state.people[personIndex],
            building: building,
            map: state.map,
            state: state
        )
        state.people[personIndex].x = outing.x
        state.people[personIndex].y = outing.y
        if outing.moving {
            let after = GridPoint(Int(outing.x.rounded()), Int(outing.y.rounded()))
            if after != before {
                recordWorkerTravel(&state, building: building, from: before, to: after)
            }
        }
        _ = dt
    }

    /// Stamp every outing tile crossed this tick so a long frame cannot skip
    /// meadow wear between the previous tile and the new one.
    static func recordWorkerTravel(_ state: inout GameState, building: Building, from: GridPoint, to: GridPoint) {
        guard let source = VillageLife.workTarget(building: building, map: state.map) else {
            DesirePaths.recordStep(&state, at: to)
            return
        }
        let path = VillageLife.workerRoute(from: building.center, to: source, map: state.map, state: state)
        if let startIndex = path.firstIndex(of: from), let endIndex = path.firstIndex(of: to), startIndex != endIndex {
            if startIndex < endIndex {
                for index in (startIndex + 1)...endIndex {
                    DesirePaths.recordStep(&state, at: path[index])
                }
            } else {
                for index in endIndex..<startIndex {
                    DesirePaths.recordStep(&state, at: path[index])
                }
            }
            return
        }
        DesirePaths.recordStep(&state, at: to)
    }

    static func nearestSourcePoint(building: Building, map: GameMap) -> GridPoint? {
        if building.kind == .hunter {
            let candidates = map.treePoints()
            return map.nearestPoint(from: building.center, matching: { _ in true }, candidates: candidates)
        }
        return VillageLife.workTarget(building: building, map: map)
    }

    static func parkCiviliansForNight(_ state: inout GameState) {
        for i in state.people.indices {
            if let buildingID = state.people[i].buildingID, let building = state.building(id: buildingID) {
                state.people[i].x = Double(building.center.x)
                state.people[i].y = Double(building.center.y)
            } else if let castle = state.castle {
                state.people[i].x = Double(castle.center.x)
                state.people[i].y = Double(castle.center.y)
            }
        }
        for i in state.hunterOutings.indices {
            state.hunterOutings[i].phase = .atLodge
            state.hunterOutings[i].phaseTime = 0
        }
    }

    static func runBuilders(_ state: inout GameState, dt: Double) {
        let assignments = VillageLife.builderAssignments(in: state)
        let mask = state.carrierBlockedMask()
        for assignment in assignments {
            guard let index = state.people.firstIndex(where: { $0.id == assignment.personID }) else { continue }
            guard let site = state.building(id: assignment.buildingID) else { continue }
            let slot = assignments.filter { $0.buildingID == site.id }.firstIndex(where: { $0.personID == assignment.personID }) ?? 0
            let pose = VillageLife.builderPose(personID: assignment.personID, slot: slot, site: site, state: state)
            let before = GridPoint(Int(state.people[index].x.rounded()), Int(state.people[index].y.rounded()))
            let target = GridPoint(Int(pose.x.rounded()), Int(pose.y.rounded()))
            let walkableStart = nearestWalkable(to: before, mask: mask, map: state.map) ?? before
            let walkableGoal = nearestWalkable(to: target, mask: mask, map: state.map) ?? target
            let cacheKey = "\(assignment.personID):\(walkableStart.x),\(walkableStart.y):\(walkableGoal.x),\(walkableGoal.y):\(state.occupancySignature):\(state.pathCostGeneration)"
            let failKey = "builder:\(assignment.personID):\(site.id):\(walkableGoal.x),\(walkableGoal.y)"
            PathSearchMemo.syncWalkability(state.occupancySignature)
            let path: [GridPoint]?
            builderPathLock.lock()
            let cachedBuilderPath = builderPathCache[cacheKey]
            builderPathLock.unlock()
            if let cachedBuilderPath {
                path = cachedBuilderPath.isEmpty ? nil : cachedBuilderPath
            } else if PathSearchMemo.isCoolingDown(failKey, gameTime: state.gameTime) {
                path = nil
            } else if let found = Pathfinding.findPath(from: walkableStart, to: walkableGoal, state: state, blockedMask: mask, allowGoalBlocked: true) {
                builderPathLock.lock()
                if builderPathCache.count > 300 {
                    builderPathCache.removeAll(keepingCapacity: true)
                }
                builderPathCache[cacheKey] = found
                builderPathLock.unlock()
                path = found
            } else {
                if !Pathfinding.lastSearchSkippedBudget {
                    builderPathLock.lock()
                    builderPathCache[cacheKey] = []
                    builderPathLock.unlock()
                    PathSearchMemo.rememberFailure(failKey, gameTime: state.gameTime)
                }
                path = nil
            }
            if let path, path.count >= 2 {
                let tile = GridPoint(Int(state.people[index].x.rounded()), Int(state.people[index].y.rounded()))
                let speed = Catalog.carrierSpeedFoot * DesirePaths.speedMultiplier(on: state, at: tile)
                followWorldPath(&state, personIndex: index, path: path, dt: dt, speed: speed)
            } else {
                let dx = pose.x - state.people[index].x
                let dy = pose.y - state.people[index].y
                let distance = hypot(dx, dy)
                if distance <= 0.18 {
                    state.people[index].x = pose.x
                    state.people[index].y = pose.y
                    continue
                }
                let tile = GridPoint(Int(state.people[index].x.rounded()), Int(state.people[index].y.rounded()))
                let speed = Catalog.carrierSpeedFoot * DesirePaths.speedMultiplier(on: state, at: tile)
                let step = min(distance, speed * dt)
                state.people[index].x += dx / distance * step
                state.people[index].y += dy / distance * step
            }
            let after = GridPoint(Int(state.people[index].x.rounded()), Int(state.people[index].y.rounded()))
            if after != before {
                DesirePaths.recordStep(&state, at: after)
            }
        }
    }

    static func enqueueHauls(_ state: inout GameState) {
        pruneConstructionHauls(&state)
        enqueueConstructionHauls(&state)

        let incoming = pendingIncomingIndex(state)
        var haulKeys = haulKeySet(state)
        let producers = producerIndex(state)
        let consumers = consumerIndex(state)

        // Building inputs from warehouse or producers
        for building in state.buildings where building.isOperational && !building.isPaused {
            let def = building.definition
            guard !def.recipes.isEmpty else { continue }
            let recipe = def.recipes[min(building.recipeIndex, def.recipes.count - 1)]
            let cap = Catalog.bufferCapacity(base: max(def.inputBufferBase, 20), level: building.level)
            for (good, needed) in recipe.inputs {
                let have = building.inputBuffer.amount(of: good) + (incoming[building.id]?[good] ?? 0)
                if have < needed && building.inputBuffer.total < cap {
                    if let producerID = producers[good]?.first(where: { $0 != building.id }) {
                        enqueueIfNeeded(&state, good: good, amount: 1, from: producerID, to: building.id, purpose: .buildingInput, existing: &haulKeys)
                    } else if state.castleStorage.amount(of: good) > 0 {
                        enqueueIfNeeded(&state, good: good, amount: 1, from: state.castle?.id, to: building.id, purpose: .buildingInput, existing: &haulKeys)
                    }
                }
            }
        }

        // Outputs to consumers or warehouse
        let granaryID = state.buildings.first(where: { $0.isOperational && $0.kind == .granary })?.id
        let castleID = state.castle?.id
        for building in state.buildings where building.isOperational {
            for good in Good.warehouseGoods {
                let amount = building.outputBuffer.amount(of: good)
                guard amount > 0 else { continue }
                if let consumerID = consumers[good]?.first(where: { $0 != building.id }) {
                    enqueueIfNeeded(&state, good: good, amount: 1, from: building.id, to: consumerID, purpose: .buildingInput, existing: &haulKeys)
                } else if let granaryID {
                    enqueueIfNeeded(&state, good: good, amount: 1, from: building.id, to: granaryID, purpose: .warehouse, existing: &haulKeys)
                } else if let castleID {
                    enqueueIfNeeded(&state, good: good, amount: 1, from: building.id, to: castleID, purpose: .warehouse, existing: &haulKeys)
                }
            }
        }
    }

    static func producerIndex(_ state: GameState) -> [Good: [Int]] {
        var index: [Good: [Int]] = [:]
        for building in state.buildings where building.isOperational {
            for good in Good.warehouseGoods where building.outputBuffer.amount(of: good) > 0 {
                index[good, default: []].append(building.id)
            }
        }
        return index
    }

    static func consumerIndex(_ state: GameState) -> [Good: [Int]] {
        var index: [Good: [Int]] = [:]
        for building in state.buildings where building.isOperational {
            let def = building.definition
            guard !def.recipes.isEmpty else { continue }
            let recipe = def.recipes[min(building.recipeIndex, def.recipes.count - 1)]
            let cap = Catalog.bufferCapacity(base: max(def.inputBufferBase, 20), level: building.level)
            guard building.inputBuffer.total < cap else { continue }
            for (good, needed) in recipe.inputs where needed > 0 {
                index[good, default: []].append(building.id)
            }
        }
        return index
    }

    /// Fill the highest-priority site first so spare carriers do not leak materials to later sites
    /// while the #1 building still needs goods that are in stock.
    static func enqueueConstructionHauls(_ state: inout GameState) {
        var reserved: [Good: Int] = [:]
        for building in BuildQueue.queuedBuildings(state) {
            enqueueConstructionGood(&state, building: building, good: .planks, reserved: &reserved)
            enqueueConstructionGood(&state, building: building, good: .stone, reserved: &reserved)
        }
    }

    static func enqueueConstructionGood(_ state: inout GameState, building: Building, good: Good, reserved: inout [Good: Int]) {
        let needed = good == .planks ? building.neededPlanks : building.neededStone
        let delivered = good == .planks ? building.deliveredPlanks : building.deliveredStone
        var pending = pendingIncoming(state, buildingID: building.id, good: good)
        while delivered + pending < needed {
            let available = state.castleStorage.amount(of: good) - reserved[good, default: 0]
            guard available > 0 else { break }
            let id = state.allocateHaulID()
            state.haulQueue.append(
                HaulRequest(
                    id: id,
                    good: good,
                    amount: 1,
                    fromBuildingID: nil,
                    toBuildingID: building.id,
                    purpose: .construction,
                    createdTick: state.tick
                )
            )
            pending += 1
            reserved[good, default: 0] += 1
        }
    }

    static func pruneConstructionHauls(_ state: inout GameState) {
        var buildingsByID: [Int: Building] = [:]
        buildingsByID.reserveCapacity(state.buildings.count)
        for building in state.buildings {
            buildingsByID[building.id] = building
        }
        state.haulQueue.removeAll { request in
            guard request.purpose == .construction else { return false }
            guard let buildingID = request.toBuildingID, let building = buildingsByID[buildingID], building.isQueuedConstruction else {
                return true
            }
            if request.good == .planks {
                return building.deliveredPlanks >= building.neededPlanks
            }
            if request.good == .stone {
                return building.deliveredStone >= building.neededStone
            }
            return true
        }
    }

    static func pendingIncoming(_ state: GameState, buildingID: Int, good: Good) -> Int {
        pendingIncomingIndex(state)[buildingID]?[good] ?? 0
    }

    static func pendingIncomingIndex(_ state: GameState) -> [Int: [Good: Int]] {
        var index: [Int: [Good: Int]] = [:]
        for request in state.haulQueue {
            guard let buildingID = request.toBuildingID else { continue }
            index[buildingID, default: [:]][request.good, default: 0] += request.amount
        }
        for task in state.carrierTasks {
            guard let buildingID = task.toBuildingID else { continue }
            guard let good = task.good else { continue }
            index[buildingID, default: [:]][good, default: 0] += task.amount
        }
        return index
    }

    static func haulKeySet(_ state: GameState) -> Set<String> {
        var keys = Set<String>()
        for request in state.haulQueue {
            keys.insert(haulKey(good: request.good, from: request.fromBuildingID, to: request.toBuildingID, purpose: request.purpose))
        }
        for task in state.carrierTasks {
            guard let good = task.good else { continue }
            keys.insert(haulKey(good: good, from: task.fromBuildingID, to: task.toBuildingID, purpose: task.purpose))
        }
        return keys
    }

    static func haulKey(good: Good, from: Int?, to: Int?, purpose: HaulPurpose) -> String {
        "\(good.rawValue):\(from ?? -1):\(to ?? -1):\(purpose.rawValue)"
    }

    static func producer(of good: Good, in state: GameState, excluding: Int) -> Building? {
        state.buildings.first { $0.id != excluding && $0.isOperational && $0.outputBuffer.amount(of: good) > 0 }
    }

    static func consumer(of good: Good, in state: GameState, excluding: Int) -> Building? {
        state.buildings.first { building in
            guard building.id != excluding, building.isOperational else { return false }
            let def = building.definition
            guard !def.recipes.isEmpty else { return false }
            let recipe = def.recipes[min(building.recipeIndex, def.recipes.count - 1)]
            let cap = Catalog.bufferCapacity(base: max(def.inputBufferBase, 20), level: building.level)
            return recipe.inputs[good, default: 0] > 0 && building.inputBuffer.total < cap
        }
    }

    static func enqueueIfNeeded(_ state: inout GameState, good: Good, amount: Int, from: Int?, to: Int?, purpose: HaulPurpose) {
        var existing = haulKeySet(state)
        enqueueIfNeeded(&state, good: good, amount: amount, from: from, to: to, purpose: purpose, existing: &existing)
    }

    static func enqueueIfNeeded(
        _ state: inout GameState,
        good: Good,
        amount: Int,
        from: Int?,
        to: Int?,
        purpose: HaulPurpose,
        existing: inout Set<String>
    ) {
        let key = haulKey(good: good, from: from, to: to, purpose: purpose)
        if existing.contains(key) { return }
        existing.insert(key)
        let id = state.allocateHaulID()
        state.haulQueue.append(HaulRequest(id: id, good: good, amount: amount, fromBuildingID: from, toBuildingID: to, purpose: purpose, createdTick: state.tick))
    }

    static func assignCarriers(_ state: inout GameState) {
        let busy = Set(state.carrierTasks.map(\.personID))
        var idle = state.people.filter { $0.isIdleCivilian && !busy.contains($0.id) }
        let mask = state.carrierBlockedMask()
        var deferred: [HaulRequest] = []
        let rankingBuildings = state.buildings
        state.haulQueue.sort { lhs, rhs in
            BuildQueue.haulRanksHigher(lhs, rhs, buildings: rankingBuildings)
        }
        var assignedThisTick = 0
        let assignBudget = fastForwarding ? skipAssignBudget : Pathfinding.tickSearchBudget
        while !idle.isEmpty && !state.haulQueue.isEmpty {
            if Pathfinding.tickBudgetExhausted || assignedThisTick >= assignBudget {
                deferred.append(contentsOf: state.haulQueue)
                state.haulQueue.removeAll()
                break
            }
            let request = state.haulQueue.removeFirst()
            if request.purpose == .construction, !constructionGoodAvailable(state, good: request.good) {
                deferred.append(request)
                continue
            }
            let person = idle.removeFirst()
            let start = GridPoint(Int(person.x.rounded()), Int(person.y.rounded()))
            let walkableStart = nearestWalkable(to: start, mask: mask, map: state.map) ?? start
            guard let path = pathToBuilding(from: walkableStart, buildingID: request.fromBuildingID ?? state.castle?.id, state: state, mask: mask) else {
                idle.insert(person, at: 0)
                deferred.append(request)
                if Pathfinding.tickBudgetExhausted {
                    deferred.append(contentsOf: state.haulQueue)
                    state.haulQueue.removeAll()
                    break
                }
                continue
            }
            let hasDonkey = state.assignedDonkeyPersonIDs.contains(person.id)
            let capacity = hasDonkey ? Catalog.carrierCapacityDonkey : Catalog.carrierCapacityFoot
            DesirePaths.recordStep(&state, at: walkableStart)
            assignedThisTick += 1
            state.carrierTasks.append(
                CarrierTask(
                    personID: person.id,
                    requestID: request.id,
                    good: request.good,
                    amount: min(capacity, request.amount),
                    path: path,
                    pathIndex: 0,
                    phase: .toPickup,
                    fromBuildingID: request.fromBuildingID,
                    toBuildingID: request.toBuildingID,
                    purpose: request.purpose,
                    hasDonkey: hasDonkey,
                    moveProgress: 0
                )
            )
        }
        state.haulQueue.append(contentsOf: deferred)
    }

    static func nearestWalkable(to target: GridPoint, mask: [Bool], map: GameMap) -> GridPoint? {
        if map.inBounds(target), !mask[map.index(target)] {
            return target
        }
        for radius in 1...10 {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    let point = GridPoint(target.x + dx, target.y + dy)
                    if map.inBounds(point), !mask[map.index(point)] {
                        return point
                    }
                }
            }
        }
        return nil
    }

    static func pathToBuilding(from start: GridPoint, buildingID: Int?, state: GameState, mask: [Bool]) -> [GridPoint]? {
        guard let buildingID, let building = state.building(id: buildingID) else { return nil }
        let tiles = accessTiles(for: building, state: state).sorted { start.manhattan(to: $0) < start.manhattan(to: $1) }
        if fastForwarding {
            if let tile = tiles.first {
                return start == tile ? [start] : [start, tile]
            }
            return nil
        }
        PathSearchMemo.syncWalkability(state.occupancySignature)
        for tile in tiles.prefix(3) {
            if Pathfinding.tickBudgetExhausted { return nil }
            let failKey = "haul:\(start.x),\(start.y):\(buildingID):\(tile.x),\(tile.y)"
            if PathSearchMemo.isCoolingDown(failKey, gameTime: state.gameTime) {
                continue
            }
            if let path = Pathfinding.findPath(from: start, to: tile, state: state, blockedMask: mask, allowGoalBlocked: true) {
                return path
            }
            if Pathfinding.lastSearchSkippedBudget {
                return nil
            }
            PathSearchMemo.rememberFailure(failKey, gameTime: state.gameTime)
        }
        return nil
    }

    static func pickupPoint(for request: HaulRequest, state: GameState) -> GridPoint? {
        if let from = request.fromBuildingID, let building = state.building(id: from) {
            return accessTile(for: building, state: state)
        }
        if let castle = state.castle {
            return accessTile(for: castle, state: state)
        }
        return nil
    }

    static func dropoffPoint(for task: CarrierTask, state: GameState) -> GridPoint? {
        if let to = task.toBuildingID, let building = state.building(id: to) {
            return accessTile(for: building, state: state)
        }
        if let castle = state.castle {
            return accessTile(for: castle, state: state)
        }
        return nil
    }

    static func accessTile(for building: Building, state: GameState) -> GridPoint? {
        accessTiles(for: building, state: state).first
    }

    static func accessTiles(for building: Building, state: GameState) -> [GridPoint] {
        let mask = state.carrierBlockedMask()
        var candidates: [GridPoint] = []
        var seen: Set<GridPoint> = []
        for tile in building.tiles {
            for neighbor in tile.neighbors4 {
                if state.map.inBounds(neighbor), !mask[state.map.index(neighbor)], seen.insert(neighbor).inserted {
                    candidates.append(neighbor)
                }
            }
            if building.kind == .gate && state.map.inBounds(tile) && seen.insert(tile).inserted {
                candidates.append(tile)
            }
        }
        return candidates
    }

    static func moveCarriers(_ state: inout GameState, dt: Double) {
        var peopleIndex: [Int: Int] = [:]
        peopleIndex.reserveCapacity(state.people.count)
        for (index, person) in state.people.enumerated() {
            peopleIndex[person.id] = index
        }
        for i in state.carrierTasks.indices {
            let taskBefore = state.carrierTasks[i]
            let tile: GridPoint
            if taskBefore.path.indices.contains(taskBefore.pathIndex) {
                tile = taskBefore.path[taskBefore.pathIndex]
            } else if let personIndex = peopleIndex[taskBefore.personID] {
                let person = state.people[personIndex]
                tile = GridPoint(Int(person.x.rounded()), Int(person.y.rounded()))
            } else {
                tile = GridPoint(50, 50)
            }
            let base = taskBefore.hasDonkey ? Catalog.carrierSpeedDonkey : Catalog.carrierSpeedFoot
            let speed = base * DesirePaths.speedMultiplier(on: state, at: tile)
            if fastForwarding {
                state.carrierTasks[i].pathIndex = max(0, state.carrierTasks[i].path.count - 1)
                state.carrierTasks[i].moveProgress = 0
                if let end = state.carrierTasks[i].path.last {
                    DesirePaths.recordStep(&state, at: end)
                }
            } else {
                state.carrierTasks[i].moveProgress += speed * dt
                while state.carrierTasks[i].moveProgress >= 1 && state.carrierTasks[i].pathIndex < state.carrierTasks[i].path.count - 1 {
                    state.carrierTasks[i].moveProgress -= 1
                    state.carrierTasks[i].pathIndex += 1
                    let stepped = state.carrierTasks[i].path[state.carrierTasks[i].pathIndex]
                    DesirePaths.recordStep(&state, at: stepped)
                }
            }
            let task = state.carrierTasks[i]
            if let personIndex = peopleIndex[task.personID] {
                let pose = Motion.interpolate(path: task.path, pathIndex: task.pathIndex, moveProgress: task.moveProgress)
                state.people[personIndex].x = pose.x
                state.people[personIndex].y = pose.y
                state.people[personIndex].experience[Profession.carrier.rawValue, default: 0] += dt
            }
        }

        var finished: [Int] = []
        let mask = state.carrierBlockedMask()
        for i in state.carrierTasks.indices {
            let task = state.carrierTasks[i]
            let arrived = task.pathIndex >= max(0, task.path.count - 1)
            guard arrived else { continue }
            if task.phase == .toPickup {
                if Pathfinding.tickBudgetExhausted {
                    continue
                }
                if pickupCargo(&state, taskIndex: i) {
                    if let drop = dropoffPoint(for: state.carrierTasks[i], state: state) {
                        let current = state.carrierTasks[i].path.last ?? drop
                        let start = Pathfinding.nearestWalkable(to: current, from: current, map: state.map, blockedMask: mask) ?? current
                        if let path = pathToBuilding(from: start, buildingID: state.carrierTasks[i].toBuildingID ?? state.castle?.id, state: state, mask: mask) {
                            state.carrierTasks[i].path = path
                            state.carrierTasks[i].pathIndex = 0
                            state.carrierTasks[i].phase = .toDropoff
                            state.carrierTasks[i].moveProgress = 0
                            DesirePaths.recordStep(&state, at: start)
                        } else if Pathfinding.lastSearchSkippedBudget || Pathfinding.tickBudgetExhausted {
                            if let good = state.carrierTasks[i].good {
                                if let from = state.carrierTasks[i].fromBuildingID, let bIndex = state.buildingIndex(id: from),
                                   state.buildings[bIndex].kind != .castle && state.buildings[bIndex].kind != .granary {
                                    state.buildings[bIndex].outputBuffer.add(good, state.carrierTasks[i].amount)
                                } else {
                                    state.castleStorage.add(good, state.carrierTasks[i].amount)
                                }
                            }
                            continue
                        } else {
                            if let good = state.carrierTasks[i].good {
                                state.castleStorage.add(good, state.carrierTasks[i].amount)
                            }
                            finished.append(i)
                        }
                    } else {
                        if let good = state.carrierTasks[i].good {
                            state.castleStorage.add(good, state.carrierTasks[i].amount)
                        }
                        finished.append(i)
                    }
                } else {
                    finished.append(i)
                }
            } else if task.phase == .toDropoff {
                dropCargo(&state, taskIndex: i)
                finished.append(i)
            }
        }
        for index in finished.reversed() {
            state.carrierTasks.remove(at: index)
        }
    }

    static func pickupCargo(_ state: inout GameState, taskIndex: Int) -> Bool {
        let task = state.carrierTasks[taskIndex]
        guard let good = task.good else { return false }
        var taken = 0
        if task.purpose == .construction || (task.fromBuildingID == state.castle?.id && task.purpose == .buildingInput) {
            let available = state.castleStorage.amount(of: good)
            taken = min(task.amount, available)
            if taken > 0 { _ = state.castleStorage.remove(good, taken) }
        } else if let from = task.fromBuildingID, let bIndex = state.buildingIndex(id: from) {
            if state.buildings[bIndex].kind == .castle || state.buildings[bIndex].kind == .granary {
                let available = state.castleStorage.amount(of: good)
                taken = min(task.amount, available)
                if taken > 0 { _ = state.castleStorage.remove(good, taken) }
            } else {
                let available = state.buildings[bIndex].outputBuffer.amount(of: good)
                taken = min(task.amount, available)
                if taken > 0 { _ = state.buildings[bIndex].outputBuffer.remove(good, taken) }
            }
        }
        if taken <= 0 { return false }
        state.carrierTasks[taskIndex].amount = taken
        return true
    }

    static func dropCargo(_ state: inout GameState, taskIndex: Int) {
        let task = state.carrierTasks[taskIndex]
        guard let good = task.good, task.amount > 0 else { return }
        guard let to = task.toBuildingID, let bIndex = state.buildingIndex(id: to) else {
            state.castleStorage.add(good, task.amount)
            return
        }
        switch task.purpose {
        case .construction:
            if good == .planks {
                state.buildings[bIndex].deliveredPlanks += task.amount
            } else if good == .stone {
                state.buildings[bIndex].deliveredStone += task.amount
            }
        case .buildingInput:
            state.buildings[bIndex].inputBuffer.add(good, task.amount)
        case .warehouse:
            state.castleStorage.add(good, task.amount)
        }
    }

    static func runConstruction(_ state: inout GameState, dt: Double) {
        var builderPool = max(1, state.idleCivilians.count)
        let efficiency = state.people.map(\.efficiency).min() ?? 1
        for site in BuildQueue.queuedBuildings(state) {
            guard let i = state.buildingIndex(id: site.id) else { continue }
            guard state.buildings[i].materialsReady else { continue }
            let assigned = min(3, builderPool)
            guard assigned > 0 else { continue }
            builderPool -= assigned
            let duration = max(1, constructionDuration(state.buildings[i]))
            let builderFactor = min(3.0, 0.5 + Double(assigned) * 0.15)
            state.buildings[i].progress += (dt * builderFactor * efficiency) / duration
            if state.buildings[i].progress >= 1 {
                finishConstruction(&state, index: i)
            }
        }
        for i in state.buildings.indices where state.buildings[i].phase == .demolishing {
            let duration = max(1, constructionDuration(state.buildings[i]) * 0.5)
            state.buildings[i].progress += dt / duration
            if state.buildings[i].progress >= 1 {
                finishDemolition(&state, index: i)
                return
            }
        }
    }

    static func constructionDuration(_ building: Building) -> Double {
        if building.phase == .upgrading {
            return Catalog.upgradeCost(for: building.kind, toLevel: building.level + 1).seconds
        }
        return building.definition.constructionSeconds
    }

    static func finishConstruction(_ state: inout GameState, index: Int) {
        let wasUpgrade = state.buildings[index].phase == .upgrading
        if wasUpgrade {
            state.buildings[index].level += 1
        }
        state.buildings[index].phase = .active
        state.buildings[index].progress = 1
        state.buildings[index].investedPlanks += state.buildings[index].neededPlanks
        state.buildings[index].investedStone += state.buildings[index].neededStone
        let hp = Catalog.battleHP(for: state.buildings[index].kind, level: state.buildings[index].level)
        state.buildings[index].maxHP = hp
        state.buildings[index].hp = hp
        if wasUpgrade {
            DesirePaths.paveAroundUpgradedBuilding(&state, building: state.buildings[index])
        }
        DesirePaths.seedBuildingApron(&state, building: state.buildings[index])
        if state.buildings[index].kind == .wheatFarm {
            WheatFields.ensureDefaultZone(&state, farm: state.buildings[index])
        }
        fillHousing(&state)
        TutorialLogic.refresh(&state)
    }

    static func finishDemolition(_ state: inout GameState, index: Int) {
        let building = state.buildings[index]
        let refundPlanks = building.investedPlanks / 2
        let refundStone = building.investedStone / 2
        state.castleStorage.add(.planks, refundPlanks)
        state.castleStorage.add(.stone, refundStone)
        releaseWorkers(&state, buildingID: building.id)
        state.houseGrowth.removeValue(forKey: building.id)
        state.buildings.remove(at: index)
        DesirePaths.seedAllBuildingAprons(&state)
    }

    static func constructionGoodAvailable(_ state: GameState, good: Good) -> Bool {
        state.castleStorage.amount(of: good) > 0
    }

    static func releaseWorkers(_ state: inout GameState, buildingID: Int) {
        for i in state.people.indices where state.people[i].buildingID == buildingID {
            state.people[i].buildingID = nil
            state.people[i].profession = nil
            state.hunterOrders[state.people[i].id] = nil
        }
    }

    static func releaseWorkplaceStaff(_ state: inout GameState, buildingID: Int) {
        releaseWorkers(&state, buildingID: buildingID)
        if let index = state.buildingIndex(id: buildingID) {
            state.buildings[index].workerIDs.removeAll()
        }
        state.hunterOutings.removeAll { $0.buildingID == buildingID }
    }

    static func runTraining(_ state: inout GameState, dt: Double) {
        for i in state.training.indices {
            state.training[i].remaining -= dt
        }
        let finished = state.training.filter { $0.remaining <= 0 }
        state.training.removeAll { $0.remaining <= 0 }
        for job in finished {
            if state.soldiers.count < state.militaryCap {
                let id = state.allocateSoldierID()
                state.soldiers.append(Soldier(id: id, kind: job.unit))
                let spawn = state.building(id: job.barracksID)?.center ?? state.castle?.center ?? GridPoint(50, 50)
                let fieldID = state.allocateFieldUnitID()
                state.fieldUnits.append(
                    FieldUnit(
                        id: fieldID,
                        kind: FieldUnitKind(unit: job.unit),
                        x: Double(spawn.x) + 0.4,
                        y: Double(spawn.y) + 1.1,
                        soldierID: id
                    )
                )
            }
        }
        TutorialLogic.refresh(&state)
    }

    static func maybeProduceDonkeysNeed(_ state: inout GameState) {
        _ = state
    }

    static func refreshAfterRelocation(_ state: inout GameState, buildingID: Int, previousTiles: Set<GridPoint>) {
        guard let building = state.building(id: buildingID) else { return }
        let mask = state.carrierBlockedMask()
        let newCenter = building.center

        for i in state.people.indices {
            if state.people[i].buildingID == buildingID {
                state.people[i].x = Double(newCenter.x)
                state.people[i].y = Double(newCenter.y)
                continue
            }
            let current = GridPoint(Int(state.people[i].x.rounded()), Int(state.people[i].y.rounded()))
            if previousTiles.contains(current) || state.isCarrierBlocked(current) {
                if let walkable = nearestWalkable(to: current, mask: mask, map: state.map) {
                    state.people[i].x = Double(walkable.x)
                    state.people[i].y = Double(walkable.y)
                } else if let access = bestCastleAccess(state) {
                    state.people[i].x = Double(access.x)
                    state.people[i].y = Double(access.y)
                }
            }
        }

        DesirePaths.seedBuildingApron(&state, building: building)
        if building.kind == .castle, let access = bestCastleAccess(state) {
            for i in state.people.indices where state.people[i].isIdleCivilian {
                let current = GridPoint(Int(state.people[i].x.rounded()), Int(state.people[i].y.rounded()))
                let nearOldCastle = previousTiles.contains(current)
                    || previousTiles.contains { current.manhattan(to: $0) <= 8 }
                if nearOldCastle {
                    state.people[i].x = Double(access.x)
                    state.people[i].y = Double(access.y)
                }
            }
        }

        for i in state.carrierTasks.indices {
            let task = state.carrierTasks[i]
            let involvesMoved = task.fromBuildingID == buildingID
                || task.toBuildingID == buildingID
                || (building.kind == .castle && (task.fromBuildingID == nil || task.toBuildingID == nil))
            guard involvesMoved else { continue }
            guard let person = state.people.first(where: { $0.id == task.personID }) else { continue }
            let startPoint = GridPoint(Int(person.x.rounded()), Int(person.y.rounded()))
            let walkableStart = nearestWalkable(to: startPoint, mask: mask, map: state.map) ?? startPoint
            let targetID: Int?
            if task.phase == .toPickup {
                targetID = task.fromBuildingID ?? state.castle?.id
            } else {
                targetID = task.toBuildingID ?? state.castle?.id
            }
            if let path = pathToBuilding(from: walkableStart, buildingID: targetID, state: state, mask: mask) {
                state.carrierTasks[i].path = path
                state.carrierTasks[i].pathIndex = 0
                state.carrierTasks[i].moveProgress = 0
            }
        }
    }
}
