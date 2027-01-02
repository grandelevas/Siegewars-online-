import Foundation

/// Civilian village activity used by simulation, visuals, and tests.
/// Night pauses production, hauling, and construction; military systems stay live.
public enum VillageLife {
    public static let buildersPerSite = 3
    public static let wildlifeCap = 48
    public static let maxFullSkeletonUnits = 28
    public static let closeAnimationDistanceMeters = 46.0
    public static let farAnimationDistanceMeters = 78.0
    /// Quaternius donkey bind pose faces +Z, matching `World3D.yawFacing`.
    public static let donkeyYawOffset: Double = 0

    private static let pathCacheLock = NSLock()
    private static var workerPathCache: [String: [GridPoint]] = [:]
    private static var workTargetCache: [String: GridPoint?] = [:]

    public static func invalidateWorkTargetCache() {
        pathCacheLock.lock()
        workTargetCache.removeAll(keepingCapacity: true)
        workerPathCache.removeAll(keepingCapacity: true)
        pathCacheLock.unlock()
    }

    public static func civiliansAreSleeping(at gameTime: Double) -> Bool {
        DayNightCycle.phase(at: gameTime) == .night
    }

    public static func civiliansMayWork(_ state: GameState) -> Bool {
        !civiliansAreSleeping(at: state.gameTime)
    }

    /// Civilians housed in this building. Castle quarters fill first, then houses
    /// in build order. Soldiers never count as sleeping residents.
    public static func civilianResidents(in building: Building, state: GameState) -> Int {
        guard building.isOperational, building.kind.isCivilianHousing else { return 0 }
        var remaining = state.people.count
        let housing = state.buildings
            .filter { $0.isOperational && $0.kind.isCivilianHousing }
            .sorted { lhs, rhs in
                if lhs.kind == .castle && rhs.kind != .castle { return true }
                if rhs.kind == .castle && lhs.kind != .castle { return false }
                if lhs.buildOrder != rhs.buildOrder { return lhs.buildOrder < rhs.buildOrder }
                return lhs.id < rhs.id
            }
        for candidate in housing {
            let capacity = Catalog.housing(for: candidate.kind, level: candidate.level)
            let assigned = min(capacity, remaining)
            if candidate.id == building.id {
                return assigned
            }
            remaining -= assigned
            if remaining <= 0 { return 0 }
        }
        return 0
    }

    public static func workAction(for profession: Profession?) -> VisualAction {
        switch profession {
        case .woodcutter: return .chop
        case .forester: return .plant
        case .fisher: return .fish
        case .farmer: return .harvest
        case .waterCarrier: return .water
        case .stonemason, .coalMiner, .ironMiner, .goldMiner: return .mine
        case .builder: return .build
        case .hunter: return .hunt
        default: return .work
        }
    }

    public static func clipName(for action: VisualAction, moving: Bool, cargo: Good?) -> String {
        if moving {
            if action == .stealth { return "CrouchWalk" }
            if cargo != nil || action == .carryGame { return "Carry" }
            return "Walk"
        }
        switch action {
        case .stealth: return "CrouchIdle"
        case .chop, .mine: return "Chop"
        case .plant: return "Plant"
        case .hunt: return "BowShoot"
        case .carryGame: return "Carry"
        case .fish, .harvest: return "Harvest"
        case .water: return "Water"
        case .build, .work: return "Build"
        case .walk: return cargo != nil ? "Carry" : "Walk"
        case .idle, .graze, .hop, .sleep: return cargo != nil ? "Carry" : "Idle"
        }
    }

    public static func carriedGood(for task: CarrierTask) -> Good? {
        task.phase == .toDropoff ? task.good : nil
    }

