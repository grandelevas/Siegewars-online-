import Foundation

public final class GameEngine: @unchecked Sendable {
    public internal(set) var state: GameState
    public var battle: BattleState?
    public var scout: ScoutState?
    public let matchmaking: OnlineMatchmakingService

    public init(state: GameState = .newGame(), matchmaking: OnlineMatchmakingService = SandboxMatchmakingService()) {
        self.state = state
        self.matchmaking = matchmaking
    }

    public func rerollMap() {
        guard !state.mapLocked else { return }
        let seed = state.map.seed &+ 1 &+ UInt64(Date().timeIntervalSince1970 * 1000)
        state.map = MapGenerator.generate(seed: seed == 0 ? 1 : seed)
        state.statusMessage = "Wylosowano nowy układ mapy."
    }

    @discardableResult
    public func placeCastle(at origin: GridPoint) -> PlacementError? {
        if let error = Placement.validate(kind: .castle, origin: origin, rotation: 0, state: state) {
            return error
        }
        let id = state.allocateBuildingID()
        var castle = Building(
            id: id,
            kind: .castle,
            origin: origin,
            rotation: 0,
            level: 1,
            phase: .active,
            progress: 1,
            neededPlanks: 0,
            neededStone: 0,
            investedPlanks: 200,
            investedStone: 150,
            buildOrder: 0
        )
        castle.hp = Catalog.battleHP(for: .castle, level: 1)
        castle.maxHP = castle.hp
        state.buildings.append(castle)
        DesirePaths.seedBuildingApron(&state, building: castle)
        state.mapLocked = true
        state.phase = .playing
        state.castleStorage = Inventory(Catalog.starterGoods)
        state.treasury = Catalog.starterCoins
        for _ in 0..<Catalog.startingCivilians {
            Simulation.spawnPerson(&state)
        }
        if Catalog.tutorialEnabled {
            state.tutorial.step = .buildWoodcutter
        } else {
            state.tutorial.dismissed = true
            state.tutorial.step = .completed
        }
        state.statusMessage = "Zamek postawiony. Możesz od razu przesunąć go przyciskiem Układ."
        state.villageAgeSeconds = 0
        state.lastSavedAt = Date()
        spawnStartingScout()
        Simulation.seedWildlife(&state)
        DesirePaths.ensureStorage(&state)
        return nil
    }

    public func spawnStartingScout() {
        guard state.castle != nil else { return }
        if state.fieldUnits.contains(where: { $0.kind == .scout }) { return }
        let origin = state.castle?.center ?? GridPoint(50, 50)
        let spawn = Pathfinding.nearestWalkable(
            to: GridPoint(origin.x, origin.y + 4),
            from: origin,
            map: state.map,
            blocked: { state.isUnitBlocked($0) }
        ) ?? GridPoint(origin.x, origin.y + 4)
        let id = state.allocateFieldUnitID()
        state.fieldUnits.append(FieldUnit(id: id, kind: .scout, x: Double(spawn.x), y: Double(spawn.y)))
    }

    public func selectFieldUnit(id: Int?) {
        // Selection lives in the session; kept for API symmetry.
        _ = id
    }

    @discardableResult
    public func commandFieldUnit(id: Int, to target: GridPoint) -> GridPoint? {
        guard let index = state.fieldUnits.firstIndex(where: { $0.id == id }) else { return nil }
        guard let resolved = UnitOrders.resolveDestination(tap: target, map: state.map, blocked: { state.isUnitBlocked($0) }) else {
            return nil
        }
        var start = GridPoint(Int(state.fieldUnits[index].x.rounded()), Int(state.fieldUnits[index].y.rounded()))
        if state.isUnitBlocked(start) {
            start = Pathfinding.nearestWalkable(to: start, from: start, map: state.map, blocked: { state.isUnitBlocked($0) }) ?? start
        }
        let mask = state.unitBlockedMask()
        guard Pathfinding.findPath(from: start, to: resolved, state: state, blockedMask: mask, allowGoalBlocked: true) != nil else {
            return nil
        }
        state.fieldUnits[index].destination = resolved
        state.fieldUnits[index].path = []
        state.statusMessage = "\(state.fieldUnits[index].kind.polishName) rusza na wskazane pole."
        return resolved
    }

