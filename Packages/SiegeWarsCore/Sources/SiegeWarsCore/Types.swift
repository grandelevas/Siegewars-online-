import Foundation

public struct GridPoint: Hashable, Codable, Sendable {
    public var x: Int
    public var y: Int

    public init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }

    public func manhattan(to other: GridPoint) -> Int {
        abs(x - other.x) + abs(y - other.y)
    }

    public var neighbors4: [GridPoint] {
        [GridPoint(x + 1, y), GridPoint(x - 1, y), GridPoint(x, y + 1), GridPoint(x, y - 1)]
    }

    public var neighbors8: [GridPoint] {
        var result: [GridPoint] = []
        for dy in -1...1 {
            for dx in -1...1 where !(dx == 0 && dy == 0) {
                result.append(GridPoint(x + dx, y + dy))
            }
        }
        return result
    }
}

public struct GridSize: Hashable, Codable, Sendable {
    public var width: Int
    public var height: Int

    public init(_ width: Int, _ height: Int) {
        self.width = width
        self.height = height
    }

    public func rotated(_ quarterTurns: Int) -> GridSize {
        quarterTurns % 2 == 0 ? self : GridSize(height, width)
    }
}

public enum Terrain: String, Codable, CaseIterable, Sendable {
    case plains
    case forest
    case mountains
    case mountainTrail
    case water
    case stone
    case coal
    case iron
    case gold

    public var isWalkableForCarrier: Bool {
        self == .plains
    }

    public var isWalkableForUnit: Bool {
        switch self {
        case .water, .mountains:
            return false
        default:
            return true
        }
    }

    /// Forests, meadows, deposits, and carved mountain passes are walkable.
    public var isWalkable: Bool { isWalkableForUnit }

    public var isMountainPeak: Bool {
        self == .mountains
    }

    public var providesAmbushCover: Bool {
        self == .mountainTrail
    }

    public var isGatherSource: Bool {
        switch self {
        case .forest, .mountains, .mountainTrail, .water, .stone, .coal, .iron, .gold:
            return true
        case .plains:
            return false
        }
    }

    public var depositKind: DepositKind? {
        switch self {
        case .stone, .mountains: return .stone
        case .coal: return .coal
        case .iron: return .iron
        case .gold: return .gold
        default: return nil
        }
    }

    public var polishDepositName: String? {
        depositKind?.polishName
    }
}

public enum DepositKind: String, Codable, CaseIterable, Sendable {
    case stone
    case coal
    case iron
    case gold

    public var polishName: String {
        switch self {
        case .stone: return "Kamień"
        case .coal: return "Węgiel"
        case .iron: return "Żelazo"
        case .gold: return "Złoto"
        }
    }

    public var matchingTerrains: [Terrain] {
        switch self {
        case .stone: return [.stone, .mountains]
        case .coal: return [.coal]
        case .iron: return [.iron]
        case .gold: return [.gold]
        }
    }

    public static func matching(building kind: BuildingKind) -> DepositKind? {
        switch kind {
        case .quarry: return .stone
        case .coalMine: return .coal
        case .ironMine: return .iron
        case .goldMine: return .gold
        default: return nil
        }
    }
}

public enum TreeSpecies: String, Codable, CaseIterable, Sendable {
    case pine
    case oak
    case spruce
}

public enum TreeStage: String, Codable, CaseIterable, Sendable {
    case sapling
    case growing
    case mature
    case stump

    public var polishName: String {
        switch self {
        case .sapling: return "Sadzonka"
        case .growing: return "Młode drzewo"
        case .mature: return "Dojrzałe drzewo"
        case .stump: return "Pniak"
        }
    }

    public var isLiving: Bool {
        self != .stump
    }

    public var providesCover: Bool {
        self == .growing || self == .mature
    }
}

public enum WildlifeKind: String, Codable, CaseIterable, Sendable {
    case deer
    case rabbit

    public var polishName: String {
        switch self {
        case .deer: return "Sarna"
        case .rabbit: return "Królik"
        }
    }
}

public enum FieldUnitKind: String, Codable, CaseIterable, Sendable {
    case scout
    case swordsman
    case spearman
    case archer

    public var polishName: String {
        switch self {
        case .scout: return "Zwiadowca"
        case .swordsman: return "Miecznik"
        case .spearman: return "Włócznik"
        case .archer: return "Łucznik"
        }
    }

    public init(unit: UnitKind) {
        switch unit {
        case .swordsman: self = .swordsman
        case .spearman: self = .spearman
        case .archer: self = .archer
        }
    }
}

