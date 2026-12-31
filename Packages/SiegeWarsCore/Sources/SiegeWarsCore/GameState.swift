import Foundation

public struct GameState: Codable, Equatable, Sendable {
    public var map: GameMap
    public var mapLocked: Bool
    public var phase: GamePhase
    public var buildings: [Building]
    public var people: [Person]
    public var soldiers: [Soldier]
    public var castleStorage: Inventory
    public var treasury: Int
    public var donkeys: Int
    public var assignedDonkeyPersonIDs: [Int]
    public var haulQueue: [HaulRequest]
    public var carrierTasks: [CarrierTask]
    public var training: [TrainingJob]
    public var nextIDs: NextIDs
    public var buildCounter: Int
    public var tick: Int
    public var gameTime: Double
    /// Elapsed in-game seconds since the castle was founded. Older saves fall back to `gameTime`.
    public var villageAgeSeconds: Double
    public var foodTimer: Double
    public var houseGrowth: [Int: Double]
    public var tutorial: TutorialState
    public var progress: PlayerProgress
    public var lastSavedAt: Date
    public var simulationSpeed: Double
    public var selectedRecipe: [Int: Int]
    public var pendingOpponent: OpponentCastle?
    public var lastScoutReport: ScoutReport?
    public var lastBattleResult: BattleResult?
    public var lastSideWasAttack: Bool
    public var scoutIntel: [String: ScoutIntel]
    public var statusMessage: String
    public var wildlife: [Wildlife]
    public var hunterOutings: [HunterOuting]
    public var plantingZones: [PlantingZone]
    public var fieldUnits: [FieldUnit]
    public var nextWildlifeID: Int
    public var nextFieldUnitID: Int
    public var hunterOrders: [Int: GridPoint]
    /// Per-tile foot-traffic wear. Empty on older saves until migration.
    public var pathWear: [UInt8]
    /// Per-tile path surface (`PathSurface` raw values). Empty on older saves.
    public var pathGrade: [UInt8]
    /// Seconds since a unit last walked the tile. Empty on older saves until migration.
    public var pathIdle: [Float]
    /// Accumulated game time toward the next coarse path-decay pass.
    public var pathDecayElapsed: Double
    public var wheatPatches: [WheatPatch]
    public var nextWheatID: Int
    public struct NextIDs: Codable, Equatable, Sendable {
        public var building: Int
        public var person: Int
        public var soldier: Int
        public var haul: Int

        public init(building: Int = 1, person: Int = 1, soldier: Int = 1, haul: Int = 1) {
            self.building = building
            self.person = person
            self.soldier = soldier
            self.haul = haul
        }
    }

    enum CodingKeys: String, CodingKey {
        case map, mapLocked, phase, buildings, people, soldiers, castleStorage, treasury, donkeys
        case assignedDonkeyPersonIDs, haulQueue, carrierTasks, training, nextIDs, buildCounter
        case tick, gameTime, villageAgeSeconds, foodTimer, houseGrowth, tutorial, progress, lastSavedAt, simulationSpeed
        case selectedRecipe, pendingOpponent, lastScoutReport, lastBattleResult, lastSideWasAttack
        case statusMessage, wildlife, hunterOutings, plantingZones, fieldUnits, nextWildlifeID, nextFieldUnitID
        case hunterOrders, scoutIntel, pathWear, pathGrade, pathIdle, pathDecayElapsed, wheatPatches, nextWheatID
    }

