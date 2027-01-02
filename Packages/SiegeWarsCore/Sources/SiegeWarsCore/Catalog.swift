import Foundation

public enum Catalog {
    public static let mapSize = 100
    public static let castleWarehouseBase = 1000
    public static let granaryWarehouseBase = 1000
    public static let buildingInputBuffer = 20
    public static let buildingOutputBuffer = 20
    public static let foodIntervalSeconds: Double = 2 * 60 * 60
    public static let houseGrowthSeconds: Double = 60
    public static let trainingSeconds: Double = 5 * 60
    /// Realistic village walking pace in tiles/second. One tile is 3 m, so 0.48 ≈ 1.44 m/s.
    public static let carrierSpeedFoot: Double = 0.48
    public static let carrierSpeedDonkey: Double = 0.70
    /// Foot-traffic wear needed before a faint trail shows in the grass.
    /// Two stamps is one worker round-trip on a tile, so the first return trip
    /// already leaves a visible ślad.
    public static let pathFaintWear: UInt8 = 2
    /// Wear that turns a trail into a dirt path (`Wydeptana ścieżka`).
    /// Six stamps is three worker round-trips on the same meadow tile.
    public static let pathEstablishedWear: UInt8 = 6
    public static let pathMaxWear: UInt8 = 80
    public static let pathDirtSpeedBonusPercent = 10
    public static let pathStoneSpeedBonusPercent = 35
    /// Coarse decay pass so unused roads fade without a per-frame scan.
    public static let pathDecayIntervalSeconds: Double = 30
    /// Dirt and faint trails start losing wear after this much unused game time.
    public static let pathDirtIdleGraceSeconds: Double = 45 * 60
    /// Wear lost by unused dirt/faint tiles on each decay pass after the grace period.
    public static let pathDirtWearLossPerPass: UInt8 = 1
    /// Cobble stays intact through this much unused game time.
    public static let pathStoneIdleGraceSeconds: Double = 3 * 3600
    /// After this much unused game time, cobble falls back to a dirt path.
    public static let pathStoneToDirtSeconds: Double = 6 * 3600
    public static let pathUpgradeStonePerTile = 1
    /// Castle upgrades pave established dirt paths in this tile radius.
    public static let castlePathPaveRadius = 7
    /// Other building upgrades pave established dirt paths in this tile radius.
    public static let buildingPathPaveRadius = 4
    public static let carrierCapacityFoot = 1
    public static let carrierCapacityDonkey = 4
    public static let startingCivilians = 6
    /// Tutorial overlay and forced onboarding steps. Flip to `true` to restore the guided start.
    public static let tutorialEnabled = false
    public static let saplingGrowSeconds: Double = 40
    public static let growingMatureSeconds: Double = 80
    public static let stumpClearSeconds: Double = 18
    public static let plantingZoneRadius = 6
    public static let farmZoneRadius = 5
    public static let wheatSownSeconds: Double = 18
    public static let wheatSproutSeconds: Double = 28
    public static let wildlifePerForestCluster = 2
    public static let hunterProcessSeconds: Double = 12
    public static let hunterHuntSeconds: Double = 6
    public static let hunterWalkSpeed: Double = 0.45
    public static let scoutWalkSpeed: Double = 0.50
    public static let scoutStealthSpeed: Double = 0.32
    public static let scoutDashSpeed: Double = 1.20
    public static let scoutDashSeconds: Double = 1.15
    public static let scoutDashCooldown: Double = 6.5
    public static let scoutReconCooldown: Double = 9
    public static let scoutReconRadius: Double = 16
    public static let soldierWalkSpeed: Double = 0.46
    public static let battleMeleeSpeed: Double = 0.44
    public static let battleArcherSpeed: Double = 0.48
    /// Quaternius Walk clip length and the ground distance one cycle should cover.
    public static let walkClipSeconds: Double = 1.33
    public static let walkCycleMeters: Double = 1.40
    public static let scoutDetectRadius: Double = 8
    public static let scoutStealthDetectRadius: Double = 3.2
    public static let scoutHiddenDetectRadius: Double = 1.15
    public static let scoutVisionRadius: Double = 11
    public static let scoutStealthVisionRadius: Double = 7
    public static let scoutForestVisionRadius: Double = 5.5
    public static let battleVisionRadius: Double = 10
    public static let trainingOpponentName = "Trening — Własna baza"
    public static let flankDamageMultiplier: Double = 1.45
    public static let rearDamageMultiplier: Double = 1.85
    public static let archerRearBonus: Double = 0.35
    public static let mountainAmbushMultiplier: Double = 1.55
    public static let mountainTrailDetectRadius: Double = 3.6
    public static let experienceThresholds: [Double] = [
        0,
        7 * 24 * 60 * 60,
        30 * 24 * 60 * 60,
        90 * 24 * 60 * 60,
        180 * 24 * 60 * 60
    ]