    @discardableResult
    public func commandHunter(id: Int, to target: GridPoint) -> GridPoint? {
        guard let person = state.people.first(where: { $0.id == id && $0.profession == .hunter }) else { return nil }
        guard let resolved = UnitOrders.resolveDestination(tap: target, map: state.map, blocked: { state.isUnitBlocked($0) }) else {
            return nil
        }
        let start = GridPoint(Int(person.x.rounded()), Int(person.y.rounded()))
        let mask = state.unitBlockedMask()
        guard Pathfinding.findPath(from: start, to: resolved, state: state, blockedMask: mask, allowGoalBlocked: true) != nil else {
            return nil
        }
        state.hunterOrders[id] = resolved
        state.statusMessage = "Myśliwy rusza na wskazane pole."
        return resolved
    }

    public func toggleScoutStealth(id: Int) {
        guard let index = state.fieldUnits.firstIndex(where: { $0.id == id && $0.kind == .scout }) else { return }
        state.fieldUnits[index].stealth.toggle()
        state.statusMessage = state.fieldUnits[index].stealth ? "Zwiadowca skrada się." : "Zwiadowca idzie normalnie."
    }

    public func scoutIsHidden(_ unit: FieldUnit) -> Bool {
        Tactics.isHiddenInForest(map: state.map, x: unit.x, y: unit.y)
    }

    public func unitHasAmbushCover(_ unit: FieldUnit) -> Bool {
        let tile = GridPoint(Int(unit.x.rounded()), Int(unit.y.rounded()))
        return state.map.inBounds(tile) && state.map.terrain(at: tile).providesAmbushCover
    }

    public func setPlantingZone(buildingID: Int, center: GridPoint) -> Bool {
        guard let building = state.building(id: buildingID), building.kind == .forester || building.kind == .wheatFarm else { return false }
        guard state.map.inBounds(center) else { return false }
        state.plantingZones.removeAll { $0.buildingID == buildingID }
        let radius = building.kind == .wheatFarm ? Catalog.farmZoneRadius : Catalog.plantingZoneRadius
        state.plantingZones.append(PlantingZone(buildingID: buildingID, center: center, radius: radius))
        if building.kind == .wheatFarm {
            state.statusMessage = "Rolnik obsieje pole wokół (\(center.x), \(center.y))."
        } else {
            state.statusMessage = "Leśniczy posadzi las wokół (\(center.x), \(center.y))."
        }
        return true
    }

    public var isEnemyWaveActive: Bool {
        state.phase == .battling || battle != nil
    }

    public func canEditVillageLayout() -> Bool {
        state.mapLocked && !isEnemyWaveActive
    }

    public func layoutEditBlockReason() -> String? {
        if !state.mapLocked { return "Najpierw postaw zamek." }
        if isEnemyWaveActive { return "Nie można przesuwać budynków podczas ataku wroga." }
        return nil
    }

    @discardableResult
    public func moveBuilding(id: Int, to origin: GridPoint, rotation: Int? = nil) -> RelocationError? {
        if isEnemyWaveActive { return .combatActive }
        guard state.mapLocked else { return .castleRequired }
        guard let index = state.buildingIndex(id: id) else { return .unknownBuilding }

        let building = state.buildings[index]
        let nextRotation = Relocation.normalizedRotation(rotation ?? building.rotation)
        if let error = Relocation.validate(building: building, origin: origin, rotation: nextRotation, state: state) {
            return error
        }

        if building.origin == origin && building.rotation == nextRotation {
            state.statusMessage = "\(building.kind.polishName) zostaje na swoim miejscu."
            return nil
        }

        let previousTiles = Set(building.tiles)
        state.buildings[index].origin = origin
        state.buildings[index].rotation = nextRotation
        Simulation.refreshAfterRelocation(&state, buildingID: id, previousTiles: previousTiles)
        if WallLink.isConnector(building.kind) {
            WallLink.refreshWallRotations(&state)
        }
        TutorialLogic.refresh(&state)
        state.statusMessage = "Przesunięto: \(building.kind.polishName)."
        return nil
    }

