import Foundation

public struct Building: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var kind: BuildingKind
    public var origin: GridPoint
    public var rotation: Int
    public var level: Int
    public var phase: BuildingPhase
    public var progress: Double
    public var deliveredPlanks: Int
    public var deliveredStone: Int
    public var neededPlanks: Int
    public var neededStone: Int
    public var investedPlanks: Int
    public var investedStone: Int
    public var inputBuffer: Inventory
    public var outputBuffer: Inventory
    public var productionProgress: Double
    public var recipeIndex: Int
    public var workerIDs: [Int]
    public var buildOrder: Int
    /// Higher values are served first by builders and material deliveries.
    public var buildPriority: Int
    /// When true, a completed workplace releases its workers and stops production.
    public var isPaused: Bool
    public var hp: Int
    public var maxHP: Int
    public var reservedInputs: Inventory
    /// Footprint stored at placement so older 4×4 wheat farms keep their tiles
    /// after the catalog shrinks new farms to 2×2.
    public var placedSize: GridSize?

    public init(
        id: Int,
        kind: BuildingKind,
        origin: GridPoint,
        rotation: Int,
        level: Int = 1,
        phase: BuildingPhase = .constructing,
        progress: Double = 0,
        deliveredPlanks: Int = 0,
        deliveredStone: Int = 0,
        neededPlanks: Int,
        neededStone: Int,
        investedPlanks: Int = 0,
        investedStone: Int = 0,
        buildOrder: Int,
        buildPriority: Int = 0,
        isPaused: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.origin = origin
        self.rotation = rotation
        self.level = level
        self.phase = phase
        self.progress = progress
        self.deliveredPlanks = deliveredPlanks
        self.deliveredStone = deliveredStone
        self.neededPlanks = neededPlanks
        self.neededStone = neededStone
        self.investedPlanks = investedPlanks
        self.investedStone = investedStone
        self.inputBuffer = Inventory()
        self.outputBuffer = Inventory()
        self.productionProgress = 0
        self.recipeIndex = 0
        self.workerIDs = []
        self.buildOrder = buildOrder
        self.buildPriority = buildPriority
        self.isPaused = isPaused
        let hp = Catalog.battleHP(for: kind, level: max(1, level))
        self.hp = hp
        self.maxHP = hp
        self.reservedInputs = Inventory()
        self.placedSize = Catalog.definition(for: kind).footprint
    }

    public var definition: BuildingDefinition {
        Catalog.definition(for: kind)
    }

    public var footprint: GridSize {
        (placedSize ?? definition.footprint).rotated(rotation)
    }

    public var tiles: [GridPoint] {
        let size = footprint
        var result: [GridPoint] = []
        result.reserveCapacity(max(0, size.width * size.height))
        for dy in 0..<size.height {
            for dx in 0..<size.width {
                result.append(GridPoint(origin.x + dx, origin.y + dy))
            }
        }
        return result
    }

    /// Axis-aligned footprint test. Avoids allocating `tiles` on hot lookups.
    public func occupies(_ point: GridPoint) -> Bool {
        let size = footprint
        return point.x >= origin.x
            && point.y >= origin.y
            && point.x < origin.x + size.width
            && point.y < origin.y + size.height
    }

    public var center: GridPoint {
        let size = footprint
        return GridPoint(origin.x + size.width / 2, origin.y + size.height / 2)
    }

    public var materialsReady: Bool {
        deliveredPlanks >= neededPlanks && deliveredStone >= neededStone
    }

    public var isOperational: Bool {
        phase == .active
    }

    public var isWorkplace: Bool {
        definition.profession != nil && Catalog.workers(for: kind, level: level) > 0
    }

    public var canStaffWorkers: Bool {
        isOperational && isWorkplace && !isPaused
    }

    public var isQueuedConstruction: Bool {
        phase == .constructing || phase == .upgrading
    }

    enum CodingKeys: String, CodingKey {
        case id, kind, origin, rotation, level, phase, progress
        case deliveredPlanks, deliveredStone, neededPlanks, neededStone
        case investedPlanks, investedStone, inputBuffer, outputBuffer
        case productionProgress, recipeIndex, workerIDs, buildOrder, buildPriority
        case isPaused, hp, maxHP, reservedInputs, placedSize
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        kind = try c.decode(BuildingKind.self, forKey: .kind)
        origin = try c.decode(GridPoint.self, forKey: .origin)
        rotation = try c.decode(Int.self, forKey: .rotation)
        level = try c.decode(Int.self, forKey: .level)
        phase = try c.decode(BuildingPhase.self, forKey: .phase)
        progress = try c.decode(Double.self, forKey: .progress)
        deliveredPlanks = try c.decode(Int.self, forKey: .deliveredPlanks)
        deliveredStone = try c.decode(Int.self, forKey: .deliveredStone)
        neededPlanks = try c.decode(Int.self, forKey: .neededPlanks)
        neededStone = try c.decode(Int.self, forKey: .neededStone)
        investedPlanks = try c.decode(Int.self, forKey: .investedPlanks)
        investedStone = try c.decode(Int.self, forKey: .investedStone)
        inputBuffer = try c.decode(Inventory.self, forKey: .inputBuffer)
        outputBuffer = try c.decode(Inventory.self, forKey: .outputBuffer)
        productionProgress = try c.decode(Double.self, forKey: .productionProgress)
        recipeIndex = try c.decode(Int.self, forKey: .recipeIndex)
        workerIDs = try c.decode([Int].self, forKey: .workerIDs)
        buildOrder = try c.decode(Int.self, forKey: .buildOrder)
        buildPriority = try c.decodeIfPresent(Int.self, forKey: .buildPriority) ?? 0
        isPaused = try c.decodeIfPresent(Bool.self, forKey: .isPaused) ?? false
        hp = try c.decode(Int.self, forKey: .hp)
        maxHP = try c.decode(Int.self, forKey: .maxHP)
        reservedInputs = try c.decode(Inventory.self, forKey: .reservedInputs)
        if let stored = try c.decodeIfPresent(GridSize.self, forKey: .placedSize) {
            placedSize = stored
        } else if kind == .wheatFarm {
            placedSize = GridSize(4, 4)
        } else {
            placedSize = Catalog.definition(for: kind).footprint
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(kind, forKey: .kind)
        try c.encode(origin, forKey: .origin)
        try c.encode(rotation, forKey: .rotation)
        try c.encode(level, forKey: .level)
        try c.encode(phase, forKey: .phase)
        try c.encode(progress, forKey: .progress)
        try c.encode(deliveredPlanks, forKey: .deliveredPlanks)
        try c.encode(deliveredStone, forKey: .deliveredStone)
        try c.encode(neededPlanks, forKey: .neededPlanks)
        try c.encode(neededStone, forKey: .neededStone)
        try c.encode(investedPlanks, forKey: .investedPlanks)
        try c.encode(investedStone, forKey: .investedStone)
        try c.encode(inputBuffer, forKey: .inputBuffer)
        try c.encode(outputBuffer, forKey: .outputBuffer)
        try c.encode(productionProgress, forKey: .productionProgress)
        try c.encode(recipeIndex, forKey: .recipeIndex)
        try c.encode(workerIDs, forKey: .workerIDs)
        try c.encode(buildOrder, forKey: .buildOrder)
        try c.encode(buildPriority, forKey: .buildPriority)
        try c.encode(isPaused, forKey: .isPaused)
        try c.encode(hp, forKey: .hp)
        try c.encode(maxHP, forKey: .maxHP)
        try c.encode(reservedInputs, forKey: .reservedInputs)
        try c.encodeIfPresent(placedSize, forKey: .placedSize)
    }
}

