import Foundation

public struct GameMap: Codable, Equatable, Sendable {
    public var size: Int
    public var terrain: [Terrain]
    public var trees: [Bool]
    public var seed: UInt64

    public init(size: Int = Catalog.mapSize, terrain: [Terrain], trees: [Bool], seed: UInt64) {
        self.size = size
        self.terrain = terrain
        self.trees = trees
        self.seed = seed
    }

    public func inBounds(_ point: GridPoint) -> Bool {
        point.x >= 0 && point.y >= 0 && point.x < size && point.y < size
    }

    public func index(_ point: GridPoint) -> Int {
        point.y * size + point.x
    }

    public func point(at index: Int) -> GridPoint {
        GridPoint(index % size, index / size)
    }

    public func terrain(at point: GridPoint) -> Terrain {
        terrain[index(point)]
    }

    public func hasTree(at point: GridPoint) -> Bool {
        trees[index(point)]
    }

    public mutating func setTerrain(_ value: Terrain, at point: GridPoint) {
        terrain[index(point)] = value
    }

    public mutating func setTree(_ value: Bool, at point: GridPoint) {
        trees[index(point)] = value
        if value {
            terrain[index(point)] = .forest
        } else if terrain[index(point)] == .forest {
            terrain[index(point)] = .plains
        }
    }

    public func count(of terrainKind: Terrain) -> Int {
        terrain.filter { $0 == terrainKind }.count
    }

    public var treeCount: Int {
        trees.filter { $0 }.count
    }

    public func resourceSignature() -> [String: Int] {
        [
            "forest": count(of: .forest),
            "mountains": count(of: .mountains),
            "water": count(of: .water),
            "coal": count(of: .coal),
            "iron": count(of: .iron),
            "gold": count(of: .gold),
            "trees": treeCount
        ]
    }

    public func points(of kind: Terrain) -> [GridPoint] {
        var result: [GridPoint] = []
        result.reserveCapacity(count(of: kind))
        for i in terrain.indices where terrain[i] == kind {
            result.append(point(at: i))
        }
        return result
    }

    public func treePoints() -> [GridPoint] {
        var result: [GridPoint] = []
        for i in trees.indices where trees[i] {
            result.append(point(at: i))
        }
        return result
    }

    public func nearestPoint(from origin: GridPoint, matching: (GridPoint) -> Bool, candidates: [GridPoint]) -> GridPoint? {
        var best: GridPoint?
        var bestDist = Int.max
        for point in candidates where matching(point) {
            let dist = origin.manhattan(to: point)
            if dist < bestDist {
                bestDist = dist
                best = point
            }
        }
        return best
    }
}

public enum MapGenerator {
    public static let forestTiles = 1200
    public static let mountainTiles = 520
    public static let waterTiles = 380
    public static let coalDeposits = 36
    public static let ironDeposits = 28
    public static let goldDeposits = 16

    public static func generate(seed: UInt64) -> GameMap {
        var rng = SeededRNG(seed: seed)
        let size = Catalog.mapSize
        var terrain = Array(repeating: Terrain.plains, count: size * size)
        var trees = Array(repeating: false, count: size * size)

        for y in 40..<60 {
            for x in 40..<60 {
                terrain[y * size + x] = .plains
            }
        }
        growBlob(kind: .water, target: waterTiles, terrain: &terrain, size: size, rng: &rng, seeds: 4)
        growBlob(kind: .mountains, target: mountainTiles, terrain: &terrain, size: size, rng: &rng, seeds: 5)
        growBlob(kind: .forest, target: forestTiles, terrain: &terrain, size: size, rng: &rng, seeds: 7)
        for y in 40..<60 {
            for x in 40..<60 {
                terrain[y * size + x] = .plains
            }
        }

        placeDeposits(kind: .coal, count: coalDeposits, terrain: &terrain, size: size, rng: &rng)
        placeDeposits(kind: .iron, count: ironDeposits, terrain: &terrain, size: size, rng: &rng)
        placeDeposits(kind: .gold, count: goldDeposits, terrain: &terrain, size: size, rng: &rng)

        for i in 0..<terrain.count where terrain[i] == .forest {
            trees[i] = true
        }

        var map = GameMap(size: size, terrain: terrain, trees: trees, seed: seed)
        ensureCastleSpace(&map)
        return map
    }