    @discardableResult
    public func placeBuilding(kind: BuildingKind, origin: GridPoint, rotation: Int) -> PlacementError? {
        if kind == .castle {
            return placeCastle(at: origin)
        }
        if let error = Placement.validate(kind: kind, origin: origin, rotation: rotation, state: state) {
            return error
        }
        let def = Catalog.definition(for: kind)
        let id = state.allocateBuildingID()
        state.buildCounter += 1
        let building = Building(
            id: id,
            kind: kind,
            origin: origin,
            rotation: ((rotation % 4) + 4) % 4,
            neededPlanks: def.planksCost,
            neededStone: def.stoneCost,
            buildOrder: state.buildCounter
        )
        state.buildings.append(building)
        BuildQueue.normalizeRanks(&state)
        if WallLink.isConnector(kind) {
            WallLink.refreshWallRotations(&state)
        }
        state.statusMessage = "Plac budowy: \(def.polishName)."
        TutorialLogic.refresh(&state)
        return nil
    }

    /// Queues every valid wall segment on a start-to-end run. Blocked tiles are
    /// skipped; materials stay proportional to the segments that were placed.
    @discardableResult
    public func placeWallLine(from start: GridPoint, to end: GridPoint) -> PlacementError? {
        let plan = WallLine.plan(from: start, to: end, state: state)
        guard plan.isValid else {
            if let blocked = plan.blockedTiles.first {
                return Placement.validate(kind: .wall, origin: blocked, rotation: 0, state: state) ?? .occupied
            }
            return .occupied
        }
        guard plan.hasEnoughStone(in: state) else {
            return .insufficientResources
        }
        let def = Catalog.definition(for: .wall)
        var occupied = state.occupiedTiles()
        var placed = 0
        for tile in plan.validTiles {
            guard occupied.insert(tile).inserted else { continue }
            let id = state.allocateBuildingID()
            state.buildCounter += 1
            state.buildings.append(
                Building(
                    id: id,
                    kind: .wall,
                    origin: tile,
                    rotation: 0,
                    neededPlanks: def.planksCost,
                    neededStone: def.stoneCost,
                    buildOrder: state.buildCounter
                )
            )
            placed += 1
        }
        if placed == 0 {
            return .occupied
        }
        BuildQueue.normalizeRanks(&state)
        WallLink.refreshWallRotations(&state)
        state.statusMessage = placed == 1
            ? "Plac budowy: Mur."
            : "Plac budowy: Mur ×\(placed)."
        TutorialLogic.refresh(&state)
        return nil
    }

    public func buildQueue() -> [Building] {
        BuildQueue.queuedBuildings(state)
    }

    @discardableResult
    public func setBuildPriority(buildingID: Int, priority: Int) -> Bool {
        guard let index = state.buildingIndex(id: buildingID), state.buildings[index].isQueuedConstruction else {
            return false
        }
        state.buildings[index].buildPriority = priority
        BuildQueue.normalizeRanks(&state)
        state.statusMessage = "Priorytet: \(state.buildings[index].kind.polishName)."
        return true
    }

    @discardableResult
    public func raiseBuildPriority(buildingID: Int) -> Bool {
        BuildQueue.moveUp(buildingID: buildingID, state: &state)
    }

    @discardableResult
    public func lowerBuildPriority(buildingID: Int) -> Bool {
        BuildQueue.moveDown(buildingID: buildingID, state: &state)
    }

    @discardableResult
    public func moveBuildUp(buildingID: Int) -> Bool {
        BuildQueue.moveUp(buildingID: buildingID, state: &state)
    }

    @discardableResult
    public func moveBuildDown(buildingID: Int) -> Bool {
        BuildQueue.moveDown(buildingID: buildingID, state: &state)
    }