public struct Person: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var profession: Profession?
    public var buildingID: Int?
    public var experience: [String: Double]
    public var missedMeals: Int
    public var x: Double
    public var y: Double

    public init(id: Int, x: Double, y: Double) {
        self.id = id
        self.profession = nil
        self.buildingID = nil
        self.experience = [:]
        self.missedMeals = 0
        self.x = x
        self.y = y
    }

    public var isIdleCivilian: Bool {
        profession == nil && buildingID == nil
    }

    public func experienceLevel(for profession: Profession) -> Int {
        Catalog.experienceLevel(workSeconds: experience[profession.rawValue, default: 0])
    }

    public var efficiency: Double {
        Catalog.hungerEfficiency(missedMeals: missedMeals)
    }
}

public enum HaulPurpose: String, Codable, Sendable {
    case construction
    case buildingInput
    case warehouse
}

public struct HaulRequest: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var good: Good
    public var amount: Int
    public var fromBuildingID: Int?
    public var toBuildingID: Int?
    public var purpose: HaulPurpose
    public var createdTick: Int
}

public struct CarrierTask: Codable, Equatable, Sendable {
    public var personID: Int
    public var requestID: Int?
    public var good: Good?
    public var amount: Int
    public var path: [GridPoint]
    public var pathIndex: Int
    public var phase: CarrierPhase
    public var fromBuildingID: Int?
    public var toBuildingID: Int?
    public var purpose: HaulPurpose
    public var hasDonkey: Bool
    public var moveProgress: Double
}