    public static func fairSignature() -> [String: Int] {
        [
            "forest": forestTiles,
            "mountains": mountainTiles,
            "water": waterTiles,
            "coal": coalDeposits,
            "iron": ironDeposits,
            "gold": goldDeposits,
            "trees": forestTiles
        ]
    }

    private static func growBlob(
        kind: Terrain,
        target: Int,
        terrain: inout [Terrain],
        size: Int,
        rng: inout SeededRNG,
        seeds: Int
    ) {
        var frontier: [GridPoint] = []
        for _ in 0..<seeds {
            var point = GridPoint(rng.int(in: 4..<(size - 4)), rng.int(in: 4..<(size - 4)))
            if (40..<60).contains(point.x) && (40..<60).contains(point.y) {
                point = GridPoint(rng.int(in: 4..<36), rng.int(in: 4..<36))
            }
            let idx = point.y * size + point.x
            if terrain[idx] == .plains {
                terrain[idx] = kind
                frontier.append(point)
            }
        }

        var placed = terrain.filter { $0 == kind }.count
        var guardCounter = 0
        while placed < target && guardCounter < target * 200 {
            guardCounter += 1
            if frontier.isEmpty {
                let point = GridPoint(rng.int(in: 0..<size), rng.int(in: 0..<size))
                frontier.append(point)
            }
            let origin = frontier[rng.int(in: 0..<frontier.count)]
            let next = origin.neighbors4[rng.int(in: 0..<4)]
            guard next.x >= 0, next.y >= 0, next.x < size, next.y < size else { continue }
            let idx = next.y * size + next.x
            if terrain[idx] == .plains && !((40..<60).contains(next.x) && (40..<60).contains(next.y)) {
                terrain[idx] = kind
                frontier.append(next)
                placed += 1
            }
        }
    }

    private static func placeDeposits(
        kind: Terrain,
        count: Int,
        terrain: inout [Terrain],
        size: Int,
        rng: inout SeededRNG
    ) {
        var placed = 0
        var attempts = 0
        while placed < count && attempts < count * 80 {
            attempts += 1
            let point = GridPoint(rng.int(in: 2..<(size - 2)), rng.int(in: 2..<(size - 2)))
            let idx = point.y * size + point.x
            let nearMountain = point.neighbors8.contains { neighbor in
                neighbor.x >= 0 && neighbor.y >= 0 && neighbor.x < size && neighbor.y < size
                    && terrain[neighbor.y * size + neighbor.x] == .mountains
            }
            if terrain[idx] == .plains && nearMountain && !((40..<60).contains(point.x) && (40..<60).contains(point.y)) {
                terrain[idx] = kind
                placed += 1
            }
        }
        while placed < count {
            let point = GridPoint(rng.int(in: 1..<(size - 1)), rng.int(in: 1..<(size - 1)))
            let idx = point.y * size + point.x
            if terrain[idx] == .plains && !((40..<60).contains(point.x) && (40..<60).contains(point.y)) {
                terrain[idx] = kind
                placed += 1
            }
        }
    }

    private static func ensureCastleSpace(_ map: inout GameMap) {
        if firstValidCastleOrigin(on: map, occupied: { _ in false }) != nil {
            return
        }
        for y in 38..<62 {
            for x in 38..<62 {
                let point = GridPoint(x, y)
                map.setTerrain(.plains, at: point)
                map.setTree(false, at: point)
            }
        }
    }

    public static func firstValidCastleOrigin(on map: GameMap, occupied: (GridPoint) -> Bool) -> GridPoint? {
        for y in 0...(map.size - 6) {
            for x in 0...(map.size - 6) {
                let origin = GridPoint(x, y)
                if canPlaceCastle(origin: origin, on: map, occupied: occupied) {
                    return origin
                }
            }
        }
        return nil
    }

    public static func canPlaceCastle(origin: GridPoint, on map: GameMap, occupied: (GridPoint) -> Bool) -> Bool {
        for dy in 0..<6 {
            for dx in 0..<6 {
                let point = GridPoint(origin.x + dx, origin.y + dy)
                if !map.inBounds(point) { return false }
                if map.terrain(at: point) != .plains { return false }
                if occupied(point) { return false }
            }
        }
        return true
    }
}