    @discardableResult
    public func jumpBuildToFront(buildingID: Int) -> Bool {
        BuildQueue.jumpToFront(buildingID: buildingID, state: &state)
    }

    @discardableResult
    public func setHighBuildPriority(buildingID: Int) -> Bool {
        jumpBuildToFront(buildingID: buildingID)
    }

    public func cancelConstruction(buildingID: Int) {
        guard let index = state.buildingIndex(id: buildingID) else { return }
        let building = state.buildings[index]
        guard building.phase == .constructing || building.phase == .upgrading else { return }
        state.castleStorage.add(.planks, building.deliveredPlanks)
        state.castleStorage.add(.stone, building.deliveredStone)
        if building.phase == .constructing {
            Simulation.releaseWorkers(&state, buildingID: buildingID)
            state.buildings.remove(at: index)
        } else {
            state.buildings[index].phase = .active
            state.buildings[index].progress = 1
            state.buildings[index].deliveredPlanks = 0
            state.buildings[index].deliveredStone = 0
            state.buildings[index].neededPlanks = 0
            state.buildings[index].neededStone = 0
        }
        state.carrierTasks.removeAll { $0.toBuildingID == buildingID }
        state.haulQueue.removeAll { $0.toBuildingID == buildingID }
        state.statusMessage = "Anulowano i zwrócono doniesione materiały."
    }

    @discardableResult
    public func upgrade(buildingID: Int) -> Bool {
        guard let index = state.buildingIndex(id: buildingID) else { return false }
        let building = state.buildings[index]
        guard building.phase == .active, building.level < building.definition.maxLevel else { return false }
        let cost = Catalog.upgradeCost(for: building.kind, toLevel: building.level + 1)
        state.buildings[index].phase = .upgrading
        state.buildings[index].progress = 0
        state.buildings[index].deliveredPlanks = 0
        state.buildings[index].deliveredStone = 0
        state.buildings[index].neededPlanks = cost.planks
        state.buildings[index].neededStone = cost.stone
        Simulation.releaseWorkers(&state, buildingID: buildingID)
        state.buildings[index].isPaused = false
        BuildQueue.normalizeRanks(&state)
        state.statusMessage = "Ulepszanie: \(building.kind.polishName)."
        return true
    }

    @discardableResult
    public func setWorkplacePaused(buildingID: Int, paused: Bool) -> Bool {
        guard let index = state.buildingIndex(id: buildingID) else { return false }
        let building = state.buildings[index]
        guard building.phase == .active, building.isWorkplace else { return false }
        if building.isPaused == paused { return true }
        state.buildings[index].isPaused = paused
        if paused {
            Simulation.releaseWorkplaceStaff(&state, buildingID: buildingID)
            state.statusMessage = "Wstrzymano: \(building.kind.polishName)."
        } else {
            state.statusMessage = "Wznowiono: \(building.kind.polishName)."
        }
        return true
    }

    @discardableResult
    public func pauseWorkplace(buildingID: Int) -> Bool {
        setWorkplacePaused(buildingID: buildingID, paused: true)
    }

    @discardableResult
    public func resumeWorkplace(buildingID: Int) -> Bool {
        setWorkplacePaused(buildingID: buildingID, paused: false)
    }

    @discardableResult
    public func demolish(buildingID: Int) -> Bool {
        guard let index = state.buildingIndex(id: buildingID) else { return false }
        guard state.buildings[index].kind != .castle else { return false }
        guard state.buildings[index].phase == .active else { return false }
        Simulation.releaseWorkers(&state, buildingID: buildingID)
        state.buildings[index].phase = .demolishing
        state.buildings[index].progress = 0
        state.statusMessage = "Wyburzanie: \(state.buildings[index].kind.polishName)."
        return true
    }

    public func setRecipe(buildingID: Int, index: Int) {
        state.selectedRecipe[buildingID] = index
        if let bIndex = state.buildingIndex(id: buildingID) {
            state.buildings[bIndex].recipeIndex = index
        }
    }