    public init(
        map: GameMap,
        mapLocked: Bool,
        phase: GamePhase,
        buildings: [Building],
        people: [Person],
        soldiers: [Soldier],
        castleStorage: Inventory,
        treasury: Int,
        donkeys: Int,
        assignedDonkeyPersonIDs: [Int],
        haulQueue: [HaulRequest],
        carrierTasks: [CarrierTask],
        training: [TrainingJob],
        nextIDs: NextIDs,
        buildCounter: Int,
        tick: Int,
        gameTime: Double,
        villageAgeSeconds: Double = 0,
        foodTimer: Double,
        houseGrowth: [Int: Double],
        tutorial: TutorialState,
        progress: PlayerProgress,
        lastSavedAt: Date,
        simulationSpeed: Double,
        selectedRecipe: [Int: Int],
        pendingOpponent: OpponentCastle?,
        lastScoutReport: ScoutReport?,
        lastBattleResult: BattleResult?,
        lastSideWasAttack: Bool,
        statusMessage: String,
        wildlife: [Wildlife] = [],
        hunterOutings: [HunterOuting] = [],
        plantingZones: [PlantingZone] = [],
        fieldUnits: [FieldUnit] = [],
        nextWildlifeID: Int = 1,
        nextFieldUnitID: Int = 1,
        hunterOrders: [Int: GridPoint] = [:],
        scoutIntel: [String: ScoutIntel] = [:],
        pathWear: [UInt8] = [],
        pathGrade: [UInt8] = [],
        pathIdle: [Float] = [],
        pathDecayElapsed: Double = 0,
        wheatPatches: [WheatPatch] = [],
        nextWheatID: Int = 1
    ) {
        self.map = map
        self.mapLocked = mapLocked
        self.phase = phase
        self.buildings = buildings
        self.people = people
        self.soldiers = soldiers
        self.castleStorage = castleStorage
        self.treasury = treasury
        self.donkeys = donkeys
        self.assignedDonkeyPersonIDs = assignedDonkeyPersonIDs
        self.haulQueue = haulQueue
        self.carrierTasks = carrierTasks
        self.training = training
        self.nextIDs = nextIDs
        self.buildCounter = buildCounter
        self.tick = tick
        self.gameTime = gameTime
        self.villageAgeSeconds = villageAgeSeconds
        self.foodTimer = foodTimer
        self.houseGrowth = houseGrowth
        self.tutorial = tutorial
        self.progress = progress
        self.lastSavedAt = lastSavedAt
        self.simulationSpeed = simulationSpeed
        self.selectedRecipe = selectedRecipe
        self.pendingOpponent = pendingOpponent
        self.lastScoutReport = lastScoutReport
        self.lastBattleResult = lastBattleResult
        self.lastSideWasAttack = lastSideWasAttack
        self.statusMessage = statusMessage
        self.wildlife = wildlife
        self.hunterOutings = hunterOutings
        self.plantingZones = plantingZones
        self.fieldUnits = fieldUnits
        self.nextWildlifeID = nextWildlifeID
        self.nextFieldUnitID = nextFieldUnitID
        self.hunterOrders = hunterOrders
        self.scoutIntel = scoutIntel
        self.pathWear = pathWear
        self.pathGrade = pathGrade
        self.pathIdle = pathIdle
        self.pathDecayElapsed = pathDecayElapsed
        self.wheatPatches = wheatPatches
        self.nextWheatID = nextWheatID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        map = try c.decode(GameMap.self, forKey: .map)
        mapLocked = try c.decode(Bool.self, forKey: .mapLocked)
        phase = try c.decode(GamePhase.self, forKey: .phase)
        buildings = try c.decode([Building].self, forKey: .buildings)
        people = try c.decode([Person].self, forKey: .people)
        soldiers = try c.decode([Soldier].self, forKey: .soldiers)
        castleStorage = try c.decode(Inventory.self, forKey: .castleStorage)
        treasury = try c.decode(Int.self, forKey: .treasury)
        donkeys = try c.decode(Int.self, forKey: .donkeys)
        assignedDonkeyPersonIDs = try c.decode([Int].self, forKey: .assignedDonkeyPersonIDs)
        haulQueue = try c.decode([HaulRequest].self, forKey: .haulQueue)
        carrierTasks = try c.decode([CarrierTask].self, forKey: .carrierTasks)
        training = try c.decode([TrainingJob].self, forKey: .training)
        nextIDs = try c.decode(NextIDs.self, forKey: .nextIDs)
        buildCounter = try c.decode(Int.self, forKey: .buildCounter)
        tick = try c.decode(Int.self, forKey: .tick)
        gameTime = try c.decode(Double.self, forKey: .gameTime)
        villageAgeSeconds = try c.decodeIfPresent(Double.self, forKey: .villageAgeSeconds) ?? max(0, gameTime)
        foodTimer = try c.decode(Double.self, forKey: .foodTimer)
        houseGrowth = try c.decode([Int: Double].self, forKey: .houseGrowth)
        tutorial = try c.decode(TutorialState.self, forKey: .tutorial)
        progress = try c.decode(PlayerProgress.self, forKey: .progress)
        lastSavedAt = try c.decode(Date.self, forKey: .lastSavedAt)
        simulationSpeed = try c.decode(Double.self, forKey: .simulationSpeed)
        selectedRecipe = try c.decode([Int: Int].self, forKey: .selectedRecipe)
        pendingOpponent = try c.decodeIfPresent(OpponentCastle.self, forKey: .pendingOpponent)
        lastScoutReport = try c.decodeIfPresent(ScoutReport.self, forKey: .lastScoutReport)
        lastBattleResult = try c.decodeIfPresent(BattleResult.self, forKey: .lastBattleResult)
        lastSideWasAttack = try c.decode(Bool.self, forKey: .lastSideWasAttack)
        statusMessage = try c.decode(String.self, forKey: .statusMessage)
        wildlife = try c.decodeIfPresent([Wildlife].self, forKey: .wildlife) ?? []
        hunterOutings = try c.decodeIfPresent([HunterOuting].self, forKey: .hunterOutings) ?? []
        plantingZones = try c.decodeIfPresent([PlantingZone].self, forKey: .plantingZones) ?? []
        fieldUnits = try c.decodeIfPresent([FieldUnit].self, forKey: .fieldUnits) ?? []
        nextWildlifeID = try c.decodeIfPresent(Int.self, forKey: .nextWildlifeID) ?? 1
        nextFieldUnitID = try c.decodeIfPresent(Int.self, forKey: .nextFieldUnitID) ?? 1
        hunterOrders = try c.decodeIfPresent([Int: GridPoint].self, forKey: .hunterOrders) ?? [:]
        scoutIntel = try c.decodeIfPresent([String: ScoutIntel].self, forKey: .scoutIntel) ?? [:]
        pathWear = try c.decodeIfPresent([UInt8].self, forKey: .pathWear) ?? []
        pathGrade = try c.decodeIfPresent([UInt8].self, forKey: .pathGrade) ?? []
        pathIdle = try c.decodeIfPresent([Float].self, forKey: .pathIdle) ?? []
        pathDecayElapsed = try c.decodeIfPresent(Double.self, forKey: .pathDecayElapsed) ?? 0
        wheatPatches = try c.decodeIfPresent([WheatPatch].self, forKey: .wheatPatches) ?? []
        nextWheatID = try c.decodeIfPresent(Int.self, forKey: .nextWheatID) ?? 1
    }

