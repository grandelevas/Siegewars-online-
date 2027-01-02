import Foundation

public struct TreeEntity: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var x: Double
    public var y: Double
    public var species: TreeSpecies
    public var stage: TreeStage
    public var growth: Double
    public var planted: Bool

    public init(
        id: Int,
        x: Double,
        y: Double,
        species: TreeSpecies,
        stage: TreeStage = .mature,
        growth: Double = 1,
        planted: Bool = false
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.species = species
        self.stage = stage
        self.growth = growth
        self.planted = planted
    }

    public var tile: GridPoint {
        GridPoint(Int(floor(x)), Int(floor(y)))
    }

    public var isLiving: Bool {
        stage.isLiving
    }
}

public struct PlantingZone: Codable, Equatable, Sendable {
    public var buildingID: Int
    public var center: GridPoint
    public var radius: Int

    public init(buildingID: Int, center: GridPoint, radius: Int = Catalog.plantingZoneRadius) {
        self.buildingID = buildingID
        self.center = center
        self.radius = radius
    }

    public func contains(_ point: GridPoint) -> Bool {
        center.manhattan(to: point) <= radius
    }
}

public enum ForestEcology {
    public static let treesPerForestTile = 1

    public static func species(for point: GridPoint, salt: Int) -> TreeSpecies {
        let value = abs(point.x &* 73856093 ^ point.y &* 19349663 ^ salt &* 83492791)
        switch value % 3 {
        case 0: return .pine
        case 1: return .oak
        default: return .spruce
        }
    }

    public static func populateForest(_ map: inout GameMap) {
        var entities: [TreeEntity] = []
        var nextID = 1
        for y in 0..<map.size {
            for x in 0..<map.size {
                let point = GridPoint(x, y)
                guard map.terrain(at: point) == .forest || map.trees[map.index(point)] else { continue }
                let ox = 0.38 + Double((abs(x * 17 + y * 9) % 24)) / 100.0
                let oy = 0.38 + Double((abs(x * 11 + y * 19) % 24)) / 100.0
                entities.append(
                    TreeEntity(
                        id: nextID,
                        x: Double(x) + ox,
                        y: Double(y) + oy,
                        species: species(for: point, salt: 1),
                        stage: .mature,
                        growth: 1
                    )
                )
                nextID += 1
            }
        }
        map.treeEntities = entities
        map.nextTreeID = nextID
        map.syncTreeFlags()
    }

    public static func migrateLegacyTrees(_ map: inout GameMap) {
        guard map.treeEntities.isEmpty else {
            map.syncTreeFlags()
            return
        }
        populateForest(&map)
    }

    public static func livingTrees(on map: GameMap, at tile: GridPoint) -> [TreeEntity] {
        map.treeEntities.filter { $0.tile == tile && $0.isLiving }
    }

    public static func nearestMatureTree(on map: GameMap, from origin: GridPoint) -> TreeEntity? {
        map.treeEntities
            .filter { $0.stage == .mature }
            .min { lhs, rhs in
                origin.manhattan(to: lhs.tile) < origin.manhattan(to: rhs.tile)
            }
    }

    public static func coverNearby(on map: GameMap, x: Double, y: Double, radius: Double = 1.15) -> Bool {
        map.treeEntities.contains { tree in
            tree.stage.providesCover && hypot(tree.x - x, tree.y - y) <= radius
        }
    }

    public static func matureClusterCount(on map: GameMap, around center: GridPoint, radius: Int) -> Int {
        map.treeEntities.filter { tree in
            tree.stage == .mature && center.manhattan(to: tree.tile) <= radius
        }.count
    }

    @discardableResult
    public static func fell(_ map: inout GameMap, treeID: Int) -> TreeEntity? {
        guard let index = map.treeEntities.firstIndex(where: { $0.id == treeID }) else { return nil }
        guard map.treeEntities[index].stage == .mature else { return nil }
        map.treeEntities[index].stage = .stump
        map.treeEntities[index].growth = 0
        map.syncTreeFlags()
        VillageLife.invalidateWorkTargetCache()
        return map.treeEntities[index]
    }

    public static func plantSapling(_ map: inout GameMap, at point: GridPoint, planted: Bool = true) -> TreeEntity? {
        guard map.inBounds(point) else { return nil }
        guard map.terrain(at: point) == .plains || map.terrain(at: point) == .forest else { return nil }
        let living = livingTrees(on: map, at: point)
        guard living.count < 3 else { return nil }
        let id = map.nextTreeID
        map.nextTreeID += 1
        let ox = 0.28 + Double(id % 5) * 0.1
        let oy = 0.30 + Double((id / 3) % 5) * 0.1
        let tree = TreeEntity(
            id: id,
            x: Double(point.x) + min(0.78, ox),
            y: Double(point.y) + min(0.78, oy),
            species: species(for: point, salt: id),
            stage: .sapling,
            growth: 0,
            planted: planted
        )
        map.treeEntities.append(tree)
        map.syncTreeFlags()
        VillageLife.invalidateWorkTargetCache()
        return tree
    }

    public static func advanceGrowth(_ map: inout GameMap, dt: Double) {
        var write = 0
        var flagsChanged = false
        var matured = false
        for read in map.treeEntities.indices {
            var tree = map.treeEntities[read]
            let previousStage = tree.stage
            switch tree.stage {
            case .sapling:
                tree.growth += dt / Catalog.saplingGrowSeconds
                if tree.growth >= 1 {
                    tree.stage = .growing
                    tree.growth = 0
                }
            case .growing:
                tree.growth += dt / Catalog.growingMatureSeconds
                if tree.growth >= 1 {
                    tree.stage = .mature
                    tree.growth = 1
                    matured = true
                }
            case .stump:
                tree.growth += dt / Catalog.stumpClearSeconds
                if tree.growth >= 1 {
                    flagsChanged = true
                    continue
                }
            case .mature:
                map.treeEntities[write] = tree
                write += 1
                continue
            }
            if tree.stage != previousStage {
                flagsChanged = true
            }
            map.treeEntities[write] = tree
            write += 1
        }
        if write != map.treeEntities.count {
            map.treeEntities.removeLast(map.treeEntities.count - write)
            flagsChanged = true
        }
        if flagsChanged {
            map.syncTreeFlags()
        }
        if matured {
            VillageLife.invalidateWorkTargetCache()
        }
    }
}