    public static func shorelineTile(near origin: GridPoint, map: GameMap) -> GridPoint? {
        let water = map.points(of: .water)
        guard let nearestWater = map.nearestPoint(from: origin, matching: { _ in true }, candidates: water) else {
            return nil
        }
        var best: GridPoint?
        var bestDistance = Int.max
        for radius in 0...4 {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    let point = GridPoint(nearestWater.x + dx, nearestWater.y + dy)
                    guard map.inBounds(point) else { continue }
                    let terrain = map.terrain(at: point)
                    guard terrain != .water, terrain.isWalkableForCarrier || terrain == .plains || terrain == .forest else { continue }
                    let adjacentWater = point.neighbors8.contains { map.inBounds($0) && map.terrain(at: $0) == .water }
                    guard adjacentWater || radius == 0 else { continue }
                    let distance = origin.manhattan(to: point)
                    if distance < bestDistance {
                        bestDistance = distance
                        best = point
                    }
                }
            }
            if best != nil { return best }
        }
        return best
    }

    public static func workerOuting(
        person: Person,
        building: Building,
        map: GameMap
    ) -> (x: Double, y: Double, facing: Double, moving: Bool, action: VisualAction) {
        workerOuting(person: person, building: building, map: map, state: nil)
    }

    public static func workerOuting(
        person: Person,
        building: Building,
        map: GameMap,
        state: GameState?
    ) -> (x: Double, y: Double, facing: Double, moving: Bool, action: VisualAction) {
        let homeX = Double(building.center.x)
        let homeY = Double(building.center.y)
        let progress = min(1, max(0, building.productionProgress))
        guard let source = workTarget(building: building, map: map) else {
            return (homeX, homeY, 0, false, workAction(for: person.profession))
        }
        let path = workerPath(from: building.center, to: source, map: map, state: state)
        let sourceX = Double(source.x)
        let sourceY = Double(source.y)
        let outbound = atan2(sourceY - homeY, sourceX - homeX)
        if progress < 0.42 {
            let t = progress / 0.42
            let pose = poseAlong(path: path, t: t)
            return (pose.x, pose.y, pose.facing, true, .walk)
        }
        if progress < 0.62 {
            return (sourceX, sourceY, outbound, false, workAction(for: person.profession))
        }
        let t = (progress - 0.62) / 0.38
        let pose = poseAlong(path: path, t: 1 - t)
        return (pose.x, pose.y, pose.facing, true, .walk)
    }

    static func workerRoute(from start: GridPoint, to goal: GridPoint, map: GameMap, state: GameState?) -> [GridPoint] {
        workerPath(from: start, to: goal, map: map, state: state)
    }

    private static func workerPath(from start: GridPoint, to goal: GridPoint, map: GameMap, state: GameState?) -> [GridPoint] {
        let key = "\(map.seed):\(start.x),\(start.y):\(goal.x),\(goal.y):\(state?.occupancySignature ?? "0"):\(state?.pathCostGeneration ?? 0)"
        pathCacheLock.lock()
        if let cached = workerPathCache[key] {
            pathCacheLock.unlock()
            return cached
        }
        pathCacheLock.unlock()
        let failKey = "worker:\(start.x),\(start.y):\(goal.x),\(goal.y)"
        if let state {
            PathSearchMemo.syncWalkability(state.occupancySignature)
            if PathSearchMemo.isCoolingDown(failKey, gameTime: state.gameTime) {
                return [start, goal]
            }
        }
        let mask: [Bool]
        if let state {
            mask = state.unitBlockedMask()
        } else {
            var built = Array(repeating: false, count: map.size * map.size)
            for i in map.terrain.indices {
                built[i] = !map.terrain[i].isWalkableForUnit
            }
            mask = built
        }
        let path: [GridPoint]
        let found: [GridPoint]?
        if let state {
            found = Pathfinding.findPath(from: start, to: goal, state: state, blockedMask: mask, allowGoalBlocked: true)
        } else {
            found = Pathfinding.findPath(from: start, to: goal, map: map, blockedMask: mask, allowGoalBlocked: true)
        }
        if let found, found.count >= 2 {
            path = found
        } else if Pathfinding.lastSearchSkippedBudget {
            return [start, goal]
        } else {
            if let state {
                PathSearchMemo.rememberFailure(failKey, gameTime: state.gameTime)
            }
            path = [start, goal]
        }
        pathCacheLock.lock()
        if workerPathCache.count > 400 {
            workerPathCache.removeAll(keepingCapacity: true)
        }
        workerPathCache[key] = path
        pathCacheLock.unlock()
        return path
    }

    private static func poseAlong(path: [GridPoint], t: Double) -> (x: Double, y: Double, facing: Double) {
        guard path.count >= 2 else {
            let point = path.first ?? GridPoint(0, 0)
            return (Double(point.x), Double(point.y), 0)
        }
        let clamped = min(1, max(0, t))
        let segments = path.count - 1
        let scaled = clamped * Double(segments)
        let index = min(segments - 1, Int(scaled))
        let local = scaled - Double(index)
        let from = path[index]
        let to = path[index + 1]
        let x = Double(from.x) + Double(to.x - from.x) * local
        let y = Double(from.y) + Double(to.y - from.y) * local
        return (x, y, atan2(Double(to.y - from.y), Double(to.x - from.x)))
    }

    public static func workTarget(building: Building, map: GameMap) -> GridPoint? {
        let key = "\(map.seed):\(building.id):\(building.kind.rawValue):\(building.origin.x),\(building.origin.y)"
        pathCacheLock.lock()
        if workTargetCache.keys.contains(key) {
            let cached = workTargetCache[key] ?? nil
            pathCacheLock.unlock()
            return cached
        }
        pathCacheLock.unlock()
        let found: GridPoint?
        if building.kind == .fisher || building.kind == .waterworks {
            found = shorelineTile(near: building.center, map: map)
        } else if building.kind == .woodcutter || building.kind == .forester {
            found = ForestEcology.nearestMatureTree(on: map, from: building.center)?.tile
        } else {
            let wanted = Catalog.definition(for: building.kind).gatherTerrain
            guard !wanted.isEmpty else { return nil }
            let candidates = wanted.flatMap { map.points(of: $0) }
            found = map.nearestPoint(from: building.center, matching: { _ in true }, candidates: candidates)
        }
        pathCacheLock.lock()
        if workTargetCache.count > 300 {
            workTargetCache.removeAll(keepingCapacity: true)
        }
        workTargetCache[key] = found
        pathCacheLock.unlock()
        return found
    }

    public static func builderAssignments(in state: GameState) -> [BuilderAssignment] {
        guard civiliansMayWork(state) else { return [] }
        let busy = Set(state.carrierTasks.map(\.personID))
        var pool = state.idleCivilians.filter { !busy.contains($0.id) }.map(\.id)
        var result: [BuilderAssignment] = []
        for site in BuildQueue.queuedBuildings(state) where site.materialsReady {
            let assigned = min(buildersPerSite, pool.count)
            guard assigned > 0 else { break }
            for slot in 0..<assigned {
                let personID = pool.removeFirst()
                let pose = builderPose(personID: personID, slot: slot, site: site, state: state)
                result.append(
                    BuilderAssignment(
                        personID: personID,
                        buildingID: site.id,
                        x: pose.x,
                        y: pose.y,
                        facing: pose.facing,
                        moving: pose.moving,
                        action: pose.moving ? .walk : .build
                    )
                )
            }
        }
        return result
    }

    public static func builderPose(
        personID: Int,
        slot: Int,
        site: Building,
        state: GameState
    ) -> (x: Double, y: Double, facing: Double, moving: Bool) {
        let angle = Double((personID + slot * 3) % 8) * (.pi / 4)
        let radius = 1.15 + Double(slot) * 0.18
        let targetX = Double(site.center.x) + cos(angle) * radius
        let targetY = Double(site.center.y) + sin(angle) * radius
        guard let person = state.people.first(where: { $0.id == personID }) else {
            return (targetX, targetY, angle, false)
        }
        let dx = targetX - person.x
        let dy = targetY - person.y
        let distance = hypot(dx, dy)
        if distance > 0.18 {
            return (targetX, targetY, atan2(dy, dx), true)
        }
        return (targetX, targetY, angle + .pi, false)
    }

    public static func plantedForestClusters(on map: GameMap) -> [[GridPoint]] {
        let planted = map.treeEntities.filter { $0.planted && $0.stage == .mature }
        let key = "\(map.seed):\(map.treeEntities.count):\(planted.count)"
        plantedClusterLock.lock()
        if plantedClusterCacheKey == key {
            let hit = plantedClusterCache
            plantedClusterLock.unlock()
            return hit
        }
        plantedClusterLock.unlock()
        let built = forestClusters(from: Set(planted.map(\.tile)))
        plantedClusterLock.lock()
        plantedClusterCacheKey = key
        plantedClusterCache = built
        plantedClusterLock.unlock()
        return built
    }

    public static func forestClusters(on map: GameMap) -> [[GridPoint]] {
        let mature = map.treeEntities.filter { $0.stage == .mature }
        let key = "\(map.seed):\(map.treeEntities.count):\(mature.count)"
        clusterLock.lock()
        if clusterCacheKey == key {
            let hit = clusterCache
            clusterLock.unlock()
            return hit
        }
        clusterLock.unlock()
        let built = forestClusters(from: Set(mature.map(\.tile)))
        clusterLock.lock()
        clusterCacheKey = key
        clusterCache = built
        clusterLock.unlock()
        return built
    }

    private static let clusterLock = NSLock()
    private static var clusterCacheKey = ""
    private static var clusterCache: [[GridPoint]] = []
    private static let plantedClusterLock = NSLock()
    private static var plantedClusterCacheKey = ""
    private static var plantedClusterCache: [[GridPoint]] = []

    private static func forestClusters(from mature: Set<GridPoint>) -> [[GridPoint]] {
        var remaining = mature
        var clusters: [[GridPoint]] = []
        while let start = remaining.first {
            var cluster: [GridPoint] = []
            var queue = [start]
            remaining.remove(start)
            var index = 0
            while index < queue.count {
                let current = queue[index]
                index += 1
                cluster.append(current)
                for neighbor in current.neighbors8 where remaining.contains(neighbor) {
                    remaining.remove(neighbor)
                    queue.append(neighbor)
                }
            }
            clusters.append(cluster)
        }
        return clusters
    }

    public static func wildlifeHomeClusterIndex(animal: Wildlife, clusters: [[GridPoint]]) -> Int? {
        wildlifeHomeClusterIndex(animal: animal, clusterSets: clusters.map { Set($0) })
    }

    static func wildlifeHomeClusterIndex(animal: Wildlife, clusterSets: [Set<GridPoint>]) -> Int? {
        let home = GridPoint(Int(animal.homeX.rounded()), Int(animal.homeY.rounded()))
        for (index, tiles) in clusterSets.enumerated() {
            for dy in -3...3 {
                for dx in -3...3 {
                    if abs(dx) + abs(dy) > 3 { continue }
                    if tiles.contains(GridPoint(home.x + dx, home.y + dy)) {
                        return index
                    }
                }
            }
        }
        return nil
    }

    public static func shouldSpawnWildlife(
        cluster: [GridPoint],
        wildlife: [Wildlife],
        clusters: [[GridPoint]],
        clusterIndex: Int
    ) -> Bool {
        guard cluster.count >= 4 else { return false }
        guard wildlife.count < wildlifeCap else { return false }
        let clusterSets = clusters.map { Set($0) }
        let local = wildlife.filter { wildlifeHomeClusterIndex(animal: $0, clusterSets: clusterSets) == clusterIndex }.count
        return local < Catalog.wildlifePerForestCluster
    }

    public static func wildlifeNear(tiles: [GridPoint], wildlife: [Wildlife], radius: Int = 3) -> Int {
        wildlife.filter { animal in
            let home = GridPoint(Int(animal.homeX.rounded()), Int(animal.homeY.rounded()))
            return tiles.contains { $0.manhattan(to: home) <= radius }
        }.count
    }

    public static func shouldSpawnWildlifeInPlantedForest(cluster: [GridPoint], wildlife: [Wildlife]) -> Bool {
        guard cluster.count >= 4 else { return false }
        return wildlifeNear(tiles: cluster, wildlife: wildlife) < Catalog.wildlifePerForestCluster
    }

    public static func animationLOD(
        distanceMeters: Double,
        inFrustum: Bool,
        rankAmongVisible: Int
    ) -> AnimationLOD {
        if !inFrustum || distanceMeters > farAnimationDistanceMeters {
            return .frozen
        }
        if distanceMeters > closeAnimationDistanceMeters || rankAmongVisible >= maxFullSkeletonUnits {
            return .throttled
        }
        return .full
    }
}