public enum HunterPhase: String, Codable, Sendable {
    case atLodge
    case leavingLodge
    case stalking
    case hunting
    case returning
    case processing
}

public enum AttackAspect: String, Codable, Sendable {
    case front
    case flank
    case rear
}

public enum Good: String, Codable, CaseIterable, Sendable {
    case logs
    case planks
    case stone
    case wheat
    case flour
    case bread
    case water
    case pig
    case meat
    case fish
    case coal
    case ironOre
    case goldOre
    case iron
    case gold
    case sword
    case spear
    case bow
    case shield
    case armor
    case lightArmor
    case arrows
    case coins

    public var polishName: String {
        switch self {
        case .logs: return "Kłody"
        case .planks: return "Deski"
        case .stone: return "Kamień"
        case .wheat: return "Pszenica"
        case .flour: return "Mąka"
        case .bread: return "Chleb"
        case .water: return "Woda"
        case .pig: return "Świnia"
        case .meat: return "Mięso"
        case .fish: return "Ryby"
        case .coal: return "Węgiel"
        case .ironOre: return "Ruda żelaza"
        case .goldOre: return "Ruda złota"
        case .iron: return "Żelazo"
        case .gold: return "Złoto"
        case .sword: return "Miecz"
        case .spear: return "Włócznia"
        case .bow: return "Łuk"
        case .shield: return "Tarcza"
        case .armor: return "Zbroja"
        case .lightArmor: return "Lekka zbroja"
        case .arrows: return "Strzały"
        case .coins: return "Pieniądze"
        }
    }

    public var isFood: Bool {
        self == .bread || self == .meat || self == .fish
    }

    public static var warehouseGoods: [Good] {
        allCases.filter { $0 != .coins }
    }
}

public enum BuildingKind: String, Codable, CaseIterable, Sendable {
    case castle
    case granary
    case smallHouse
    case mediumHouse
    case largeHouse
    case barracks
    case forester
    case woodcutter
    case sawmill
    case hunter
    case quarry
    case coalMine
    case ironMine
    case goldMine
    case wheatFarm
    case mill
    case bakery
    case waterworks
    case pigFarm
    case butcher
    case fisher
    case ironSmelter
    case goldSmelter
    case mint
    case weaponsmith
    case armorer
    case bowyer
    case donkeyFarm
    case wall
    case gate
    case defenseTower

    public var polishName: String {
        Catalog.definition(for: self).polishName
    }

    /// Walls, gates, and watchtowers. Garrisoned troops stay on duty at night.
    public var isFortification: Bool {
        self == .wall || self == .gate || self == .defenseTower
    }

    /// Barracks and defensive works. Military units never take a night sleep badge.
    public var isMilitary: Bool {
        self == .barracks || isFortification
    }

    /// Castle quarters and village houses that shelter civilian residents.
    public var isCivilianHousing: Bool {
        self == .castle || self == .smallHouse || self == .mediumHouse || self == .largeHouse
    }
}

public enum BuildingSizeClass: String, Codable, Sendable {
    case small
    case medium
    case large
    case castle
    case wall
    case gate
    case tower
}

public enum BuildingPhase: String, Codable, Sendable {
    case constructing
    case active
    case upgrading
    case demolishing
}

public enum Profession: String, Codable, CaseIterable, Sendable {
    case woodcutter
    case forester
    case sawyer
    case hunter
    case stonemason
    case coalMiner
    case ironMiner
    case goldMiner
    case farmer
    case miller
    case baker
    case waterCarrier
    case pigFarmer
    case butcher
    case fisher
    case ironSmelter
    case goldSmelter
    case minter
    case weaponsmith
    case armorer
    case bowyer
    case donkeyBreeder
    case carrier
    case builder

    public var polishName: String {
        switch self {
        case .woodcutter: return "Drwal"
        case .forester: return "Leśniczy"
        case .sawyer: return "Tartacznik"
        case .hunter: return "Myśliwy"
        case .stonemason: return "Kamieniarz"
        case .coalMiner: return "Górnik węgla"
        case .ironMiner: return "Górnik żelaza"
        case .goldMiner: return "Górnik złota"
        case .farmer: return "Rolnik"
        case .miller: return "Młynarz"
        case .baker: return "Piekarz"
        case .waterCarrier: return "Wodociągowiec"
        case .pigFarmer: return "Hodowca świń"
        case .butcher: return "Rzeźnik"
        case .fisher: return "Rybak"
        case .ironSmelter: return "Hutnik żelaza"
        case .goldSmelter: return "Hutnik złota"
        case .minter: return "Mennik"
        case .weaponsmith: return "Kowal"
        case .armorer: return "Płatnerz"
        case .bowyer: return "Łuczarz"
        case .donkeyBreeder: return "Hodowca osłów"
        case .carrier: return "Tragarz"
        case .builder: return "Budowniczy"
        }
    }
}

