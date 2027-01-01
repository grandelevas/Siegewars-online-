import Foundation

public struct GameMap: Codable, Equatable, Sendable {
    public var size: Int
    public var terrain: [Terrain]
    public var trees: [Bool]
    public var treeEntities: [TreeEntity]
    public var nextTreeID: Int
    public var seed: UInt64

    public init(
        size: Int = Catalog.mapSize,
        terrain: [Terrain],
        trees: [Bool],
        seed: UInt64,
        treeEntities: [TreeEntity] = [],
        nextTreeID: Int = 1
    ) {
        self.size = size
        self.terrain = terrain
        self.trees = trees
        self.seed = seed
        self.treeEntities = treeEntities
        self.nextTreeID = nextTreeID
        if self.treeEntities.isEmpty && trees.contains(true) {
            ForestEcology.populateForest(&self)
        } else {
            syncTreeFlags()
        }
    }

    enum CodingKeys: String, CodingKey {
        case size, terrain, trees, treeEntities, nextTreeID, seed
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        size = try container.decode(Int.self, forKey: .size)
        terrain = try container.decode([Terrain].self, forKey: .terrain)
        trees = try container.decode([Bool].self, forKey: .trees)
        seed = try container.decode(UInt64.self, forKey: .seed)
        treeEntities = try container.decodeIfPresent([TreeEntity].self, forKey: .treeEntities) ?? []
        nextTreeID = try container.decodeIfPresent(Int.self, forKey: .nextTreeID) ?? 1
        if treeEntities.isEmpty && trees.contains(true) {
            ForestEcology.populateForest(&self)
        } else {
            syncTreeFlags()
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(size, forKey: .size)
        try container.encode(terrain, forKey: .terrain)
        try container.encode(trees, forKey: .trees)
        try container.encode(treeEntities, forKey: .treeEntities)
        try container.encode(nextTreeID, forKey: .nextTreeID)
        try container.encode(seed, forKey: .seed)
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
        if value {
            if !hasTree(at: point) {
                _ = ForestEcology.plantSapling(&self, at: point, planted: false)
                if let index = treeEntities.lastIndex(where: { $0.tile == point }) {
                    treeEntities[index].stage = .mature
                    treeEntities[index].growth = 1
                }
            }
            terrain[index(point)] = .forest
        } else {
            treeEntities.removeAll { $0.tile == point }
            if terrain[index(point)] == .forest {
                terrain[index(point)] = .plains
            }
        }
        syncTreeFlags()
        VillageLife.invalidateWorkTargetCache()
    }

    public mutating func syncTreeFlags() {
        if trees.count != size * size {
            trees = Array(repeating: false, count: size * size)
        }
        for i in trees.indices {
            trees[i] = false
        }
        for tree in treeEntities where tree.isLiving {
            let tile = tree.tile
            guard inBounds(tile) else { continue }
            trees[index(tile)] = true
            if terrain[index(tile)] == .plains {
                terrain[index(tile)] = .forest
            }
        }
        for i in terrain.indices where terrain[i] == .forest && !trees[i] {
            terrain[i] = .plains
        }
    }

    public func count(of terrainKind: Terrain) -> Int {
        terrain.filter { $0 == terrainKind }.count
    }

    public var treeCount: Int {
        trees.filter { $0 }.count
    }

    public var livingTreeCount: Int {
        treeEntities.filter(\.isLiving).count
    }