    public static let starterGoods: [Good: Int] = [
        .planks: 800,
        .stone: 500,
        .logs: 20,
        .bread: 60,
        .meat: 20,
        .fish: 20,
        .wheat: 20,
        .water: 20
    ]
    public static let starterCoins = 250

    public static func definition(for kind: BuildingKind) -> BuildingDefinition {
        definitions[kind]!
    }

    public static let allKinds: [BuildingKind] = BuildingKind.allCases

    public static func workers(for kind: BuildingKind, level: Int) -> Int {
        let def = definition(for: kind)
        guard def.workersAtLevel1 > 0 else { return 0 }
        return def.workersAtLevel1 + max(0, level - 1) * def.extraWorkersPerLevel
    }

    public static func housing(for kind: BuildingKind, level: Int) -> Int {
        let caps = definition(for: kind).housingByLevel
        guard !caps.isEmpty else { return 0 }
        return caps[min(max(level, 1), caps.count) - 1]
    }

    /// Workplace cycle speed already used by Simulation: +15% per level above 1.
    public static func productionMultiplier(level: Int) -> Double {
        1.0 + 0.15 * Double(max(0, level - 1))
    }

    /// Castle levels speed up every workplace in the village.
    public static func castleProductionMultiplier(level: Int) -> Double {
        1.0 + 0.05 * Double(max(0, min(5, level) - 1))
    }

    /// Extra militia spawned from the castle during a siege.
    public static func castleGarrisonCount(level: Int) -> Int {
        let table = [2, 3, 4, 6, 8]
        return table[min(max(level, 1), table.count) - 1]
    }

    public static func defenderSlots(for kind: BuildingKind, level: Int) -> Int {
        let slots = definition(for: kind).defenderSlotsByLevel
        guard !slots.isEmpty else { return 0 }
        return slots[min(max(level, 1), slots.count) - 1]
    }

    public static func warehouseCapacity(for kind: BuildingKind, level: Int) -> Int {
        let caps = definition(for: kind).warehouseCapacityByLevel
        guard !caps.isEmpty else { return 0 }
        return caps[min(max(level, 1), caps.count) - 1]
    }

    public static func bufferCapacity(base: Int, level: Int) -> Int {
        base + max(0, level - 1) * 10
    }

    public static func battleHP(for kind: BuildingKind, level: Int) -> Int {
        let hp = definition(for: kind).battleHPByLevel
        guard !hp.isEmpty else { return 80 }
        return hp[min(max(level, 1), hp.count) - 1]
    }

    /// Primary output shown on multi-recipe workplace buttons.
    public static func recipeOutputGood(_ recipe: Recipe) -> Good? {
        Good.allCases.first { (recipe.outputs[$0] ?? 0) > 0 }
    }

    public static func recipeButtonTitle(_ recipe: Recipe) -> String {
        recipeOutputGood(recipe)?.polishName ?? "Produkt"
    }

    public static func upgradeCost(for kind: BuildingKind, toLevel: Int) -> (planks: Int, stone: Int, seconds: Double) {
        let def = definition(for: kind)
        if kind == .castle {
            let planks = 200 * toLevel
            let stone = 150 * toLevel
            let seconds = Double(toLevel) * 60 * 60
            return (planks, stone, seconds)
        }
        if def.isDefense {
            return (max(2, def.planksCost * toLevel), max(2, def.stoneCost * toLevel), def.constructionSeconds * Double(toLevel))
        }
        return (def.planksCost * toLevel, def.stoneCost * toLevel, def.constructionSeconds * Double(toLevel) * 1.5)
    }