public struct BuilderAssignment: Equatable, Sendable {
    public var personID: Int
    public var buildingID: Int
    public var x: Double
    public var y: Double
    public var facing: Double
    public var moving: Bool
    public var action: VisualAction

    public init(
        personID: Int,
        buildingID: Int,
        x: Double,
        y: Double,
        facing: Double,
        moving: Bool,
        action: VisualAction
    ) {
        self.personID = personID
        self.buildingID = buildingID
        self.x = x
        self.y = y
        self.facing = facing
        self.moving = moving
        self.action = action
    }
}

public enum AnimationLOD: String, Sendable, Equatable {
    case full
    case throttled
    case frozen
}

public enum CarriedGoodVisual {
    public static func propKey(for good: Good) -> String {
        switch good {
        case .logs: return "carry/logs"
        case .planks: return "carry/planks"
        case .stone: return "carry/stone"
        case .wheat: return "carry/wheat"
        case .flour: return "carry/flour"
        case .bread: return "carry/bread"
        case .water: return "carry/water"
        case .pig: return "carry/pig"
        case .meat: return "carry/meat"
        case .fish: return "carry/fish"
        case .coal: return "carry/coal"
        case .ironOre: return "carry/ironOre"
        case .goldOre: return "carry/goldOre"
        case .iron: return "carry/iron"
        case .gold: return "carry/gold"
        case .sword: return "carry/sword"
        case .spear: return "carry/spear"
        case .bow: return "carry/bow"
        case .shield: return "carry/shield"
        case .armor: return "carry/armor"
        case .lightArmor: return "carry/lightArmor"
        case .arrows: return "carry/arrows"
        case .coins: return "carry/coins"
        }
    }