    @discardableResult
    public func startTraining(barracksID: Int, unit: UnitKind) -> String? {
        guard let barracks = state.building(id: barracksID), barracks.kind == .barracks, barracks.isOperational else {
            return "Baraki nie są gotowe."
        }
        if state.training.contains(where: { $0.barracksID == barracksID }) {
            return "W tych barakach trwa już szkolenie."
        }
        if state.soldiers.count + state.training.count >= state.militaryCap {
            return "Brak wolnego limitu wojskowego."
        }
        let cost = Catalog.unitCoinCost(unit)
        guard state.treasury >= cost else { return "Za mało pieniędzy." }
        let equipment = Catalog.unitEquipment(unit)
        guard state.castleStorage.has(equipment) else { return "Brak pełnego zestawu broni." }
        _ = state.castleStorage.consume(equipment)
        state.treasury -= cost
        state.training.append(TrainingJob(barracksID: barracksID, unit: unit, remaining: Catalog.trainingSeconds))
        state.statusMessage = "Szkolenie: \(unit.polishName)."
        return nil
    }

    public func assignDefender(soldierID: Int, buildingID: Int?) {
        guard let index = state.soldiers.firstIndex(where: { $0.id == soldierID }) else { return }
        state.soldiers[index].assignedDefenseBuildingID = buildingID
    }

    public func tick(realDelta: Double) {
        let delta = realDelta * max(0.1, state.simulationSpeed)
        Pathfinding.beginTickBudget()
        defer { Pathfinding.endTickBudget() }
        Simulation.advance(&state, delta: delta)
        if var battle {
            BattleEngine.tick(state: &battle, dt: realDelta)
            self.battle = battle
        }
        if var scout {
            ScoutEngine.tick(state: &scout, dt: realDelta)
            self.scout = scout
        }
    }

    public func skipOffline(hours: Double) {
        let safeHours = hours.isFinite ? max(0, hours) : 0
        Pathfinding.endTickBudget()
        Simulation.advance(&state, delta: safeHours * 3600, fastForward: true)
        state.statusMessage = "Przesymulowano \(Int(safeHours)) h."
    }

    public func applyOfflineCatchUp(now: Date = Date()) {
        let elapsed = now.timeIntervalSince(state.lastSavedAt)
        guard elapsed.isFinite, elapsed > 2 else { return }
        let capped = min(elapsed, Simulation.maxAdvanceSeconds)
        Pathfinding.endTickBudget()
        Simulation.advance(&state, delta: capped, fastForward: true)
        state.statusMessage = "Nadrobiiono \(Int(capped / 60)) min offline."
        state.lastSavedAt = now
    }

    public func setSimulationSpeed(_ speed: Double) {
        state.simulationSpeed = speed
    }

    public func markSaved(at date: Date = Date()) {
        state.lastSavedAt = date
    }

    public func replaceState(_ newState: GameState) {
        state = newState
        battle = nil
        scout = nil
    }

    public func dismissTutorial() {
        state.tutorial.dismissed = true
    }