    public static func experienceLevel(workSeconds: Double) -> Int {
        var level = 1
        for (index, threshold) in experienceThresholds.enumerated() where workSeconds >= threshold {
            level = index + 1
        }
        return min(5, level)
    }

    public static func experienceSpeedMultiplier(level: Int) -> Double {
        1.0 + 0.10 * Double(max(0, min(5, level) - 1))
    }

    public static func metersPerSecond(tilesPerSecond: Double) -> Double {
        max(0, tilesPerSecond) * Heightfield3D.metersPerTile
    }

    /// Playback rate that plants feet to the Walk clip instead of skating.
    public static func walkPlaybackSpeed(tilesPerSecond: Double) -> Double {
        let clipMetersPerSecond = walkCycleMeters / max(0.2, walkClipSeconds)
        let ratio = metersPerSecond(tilesPerSecond: tilesPerSecond) / clipMetersPerSecond
        return min(2.4, max(0.35, ratio))
    }

    public static func hungerEfficiency(missedMeals: Int) -> Double {
        switch missedMeals {
        case ...0: return 1.0
        case 1: return 0.75
        case 2: return 0.50
        default: return 0.25
        }
    }

    public static func unitEquipment(_ kind: UnitKind) -> [Good: Int] {
        switch kind {
        case .swordsman: return [.sword: 1, .shield: 1, .armor: 1]
        case .spearman: return [.spear: 1, .shield: 1, .armor: 1]
        case .archer: return [.bow: 1, .arrows: 1, .lightArmor: 1]
        }
    }

    public static func unitCoinCost(_ kind: UnitKind) -> Int {
        kind == .archer ? 40 : 50
    }