public enum CarrierPhase: String, Codable, Sendable {
    case toPickup
    case toDropoff
    case idle
}

public struct Soldier: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var kind: UnitKind
    public var experience: Double
    public var hp: Int
    public var maxHP: Int
    public var assignedDefenseBuildingID: Int?

    public init(id: Int, kind: UnitKind) {
        self.id = id
        self.kind = kind
        self.experience = 0
        switch kind {
        case .swordsman:
            self.maxHP = 120
        case .spearman:
            self.maxHP = 110
        case .archer:
            self.maxHP = 80
        }
        self.hp = maxHP
        self.assignedDefenseBuildingID = nil
    }
}

public struct TrainingJob: Codable, Equatable, Sendable {
    public var barracksID: Int
    public var unit: UnitKind
    public var remaining: Double
}

public struct RankingState: Codable, Equatable, Sendable {
    public var completedEmblems: Int
    public var currentElements: Int

    public init(completedEmblems: Int = 0, currentElements: Int = 0) {
        self.completedEmblems = completedEmblems
        self.currentElements = currentElements
    }

    public mutating func add(elements: Int) {
        currentElements += max(0, elements)
        while currentElements >= 3 {
            currentElements -= 3
            completedEmblems += 1
        }
    }
}

public struct PlayerProgress: Codable, Equatable, Sendable {
    public var xp: Int
    public var level: Int
    public var sp: Int
    public var ranking: RankingState

    public init() {
        xp = 0
        level = 1
        sp = 0
        ranking = RankingState()
    }

    public mutating func addXP(_ amount: Int) {
        xp += max(0, amount)
        while xp >= xpForNextLevel {
            xp -= xpForNextLevel
            level += 1
            sp += 1
        }
    }

    public var xpForNextLevel: Int {
        100 + (level - 1) * 40
    }
}

public enum TutorialStep: Int, Codable, CaseIterable, Sendable {
    case placeCastle = 0
    case buildWoodcutter
    case buildSawmill
    case buildQuarry
    case buildFood
    case buildHouse
    case buildBarracks
    case trainSoldier
    case completed

    public var polishTitle: String {
        switch self {
        case .placeCastle: return "Postaw zamek"
        case .buildWoodcutter: return "Zbuduj chatę drwala"
        case .buildSawmill: return "Zbuduj tartak"
        case .buildQuarry: return "Zbuduj kamieniołom"
        case .buildFood: return "Zapewnij żywność"
        case .buildHouse: return "Zbuduj dom"
        case .buildBarracks: return "Zbuduj baraki"
        case .trainSoldier: return "Wyszkol żołnierza"
        case .completed: return "Samouczek ukończony"
        }
    }

    public var polishBody: String {
        switch self {
        case .placeCastle:
            return "Losuj układ mapy bez limitu, a potem postaw Zamek 6×6 na równinie. Po postawieniu możesz od razu przesunąć zamek przyciskiem Układ i w każdej chwili przeplanować budynki oraz mury."
        case .buildWoodcutter:
            return "Otwórz menu budowy i postaw Chatę drwala przy lesie. Drwal ścina drzewa i przynosi kłody. Przyciskiem Układ możesz przesunąć zamek oraz dowolnie rozmieścić budynki i mury."
        case .buildSawmill:
            return "Postaw Tartak. Tartacznik przerabia kłodę na dwie deski potrzebne do budowy."
        case .buildQuarry:
            return "Postaw Kamieniołom przy górach, aby pozyskać kamień."
        case .buildFood:
            return "Zbuduj Chatę myśliwego albo łańcuch Farma → Młyn → Piekarnia z Ujęciem wody, aby żywić ludzi."
        case .buildHouse:
            return "Postaw Mały dom. Domy zwiększają limit populacji cywilnej."
        case .buildBarracks:
            return "Postaw Baraki. Baraki dają limit wojskowy niezależny od cywilów."
        case .trainSoldier:
            return "Wyszkol Miecznika, Włócznika albo Łucznika. Szkolenie zużywa zestaw broni i pieniądze."
        case .completed:
            return "Możesz rozwijać gospodarkę, fortyfikować zamek i nacisnąć Atakuj, aby stoczyć oblężenie."
        }
    }
}

