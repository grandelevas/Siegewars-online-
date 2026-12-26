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
    public var statusMessage: String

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
            foodTimer: 0,
            houseGrowth: [:],
            tutorial: TutorialState(),
            progress: PlayerProgress(),
            lastSavedAt: Date(),
            simulationSpeed: 1,
            selectedRecipe: [:],
            pendingOpponent: nil,
            lastScoutReport: nil,
            lastBattleResult: nil,
            lastSideWasAttack: false,
            statusMessage: "Wylosuj mapę i postaw zamek."
        )
    }

    public var castle: Building? {
        buildings.first { $0.kind == .castle }
    }

    public var civilianCap: Int {
        buildings.filter { $0.isOperational }.reduce(0) { $0 + Catalog.housing(for: $1.kind, level: $1.level) }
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
}