    public static func newGame(seed: UInt64 = UInt64(Date().timeIntervalSince1970)) -> GameState {
        GameState(
            map: MapGenerator.generate(seed: seed),
            mapLocked: false,
            phase: .mapSelect,
            buildings: [],
            people: [],
            soldiers: [],
            castleStorage: Inventory(),
            treasury: 0,
            donkeys: 0,
            assignedDonkeyPersonIDs: [],
            haulQueue: [],
            carrierTasks: [],
            training: [],
            nextIDs: NextIDs(),
            buildCounter: 0,
            tick: 0,
            gameTime: 0,
            villageAgeSeconds: 0,
            foodTimer: 0,
            houseGrowth: [:],
            tutorial: TutorialState(
                step: Catalog.tutorialEnabled ? .placeCastle : .completed,
                dismissed: !Catalog.tutorialEnabled
            ),
            progress: PlayerProgress(),
            lastSavedAt: Date(),
            simulationSpeed: 1,
            selectedRecipe: [:],
            pendingOpponent: nil,
            lastScoutReport: nil,
            lastBattleResult: nil,
            lastSideWasAttack: false,
            statusMessage: "Wylosuj mapę i postaw zamek.",
            scoutIntel: [:],
            pathWear: [],
            pathGrade: [],
            pathIdle: [],
            pathDecayElapsed: 0,
            wheatPatches: [],
            nextWheatID: 1
        )
    }

    public var castle: Building? {
        buildings.first { $0.kind == .castle }
    }

    /// Houses plus the castle's own quarters. Castle housing scales with level
    /// so a fresh keep already shelters the starting settlers.
    public var civilianCap: Int {
        buildings.filter { $0.isOperational }.reduce(0) { $0 + Catalog.housing(for: $1.kind, level: $1.level) }
    }

    public var castleLevel: Int {
        castle?.level ?? 1
    }

    public var castleProductionMultiplier: Double {
        guard let castle, castle.isOperational else { return 1 }
        return Catalog.castleProductionMultiplier(level: castle.level)
    }

    public var castleGarrisonCount: Int {
        guard let castle, castle.isOperational else { return 0 }
        return Catalog.castleGarrisonCount(level: castle.level)
    }

    public var militaryCap: Int {
        buildings.filter { $0.isOperational && $0.kind == .barracks }.reduce(0) { $0 + 50 * $1.level }
    }