    public func visualAgents() -> [VisualAgent] {
        var agents: [VisualAgent] = []
        let sleeping = VillageLife.civiliansAreSleeping(at: state.gameTime)
        if !sleeping {
            for task in state.carrierTasks {
                if let person = state.people.first(where: { $0.id == task.personID }) {
                    let pose = Motion.interpolate(path: task.path, pathIndex: task.pathIndex, moveProgress: task.moveProgress)
                    let cargo = VillageLife.carriedGood(for: task)
                    agents.append(
                        VisualAgent(
                            id: person.id,
                            x: person.x,
                            y: person.y,
                            kind: .carrier,
                            cargo: cargo,
                            hasDonkey: task.hasDonkey,
                            facing: pose.facing,
                            moving: pose.moving,
                            action: pose.moving ? .walk : .idle
                        )
                    )
                }
            }
            for assignment in VillageLife.builderAssignments(in: state) {
                if let person = state.people.first(where: { $0.id == assignment.personID }) {
                    agents.append(
                        VisualAgent(
                            id: person.id,
                            x: person.x,
                            y: person.y,
                            kind: .worker,
                            facing: assignment.facing,
                            moving: assignment.moving,
                            action: assignment.moving ? .walk : .build
                        )
                    )
                }
            }
            for person in state.people where person.buildingID != nil {
                let outing = state.hunterOutings.first { $0.personID == person.id }
                let kind: VisualAgentKind
                if person.profession == .hunter {
                    kind = .hunter
                } else if person.profession == .forester {
                    kind = .forester
                } else {
                    kind = .worker
                }
                var action: VisualAction = .idle
                var moving = false
                var facing = 0.0
                if state.hunterOrders[person.id] != nil {
                    action = .walk
                    moving = true
                } else if let outing {
                    switch outing.phase {
                    case .leavingLodge, .stalking, .returning:
                        action = outing.carryingGame ? .carryGame : .walk
                        moving = true
                    case .hunting:
                        action = .hunt
                    case .processing, .atLodge:
                        action = outing.carryingGame ? .carryGame : .idle
                    }
                } else if let building = person.buildingID.flatMap({ state.building(id: $0) }),
                          building.isOperational, !building.isPaused {
                    let pose = VillageLife.workerOuting(person: person, building: building, map: state.map, state: state)
                    action = pose.action
                    moving = pose.moving
                    facing = pose.facing
                } else {
                    action = .idle
                    moving = false
                }
                agents.append(
                    VisualAgent(
                        id: person.id,
                        x: person.x,
                        y: person.y,
                        kind: kind,
                        cargo: nil,
                        hasDonkey: false,
                        carryingGame: outing?.carryingGame ?? false,
                        facing: facing,
                        moving: moving,
                        action: action
                    )
                )
            }
        }
        for unit in state.fieldUnits {
            let hidden = unit.kind == .scout && scoutIsHidden(unit)
            let moving = unit.destination != nil
            agents.append(
                VisualAgent(
                    id: 20_000 + unit.id,
                    x: unit.x,
                    y: unit.y,
                    kind: unit.kind == .scout ? .scout : .soldier,
                    hidden: hidden,
                    stealth: unit.stealth,
                    facing: unit.facing,
                    moving: moving,
                    action: hidden || unit.stealth ? .stealth : (moving ? .walk : .idle)
                )
            )
        }
        for animal in state.wildlife {
            agents.append(
                VisualAgent(
                    id: 30_000 + animal.id,
                    x: animal.x,
                    y: animal.y,
                    kind: animal.kind == .deer ? .deer : .rabbit,
                    facing: animal.wanderAngle,
                    moving: true,
                    action: animal.kind == .rabbit ? .hop : .walk
                )
            )
        }
        if let scout {
            agents.append(VisualAgent(id: 9999, x: scout.x, y: scout.y, kind: .scout, hidden: scout.hiddenInForest, stealth: scout.stealth))
        }
        return agents
    }

    public func findOpponent() async throws -> OpponentCastle {
        let opponent = try await matchmaking.findOpponent(for: state)
        state.pendingOpponent = opponent
        return opponent
    }

    public func clearPendingOpponent() {
        state.pendingOpponent = nil
    }

    @discardableResult
    public func prepareTrainingOpponent() -> OpponentCastle? {
        guard state.castle != nil else { return nil }
        let opponent = TrainingGrounds.snapshotVillage(state)
        state.pendingOpponent = opponent
        return opponent
    }

    public func beginScout() {
        guard let opponent = state.pendingOpponent else { return }
        scout = ScoutEngine.start(opponent: opponent)
        state.phase = .scouting
    }

    public func steerScout(stickX: Double, stickY: Double, yaw: Double, dt: Double) {
        guard var scout else { return }
        ScoutEngine.steer(state: &scout, stickX: stickX, stickY: stickY, yaw: yaw, dt: dt)
        self.scout = scout
    }

    public func toggleScoutStealth() {
        guard var scout else { return }
        ScoutEngine.toggleStealth(state: &scout)
        self.scout = scout
    }

    public func dashScout() {
        guard var scout else { return }
        ScoutEngine.dash(state: &scout)
        self.scout = scout
    }