public struct TutorialState: Codable, Equatable, Sendable {
    public var step: TutorialStep
    public var dismissed: Bool

    public init(step: TutorialStep = .placeCastle, dismissed: Bool = false) {
        self.step = step
        self.dismissed = dismissed
    }
}

public struct OpponentCastle: Codable, Equatable, Sendable {
    public var name: String
    public var map: GameMap
    public var buildings: [Building]
    public var defenders: [Soldier]
    public var warehouse: Inventory
    public var coins: Int
    public var isTraining: Bool

    public init(
        name: String,
        map: GameMap,
        buildings: [Building],
        defenders: [Soldier],
        warehouse: Inventory,
        coins: Int,
        isTraining: Bool = false
    ) {
        self.name = name
        self.map = map
        self.buildings = buildings
        self.defenders = defenders
        self.warehouse = warehouse
        self.coins = coins
        self.isTraining = isTraining
    }

    enum CodingKeys: String, CodingKey {
        case name, map, buildings, defenders, warehouse, coins, isTraining
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        map = try c.decode(GameMap.self, forKey: .map)
        buildings = try c.decode([Building].self, forKey: .buildings)
        defenders = try c.decode([Soldier].self, forKey: .defenders)
        warehouse = try c.decode(Inventory.self, forKey: .warehouse)
        coins = try c.decode(Int.self, forKey: .coins)
        isTraining = try c.decodeIfPresent(Bool.self, forKey: .isTraining) ?? false
    }
}

public struct ScoutReport: Codable, Equatable, Sendable {
    public var seenBuildingIDs: [Int]
    public var seenUnitCount: Int
    public var partial: Bool
    public var notes: [String]
}

public struct ScoutIntel: Codable, Equatable, Sendable {
    public var targetKey: String
    public var fog: FogOfWar
    public var revealedBuildingIDs: [Int]

    public init(targetKey: String, fog: FogOfWar, revealedBuildingIDs: [Int]) {
        self.targetKey = targetKey
        self.fog = fog
        self.revealedBuildingIDs = revealedBuildingIDs
    }

    public static func key(for opponent: OpponentCastle) -> String {
        "\(opponent.map.seed):\(opponent.name):\(opponent.isTraining ? "training" : "match")"
    }
}

public struct BattleResult: Codable, Equatable, Sendable {
    public var destructionPercent: Double
    public var attackerElements: Int
    public var defenderElements: Int
    public var loot: Inventory
    public var lootCoins: Int
    public var attackerXP: Int
    public var defenderXP: Int
    public var awardedSP: Int
    public var victory: Bool
}

public struct VisualAgent: Equatable, Sendable {
    public var id: Int
    public var x: Double
    public var y: Double
    public var kind: VisualAgentKind
    public var cargo: Good?
    public var hasDonkey: Bool
    public var hidden: Bool
    public var stealth: Bool
    public var selected: Bool
    public var carryingGame: Bool
    public var facing: Double
    public var moving: Bool
    public var action: VisualAction

    public init(
        id: Int,
        x: Double,
        y: Double,
        kind: VisualAgentKind,
        cargo: Good? = nil,
        hasDonkey: Bool = false,
        hidden: Bool = false,
        stealth: Bool = false,
        selected: Bool = false,
        carryingGame: Bool = false,
        facing: Double = 0,
        moving: Bool = false,
        action: VisualAction = .idle
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.kind = kind
        self.cargo = cargo
        self.hasDonkey = hasDonkey
        self.hidden = hidden
        self.stealth = stealth
        self.selected = selected
        self.carryingGame = carryingGame
        self.facing = facing
        self.moving = moving
        self.action = action
    }
}

public enum VisualAction: String, Sendable {
    case idle
    case walk
    case stealth
    case chop
    case plant
    case hunt
    case carryGame
    case graze
    case hop
    case fish
    case harvest
    case mine
    case water
    case build
    case work
    case sleep
}

public enum VisualAgentKind: String, Sendable {
    case carrier
    case worker
    case donkey
    case scout
    case soldier
    case hunter
    case deer
    case rabbit
    case forester
}