    public var warehouseCapacity: Int {
        buildings.filter { $0.isOperational && ($0.kind == .castle || $0.kind == .granary) }
            .reduce(0) { $0 + Catalog.warehouseCapacity(for: $1.kind, level: $1.level) }
    }

    public var idleCivilians: [Person] {
        people.filter(\.isIdleCivilian)
    }

    /// Villagers currently assigned to a workplace. The rest are free carriers/builders.
    public var assignedWorkerCount: Int {
        people.reduce(0) { $0 + ($1.isIdleCivilian ? 0 : 1) }
    }

    public var freeCarrierCount: Int {
        idleCivilians.count
    }

    public var hasFreeCarriers: Bool {
        !idleCivilians.isEmpty
    }

    public var foodStock: Int {
        castleStorage.amount(of: .bread) + castleStorage.amount(of: .meat) + castleStorage.amount(of: .fish)
            + buildings.reduce(0) { $0 + $1.outputBuffer.amount(of: .bread) + $1.outputBuffer.amount(of: .meat) + $1.outputBuffer.amount(of: .fish) }
    }

    public func building(id: Int) -> Building? {
        buildings.first { $0.id == id }
    }

    public func buildingIndex(id: Int) -> Int? {
        buildings.firstIndex { $0.id == id }
    }

    public func occupiedTiles(excludingBuildingID: Int? = nil) -> Set<GridPoint> {
        var set: Set<GridPoint> = []
        for building in buildings where building.id != excludingBuildingID {
            for tile in building.tiles {
                set.insert(tile)
            }
        }
        return set
    }

    public func occupancyMap() -> [GridPoint: Int] {
        var map: [GridPoint: Int] = [:]
        for building in buildings {
            for tile in building.tiles {
                map[tile] = building.id
            }
        }
        return map
    }

    public func isCarrierBlocked(_ point: GridPoint) -> Bool {
        guard map.inBounds(point) else { return true }
        if let building = building(at: point) {
            return building.kind != .gate
        }
        return !map.terrain(at: point).isWalkableForCarrier
    }

    public func isUnitBlocked(_ point: GridPoint) -> Bool {
        guard map.inBounds(point) else { return true }
        if let building = building(at: point) {
            return building.kind != .gate
        }
        return !map.terrain(at: point).isWalkableForUnit
    }

    public func unitBlockedMask() -> [Bool] {
        var mask = Array(repeating: false, count: map.size * map.size)
        for i in map.terrain.indices {
            mask[i] = !map.terrain[i].isWalkableForUnit
        }
        for building in buildings where building.kind != .gate {
            for tile in building.tiles where map.inBounds(tile) {
                mask[map.index(tile)] = true
            }
        }
        return mask
    }

    public func carrierBlockedMask() -> [Bool] {
        var mask = Array(repeating: false, count: map.size * map.size)
        for i in map.terrain.indices {
            mask[i] = !map.terrain[i].isWalkableForCarrier
        }
        for building in buildings where building.kind != .gate {
            for tile in building.tiles where map.inBounds(tile) {
                mask[map.index(tile)] = true
            }
        }
        return mask
    }

    public func building(at point: GridPoint) -> Building? {
        buildings.first { $0.tiles.contains(point) }
    }

    public mutating func allocateBuildingID() -> Int {
        defer { nextIDs.building += 1 }
        return nextIDs.building
    }

    public mutating func allocatePersonID() -> Int {
        defer { nextIDs.person += 1 }
        return nextIDs.person
    }

    public mutating func allocateSoldierID() -> Int {
        defer { nextIDs.soldier += 1 }
        return nextIDs.soldier
    }

    public mutating func allocateHaulID() -> Int {
        defer { nextIDs.haul += 1 }
        return nextIDs.haul
    }

    public mutating func allocateWildlifeID() -> Int {
        defer { nextWildlifeID += 1 }
        return nextWildlifeID
    }

    public mutating func allocateFieldUnitID() -> Int {
        defer { nextFieldUnitID += 1 }
        return nextFieldUnitID
    }

    public mutating func allocateWheatID() -> Int {
        defer { nextWheatID += 1 }
        return nextWheatID
    }

    public func plantingZone(for buildingID: Int) -> PlantingZone? {
        plantingZones.first { $0.buildingID == buildingID }
    }

    public func fieldUnit(id: Int) -> FieldUnit? {
        fieldUnits.first { $0.id == id }
    }
}