    public func reconScout() {
        guard var scout else { return }
        ScoutEngine.recon(state: &scout)
        self.scout = scout
    }

    public func finishScout() {
        if let scout {
            state.lastScoutReport = ScoutEngine.report(state: scout)
            if let intel = TrainingGrounds.intel(from: scout) {
                state.scoutIntel[intel.targetKey] = intel
            }
        }
        scout = nil
        state.phase = .playing
    }

    public func beginBattle() {
        guard let opponent = state.pendingOpponent else { return }
        let intel = state.scoutIntel[ScoutIntel.key(for: opponent)]
        battle = BattleEngine.start(
            player: state,
            opponent: opponent,
            rememberedFog: intel?.fog,
            rememberedBuildingIDs: Set(intel?.revealedBuildingIDs ?? [])
        )
        if var started = battle {
            BattleEngine.refreshFog(&started)
            battle = started
        }
        state.phase = .battling
        scout = nil
    }

    public func deploy(kind: UnitKind, at point: GridPoint) -> Bool {
        guard var battle else { return false }
        let ok = BattleEngine.deploy(state: &battle, kind: kind, at: point)
        self.battle = battle
        return ok
    }

    public func selectBattleUnits(_ ids: [Int]) {
        guard var battle else { return }
        BattleEngine.select(state: &battle, ids: ids)
        self.battle = battle
    }

    public func commandBattle(target: GridPoint) {
        guard var battle else { return }
        BattleEngine.command(state: &battle, target: target)
        self.battle = battle
    }

    @discardableResult
    public func finishBattleIfNeeded() -> BattleResult? {
        guard let battle, battle.finished, let opponent = state.pendingOpponent else { return nil }
        let result: BattleResult
        if opponent.isTraining {
            result = BattleEngine.trainingResult(state: battle)
        } else {
            result = BattleEngine.makeResult(state: battle, opponent: opponent, player: &state)
        }
        state.lastBattleResult = result
        state.phase = .playing
        self.battle = nil
        state.pendingOpponent = nil
        return result
    }

    public func forceFinishBattle() -> BattleResult? {
        guard var battle else { return nil }
        battle.finished = true
        self.battle = battle
        return finishBattleIfNeeded()
    }

    public func exportJSON() throws -> Data {
        try Persistence.encode(state)
    }

    public func importJSON(_ data: Data) throws {
        state = try Persistence.decode(data)
        if !Catalog.tutorialEnabled {
            state.tutorial.dismissed = true
            state.tutorial.step = .completed
        }
        DesirePaths.migrate(&state, seedLegacyIfMissing: true)
        DesirePaths.seedAllBuildingAprons(&state)
        if state.mapLocked {
            spawnStartingScout()
            if state.wildlife.isEmpty {
                Simulation.seedWildlife(&state)
            }
            Simulation.fillHousing(&state)
        }
    }

    public func inspectPath(at point: GridPoint) -> PathInspection? {
        DesirePaths.inspect(state, at: point)
    }

    @discardableResult
    public func upgradePath(at point: GridPoint) -> PathInspection? {
        DesirePaths.migrate(&state, seedLegacyIfMissing: false)
        guard let before = DesirePaths.inspect(state, at: point) else {
            state.statusMessage = "Najpierw wydepcz stałą ścieżkę."
            return nil
        }
        guard before.canUpgrade else {
            state.statusMessage = before.surface == .stone ? "Ta droga jest już brukowana." : "Tej ścieżki nie można ulepszyć."
            return before
        }
        if state.castleStorage.amount(of: .stone) < before.stoneCost {
            state.statusMessage = "Brak kamienia: potrzeba \(before.stoneCost)."
            return before
        }
        let after = DesirePaths.upgrade(&state, at: point)
        state.statusMessage = "Ulepszono \(before.segmentTiles.count) pól ścieżki za \(before.stoneCost) kamienia."
        return after
    }
}

public enum Persistence {
    public static func encode(_ state: GameState) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(state)
    }

    public static func decode(_ data: Data) throws -> GameState {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(GameState.self, from: data)
    }
}