    public static func rgb(for good: Good) -> (r: Double, g: Double, b: Double) {
        switch good {
        case .logs: return (0.45, 0.28, 0.12)
        case .planks: return (0.72, 0.52, 0.28)
        case .stone: return (0.55, 0.54, 0.50)
        case .wheat: return (0.86, 0.74, 0.28)
        case .flour: return (0.92, 0.88, 0.74)
        case .bread: return (0.78, 0.52, 0.22)
        case .water: return (0.28, 0.52, 0.82)
        case .pig: return (0.86, 0.62, 0.62)
        case .meat: return (0.72, 0.22, 0.22)
        case .fish: return (0.42, 0.62, 0.78)
        case .coal: return (0.16, 0.16, 0.18)
        case .ironOre: return (0.48, 0.32, 0.28)
        case .goldOre: return (0.72, 0.58, 0.18)
        case .iron: return (0.62, 0.64, 0.68)
        case .gold: return (0.92, 0.76, 0.22)
        case .sword: return (0.78, 0.80, 0.84)
        case .spear: return (0.62, 0.48, 0.28)
        case .bow: return (0.52, 0.34, 0.16)
        case .shield: return (0.42, 0.28, 0.16)
        case .armor: return (0.50, 0.52, 0.56)
        case .lightArmor: return (0.66, 0.58, 0.40)
        case .arrows: return (0.58, 0.42, 0.22)
        case .coins: return (0.88, 0.72, 0.18)
        }
    }
}