public enum UnitKind: String, Codable, CaseIterable, Sendable {
    case swordsman
    case spearman
    case archer

    public var polishName: String {
        switch self {
        case .swordsman: return "Miecznik"
        case .spearman: return "Włócznik"
        case .archer: return "Łucznik"
        }
    }
}

public enum GamePhase: String, Codable, Sendable {
    case mapSelect
    case playing
    case scouting
    case battling
}

public struct Recipe: Codable, Equatable, Sendable {
    public var inputs: [Good: Int]
    public var outputs: [Good: Int]
    public var cycleSeconds: Double
    public var producesDonkey: Bool

    public init(inputs: [Good: Int] = [:], outputs: [Good: Int] = [:], cycleSeconds: Double, producesDonkey: Bool = false) {
        self.inputs = inputs
        self.outputs = outputs
        self.cycleSeconds = cycleSeconds
        self.producesDonkey = producesDonkey
    }
}

public struct BuildingDefinition: Sendable {
    public var kind: BuildingKind
    public var polishName: String
    public var sizeClass: BuildingSizeClass
    public var footprint: GridSize
    public var maxLevel: Int
    public var planksCost: Int
    public var stoneCost: Int
    public var constructionSeconds: Double
    public var workersAtLevel1: Int
    public var extraWorkersPerLevel: Int
    public var profession: Profession?
    public var recipes: [Recipe]
    public var housingByLevel: [Int]
    public var militaryCapPerLevel: Int
    public var warehouseCapacityByLevel: [Int]
    public var inputBufferBase: Int
    public var outputBufferBase: Int
    public var gatherTerrain: [Terrain]
    public var isDefense: Bool
    public var battleHPByLevel: [Int]
    public var defenderSlotsByLevel: [Int]
}

public struct Inventory: Codable, Equatable, Sendable {
    public var counts: [Good: Int]

    public init(_ counts: [Good: Int] = [:]) {
        self.counts = counts.filter { $0.value != 0 }
    }

    public var total: Int {
        counts.values.reduce(0, +)
    }

    public func amount(of good: Good) -> Int {
        counts[good, default: 0]
    }

    public mutating func add(_ good: Good, _ amount: Int) {
        guard amount != 0 else { return }
        counts[good, default: 0] += amount
        if counts[good] == 0 {
            counts.removeValue(forKey: good)
        }
    }

    @discardableResult
    public mutating func remove(_ good: Good, _ amount: Int) -> Bool {
        guard amount > 0, self.amount(of: good) >= amount else { return false }
        add(good, -amount)
        return true
    }

    public func canFit(_ amount: Int, capacity: Int) -> Bool {
        total + amount <= capacity
    }

    public func has(_ needed: [Good: Int]) -> Bool {
        needed.allSatisfy { amount(of: $0.key) >= $0.value }
    }

    public mutating func consume(_ needed: [Good: Int]) -> Bool {
        guard has(needed) else { return false }
        for (good, amount) in needed {
            remove(good, amount)
        }
        return true
    }
}

public enum PlacementError: String, Error, Codable, Sendable {
    case outOfBounds
    case occupied
    case invalidTerrain
    case castleAlreadyPlaced
    case castleRequired
    case uniqueBuilding
    case insufficientResources
    case unknownBuilding
}

public enum RelocationError: String, Error, Codable, Sendable {
    case unknownBuilding
    case castleRequired
    case outOfBounds
    case occupied
    case invalidTerrain
    case combatActive
}

public struct SeededRNG: Sendable {
    public var state: UInt64

    public init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    public mutating func int(in range: Range<Int>) -> Int {
        let span = UInt64(range.upperBound - range.lowerBound)
        return range.lowerBound + Int(next() % span)
    }

    public mutating func int(in range: ClosedRange<Int>) -> Int {
        int(in: range.lowerBound..<(range.upperBound + 1))
    }

    public mutating func bool() -> Bool {
        next() % 2 == 0
    }

    public mutating func shuffle<T>(_ array: inout [T]) {
        guard array.count > 1 else { return }
        for i in stride(from: array.count - 1, through: 1, by: -1) {
            let j = int(in: 0...i)
            array.swapAt(i, j)
        }
    }
}