    public func resourceSignature() -> [String: Int] {
        [
            "forest": count(of: .forest),
            "mountains": count(of: .mountains),
            "mountainTrail": count(of: .mountainTrail),
            "water": count(of: .water),
            "stone": count(of: .stone),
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
    public static let mountainTrailTiles = 96
    public static let mountainPeakTiles = mountainTiles - mountainTrailTiles
    public static let waterTiles = 380
    public static let stoneDeposits = 48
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
        carveMountainTrails(terrain: &terrain, size: size, rng: &rng)
        connectMountainPasses(terrain: &terrain, size: size)
        growBlob(kind: .forest, target: forestTiles, terrain: &terrain, size: size, rng: &rng, seeds: 7)
        for y in 40..<60 {
            for x in 40..<60 {
                terrain[y * size + x] = .plains
            }
        }

        placeDeposits(kind: .stone, count: stoneDeposits, terrain: &terrain, size: size, rng: &rng)
        placeDeposits(kind: .coal, count: coalDeposits, terrain: &terrain, size: size, rng: &rng)
        placeDeposits(kind: .iron, count: ironDeposits, terrain: &terrain, size: size, rng: &rng)
        placeDeposits(kind: .gold, count: goldDeposits, terrain: &terrain, size: size, rng: &rng)

        for i in 0..<terrain.count where terrain[i] == .forest {
            trees[i] = true
        }

        var map = GameMap(size: size, terrain: terrain, trees: trees, seed: seed)
        ForestEcology.populateForest(&map)
        ensureCastleSpace(&map)
        return map
    }

    public static func fairSignature() -> [String: Int] {
        [
            "forest": forestTiles,
            "water": waterTiles,
            "stone": stoneDeposits,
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

    private static func carveMountainTrails(terrain: inout [Terrain], size: Int, rng: inout SeededRNG) {
        var carved = 0
        var attempts = 0
        while carved < mountainTrailTiles && attempts < mountainTrailTiles * 50 {
            attempts += 1
            let start = GridPoint(rng.int(in: 2..<(size - 2)), rng.int(in: 2..<(size - 2)))
            guard terrain[start.y * size + start.x] == .mountains else { continue }
            var current = start
            var previous = start
            let steps = 10 + rng.int(in: 0..<10)
            for step in 0..<steps where carved < mountainTrailTiles {
                carved += carveTrailTile(current, terrain: &terrain, size: size)
                let options = current.neighbors4.filter { next in
                    next.x > 1 && next.y > 1 && next.x < size - 1 && next.y < size - 1
                        && terrain[next.y * size + next.x] == .mountains
                }
                if options.isEmpty { break }
                let forward = options.filter { $0 != previous }
                let next = (forward.isEmpty || rng.int(in: 0..<5) == 0)
                    ? options[rng.int(in: 0..<options.count)]
                    : forward[rng.int(in: 0..<forward.count)]
                if carved < mountainTrailTiles, step % 2 == 0 {
                    let widen = GridPoint(current.x + (next.y - current.y), current.y - (next.x - current.x))
                    carved += carveTrailTile(widen, terrain: &terrain, size: size)
                }
                previous = current
                current = next
            }
        }
        var fillGuard = 0
        while carved < mountainTrailTiles && fillGuard < mountainTrailTiles * 80 {
            fillGuard += 1
            let point = GridPoint(rng.int(in: 1..<(size - 1)), rng.int(in: 1..<(size - 1)))
            let nearTrail = point.neighbors8.contains { neighbor in
                neighbor.x >= 0 && neighbor.y >= 0 && neighbor.x < size && neighbor.y < size
                    && terrain[neighbor.y * size + neighbor.x] == .mountainTrail
            }
            if terrain[point.y * size + point.x] == .mountains
                && nearTrail
                && !((40..<60).contains(point.x) && (40..<60).contains(point.y)) {
                terrain[point.y * size + point.x] = .mountainTrail
                carved += 1
            }
        }
        fillGuard = 0
        while carved < mountainTrailTiles && fillGuard < mountainTrailTiles * 80 {
            fillGuard += 1
            let point = GridPoint(rng.int(in: 1..<(size - 1)), rng.int(in: 1..<(size - 1)))
            let idx = point.y * size + point.x
            if terrain[idx] == .mountains && !((40..<60).contains(point.x) && (40..<60).contains(point.y)) {
                terrain[idx] = .mountainTrail
                carved += 1
            }
        }
    }

    /// Guarantees every carved pass touches the valley meadow so units can walk in.
    private static func connectMountainPasses(terrain: inout [Terrain], size: Int) {
        func index(_ point: GridPoint) -> Int { point.y * size + point.x }
        func inBounds(_ point: GridPoint) -> Bool {
            point.x >= 0 && point.y >= 0 && point.x < size && point.y < size
        }
        func walkable(_ point: GridPoint) -> Bool {
            guard inBounds(point) else { return false }
            switch terrain[index(point)] {
            case .water, .mountains: return false
            default: return true
            }
        }

        var reachable = Array(repeating: false, count: size * size)
        var queue: [GridPoint] = []
        for y in 40..<60 {
            for x in 40..<60 {
                let point = GridPoint(x, y)
                if walkable(point) {
                    reachable[index(point)] = true
                    queue.append(point)
                }
            }
        }
        var cursor = 0
        while cursor < queue.count {
            let current = queue[cursor]
            cursor += 1
            for neighbor in current.neighbors4 where walkable(neighbor) && !reachable[index(neighbor)] {
                reachable[index(neighbor)] = true
                queue.append(neighbor)
            }
        }

        var trails: [GridPoint] = []
        for y in 0..<size {
            for x in 0..<size where terrain[y * size + x] == .mountainTrail {
                trails.append(GridPoint(x, y))
            }
        }

        for trail in trails where !reachable[index(trail)] {
            var cameFrom: [Int: Int] = [:]
            var seen: Set<Int> = [index(trail)]
            var search = [trail]
            var found: GridPoint?
            var head = 0
            while head < search.count {
                let current = search[head]
                head += 1
                if reachable[index(current)] {
                    found = current
                    break
                }
                for neighbor in current.neighbors4 where inBounds(neighbor) {
                    let nIndex = index(neighbor)
                    if seen.contains(nIndex) { continue }
                    let kind = terrain[nIndex]
                    if kind == .water { continue }
                    seen.insert(nIndex)
                    cameFrom[nIndex] = index(current)
                    search.append(neighbor)
                }
            }
            guard var cursorIndex = found.map(index) else { continue }
            let startIndex = index(trail)
            while cursorIndex != startIndex {
                if terrain[cursorIndex] == .mountains {
                    terrain[cursorIndex] = .mountainTrail
                }
                reachable[cursorIndex] = true
                guard let previous = cameFrom[cursorIndex] else { break }
                cursorIndex = previous
            }
            reachable[startIndex] = true
            queue.append(trail)
            while cursor < queue.count {
                let current = queue[cursor]
                cursor += 1
                for neighbor in current.neighbors4 where walkable(neighbor) && !reachable[index(neighbor)] {
                    reachable[index(neighbor)] = true
                    queue.append(neighbor)
                }
            }
        }

        // Widen diagonal-only squeezes so A* corner cutting cannot seal a pass.
        for y in 1..<(size - 1) {
            for x in 1..<(size - 1) where terrain[y * size + x] == .mountainTrail {
                let point = GridPoint(x, y)
                let openSides = point.neighbors4.filter { walkable($0) }.count
                if openSides == 0 {
                    if let carve = point.neighbors4.first(where: { inBounds($0) && terrain[index($0)] == .mountains }) {
                        terrain[index(carve)] = .mountainTrail
                    }
                }
            }
        }
    }

    private static func carveTrailTile(_ point: GridPoint, terrain: inout [Terrain], size: Int) -> Int {
        guard point.x > 1, point.y > 1, point.x < size - 1, point.y < size - 1 else { return 0 }
        guard !((40..<60).contains(point.x) && (40..<60).contains(point.y)) else { return 0 }
        let idx = point.y * size + point.x
        guard terrain[idx] == .mountains else { return 0 }
        terrain[idx] = .mountainTrail
        return 1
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
        map.syncTreeFlags()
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