    public static let definitions: [BuildingKind: BuildingDefinition] = {
        func def(
            _ kind: BuildingKind,
            _ name: String,
            _ size: BuildingSizeClass,
            _ footprint: GridSize,
            maxLevel: Int = 3,
            planks: Int,
            stone: Int,
            build: Double,
            workers: Int = 0,
            extraWorkers: Int = 1,
            profession: Profession? = nil,
            recipes: [Recipe] = [],
            housing: [Int] = [],
            military: Int = 0,
            warehouse: [Int] = [],
            gather: [Terrain] = [],
            defense: Bool = false,
            hp: [Int] = [120, 180, 250],
            slots: [Int] = [0, 0, 0]
        ) -> BuildingDefinition {
            BuildingDefinition(
                kind: kind,
                polishName: name,
                sizeClass: size,
                footprint: footprint,
                maxLevel: maxLevel,
                planksCost: planks,
                stoneCost: stone,
                constructionSeconds: build,
                workersAtLevel1: workers,
                extraWorkersPerLevel: extraWorkers,
                profession: profession,
                recipes: recipes,
                housingByLevel: housing,
                militaryCapPerLevel: military,
                warehouseCapacityByLevel: warehouse,
                inputBufferBase: recipes.contains(where: { !$0.inputs.isEmpty }) ? buildingInputBuffer : 0,
                outputBufferBase: recipes.contains(where: { !$0.outputs.isEmpty || $0.producesDonkey }) ? buildingOutputBuffer : 0,
                gatherTerrain: gather,
                isDefense: defense,
                battleHPByLevel: hp,
                defenderSlotsByLevel: slots
            )
        }

        let small = GridSize(2, 2)
        let medium = GridSize(3, 3)
        let large = GridSize(4, 4)

        var map: [BuildingKind: BuildingDefinition] = [:]
        let items: [BuildingDefinition] = [
            def(.castle, "Zamek", .castle, GridSize(6, 6), maxLevel: 5, planks: 0, stone: 0, build: 0,
                housing: [6, 10, 14, 20, 28],
                warehouse: [1000, 1250, 1500, 1750, 2000],
                hp: [800, 1100, 1450, 1850, 2300],
                slots: [4, 6, 8, 10, 14]),
            def(.granary, "Spichlerz", .large, large, planks: 100, stone: 60, build: 20 * 60,
                warehouse: [1000, 1300, 1600], hp: [220, 300, 390]),
            def(.smallHouse, "Mały dom", .small, small, planks: 20, stone: 10, build: 3 * 60,
                housing: [10, 14, 18], hp: [90, 120, 150]),
            def(.mediumHouse, "Średni dom", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                housing: [25, 32, 40], hp: [140, 180, 230]),
            def(.largeHouse, "Duży dom", .large, large, planks: 100, stone: 60, build: 20 * 60,
                housing: [50, 60, 75], hp: [200, 260, 330]),
            def(.barracks, "Baraki", .large, large, planks: 100, stone: 60, build: 20 * 60,
                military: 50, hp: [260, 340, 430]),
            def(.forester, "Leśniczówka", .small, small, planks: 20, stone: 10, build: 3 * 60,
                workers: 1, profession: .forester,
                recipes: [Recipe(outputs: [:], cycleSeconds: 60)],
                gather: [.forest, .plains], hp: [80, 110, 140]),
            def(.woodcutter, "Chata drwala", .small, small, planks: 20, stone: 10, build: 3 * 60,
                workers: 1, profession: .woodcutter,
                recipes: [Recipe(outputs: [.logs: 1], cycleSeconds: 60)],
                gather: [.forest], hp: [80, 110, 140]),
            def(.sawmill, "Tartak", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 2, profession: .sawyer,
                recipes: [Recipe(inputs: [.logs: 1], outputs: [.planks: 2], cycleSeconds: 90)],
                hp: [140, 180, 230]),
            def(.hunter, "Chata myśliwego", .small, small, planks: 20, stone: 10, build: 3 * 60,
                workers: 1, profession: .hunter,
                recipes: [Recipe(outputs: [.meat: 1], cycleSeconds: 60)],
                gather: [.forest], hp: [80, 110, 140]),
            def(.quarry, "Kamieniołom", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 1, profession: .stonemason,
                recipes: [Recipe(outputs: [.stone: 1], cycleSeconds: 60)],
                gather: [.stone, .mountains], hp: [150, 200, 250]),
            def(.coalMine, "Kopalnia węgla", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 2, profession: .coalMiner,
                recipes: [Recipe(outputs: [.coal: 1], cycleSeconds: 60)],
                gather: [.coal, .mountains], hp: [150, 200, 250]),
            def(.ironMine, "Kopalnia żelaza", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 2, profession: .ironMiner,
                recipes: [Recipe(outputs: [.ironOre: 1], cycleSeconds: 60)],
                gather: [.iron, .mountains], hp: [150, 200, 250]),
            def(.goldMine, "Kopalnia złota", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 2, profession: .goldMiner,
                recipes: [Recipe(outputs: [.goldOre: 1], cycleSeconds: 60)],
                gather: [.gold, .mountains], hp: [150, 200, 250]),
            def(.wheatFarm, "Farma pszenicy", .small, small, planks: 100, stone: 60, build: 20 * 60,
                workers: 2, profession: .farmer,
                recipes: [Recipe(outputs: [.wheat: 1], cycleSeconds: 60)],
                gather: [.plains], hp: [180, 240, 310]),
            def(.mill, "Młyn", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 1, profession: .miller,
                recipes: [Recipe(inputs: [.wheat: 1], outputs: [.flour: 1], cycleSeconds: 90)],
                hp: [140, 180, 230]),
            def(.bakery, "Piekarnia", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 1, profession: .baker,
                recipes: [Recipe(inputs: [.flour: 1, .water: 1], outputs: [.bread: 1], cycleSeconds: 90)],
                hp: [140, 180, 230]),
            def(.waterworks, "Ujęcie wody", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 1, profession: .waterCarrier,
                recipes: [Recipe(outputs: [.water: 1], cycleSeconds: 60)],
                gather: [.water], hp: [130, 170, 220]),
            def(.pigFarm, "Hodowla świń", .large, large, planks: 100, stone: 60, build: 20 * 60,
                workers: 2, profession: .pigFarmer,
                recipes: [Recipe(inputs: [.wheat: 4, .water: 4], outputs: [.pig: 1], cycleSeconds: 10 * 60)],
                hp: [180, 240, 310]),
            def(.butcher, "Rzeźnia", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 1, profession: .butcher,
                recipes: [Recipe(inputs: [.pig: 1], outputs: [.meat: 2], cycleSeconds: 90)],
                hp: [140, 180, 230]),
            def(.fisher, "Chata rybaka", .small, small, planks: 20, stone: 10, build: 3 * 60,
                workers: 1, profession: .fisher,
                recipes: [Recipe(outputs: [.fish: 1], cycleSeconds: 60)],
                gather: [.water], hp: [80, 110, 140]),
            def(.ironSmelter, "Huta żelaza", .large, large, planks: 100, stone: 60, build: 20 * 60,
                workers: 2, profession: .ironSmelter,
                recipes: [Recipe(inputs: [.ironOre: 1, .coal: 1], outputs: [.iron: 1], cycleSeconds: 120)],
                hp: [200, 260, 330]),
            def(.goldSmelter, "Huta złota", .large, large, planks: 100, stone: 60, build: 20 * 60,
                workers: 2, profession: .goldSmelter,
                recipes: [Recipe(inputs: [.goldOre: 1, .coal: 1], outputs: [.gold: 1], cycleSeconds: 120)],
                hp: [200, 260, 330]),
            def(.mint, "Mennica", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 1, profession: .minter,
                recipes: [Recipe(inputs: [.gold: 1], outputs: [.coins: 10], cycleSeconds: 60)],
                hp: [140, 180, 230]),
            def(.weaponsmith, "Kuźnia broni", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 2, profession: .weaponsmith,
                recipes: [
                    Recipe(inputs: [.iron: 2, .coal: 1], outputs: [.sword: 1], cycleSeconds: 5 * 60),
                    Recipe(inputs: [.iron: 1, .coal: 1, .planks: 1], outputs: [.spear: 1], cycleSeconds: 5 * 60)
                ],
                hp: [150, 200, 250]),
            def(.armorer, "Płatnerz", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 1, profession: .armorer,
                recipes: [
                    Recipe(inputs: [.planks: 2, .iron: 1], outputs: [.shield: 1], cycleSeconds: 5 * 60),
                    Recipe(inputs: [.iron: 4, .coal: 2], outputs: [.armor: 1], cycleSeconds: 8 * 60),
                    Recipe(inputs: [.iron: 2, .coal: 1], outputs: [.lightArmor: 1], cycleSeconds: 5 * 60)
                ],
                hp: [150, 200, 250]),
            def(.bowyer, "Łuczarz", .medium, medium, planks: 50, stone: 30, build: 8 * 60,
                workers: 1, profession: .bowyer,
                recipes: [
                    Recipe(inputs: [.planks: 2], outputs: [.bow: 1], cycleSeconds: 5 * 60),
                    Recipe(inputs: [.planks: 1, .iron: 1], outputs: [.arrows: 1], cycleSeconds: 5 * 60)
                ],
                hp: [140, 180, 230]),
            def(.donkeyFarm, "Hodowla osłów", .large, large, planks: 100, stone: 60, build: 20 * 60,
                workers: 1, profession: .donkeyBreeder,
                recipes: [Recipe(inputs: [.wheat: 4, .water: 4], outputs: [:], cycleSeconds: 15 * 60, producesDonkey: true)],
                hp: [180, 240, 310]),
            def(.wall, "Mur", .wall, GridSize(1, 1), planks: 0, stone: 2, build: 30,
                defense: true, hp: [80, 130, 190], slots: [1, 2, 3]),
            def(.gate, "Brama", .gate, GridSize(3, 1), planks: 20, stone: 20, build: 2 * 60,
                defense: true, hp: [160, 230, 310], slots: [2, 3, 4]),
            def(.defenseTower, "Wieża obronna", .tower, GridSize(2, 2), planks: 30, stone: 50, build: 5 * 60,
                defense: true, hp: [220, 320, 430], slots: [3, 5, 7])
        ]
        for item in items {
            map[item.kind] = item
        }
        return map
    }()
}
