import Foundation

/// Continuous 3D heightfield sampled from `GameMap`. Water sits below y = 0,
/// meadows roll gently, beaches hug the shoreline, and alpine peaks are carved
/// by walkable mountain passes. Units stay in meters with +Y up.
public enum Heightfield3D {
    public static let metersPerTile: Double = 3
    public static let chunkTiles: Int = 16
    public static let waterLevel: Double = 0
    public static let skirtDrop: Double = 2.4

    public struct Sample: Equatable, Sendable {
        public var height: Double
        public var grass: Double
        public var dirt: Double
        public var rock: Double
        public var snow: Double
        public var sand: Double
        public var waterDepth: Double

        public init(
            height: Double,
            grass: Double,
            dirt: Double,
            rock: Double,
            snow: Double,
            sand: Double,
            waterDepth: Double
        ) {
            self.height = height
            self.grass = grass
            self.dirt = dirt
            self.rock = rock
            self.snow = snow
            self.sand = sand
            self.waterDepth = waterDepth
        }
    }

    public static func worldX(gridX: Double) -> Double {
        finite(gridX) * metersPerTile
    }

    public static func worldZ(gridY: Double) -> Double {
        finite(gridY) * metersPerTile
    }

    public static func gridX(worldX: Double) -> Double {
        finite(worldX) / metersPerTile
    }

    public static func gridY(worldZ: Double) -> Double {
        finite(worldZ) / metersPerTile
    }

    public static func worldSize(mapSize: Int) -> Double {
        Double(max(mapSize, 0)) * metersPerTile
    }

    public static func chunkCount(mapSize: Int) -> Int {
        (max(mapSize, 0) + chunkTiles - 1) / chunkTiles
    }

    public static func tile(containingWorldX x: Double, z: Double, mapSize: Int) -> GridPoint {
        let gx = Int(floor(gridX(worldX: x)))
        let gy = Int(floor(gridY(worldZ: z)))
        let maxIndex = max(mapSize - 1, 0)
        return GridPoint(min(max(gx, 0), maxIndex), min(max(gy, 0), maxIndex))
    }

    public static func sample(map: GameMap, gridX: Double, gridY: Double) -> Sample {
        let x = finite(gridX)
        let y = finite(gridY)
        let x0 = Int(floor(x))
        let y0 = Int(floor(y))
        let tx = x - Double(x0)
        let ty = y - Double(y0)
        let s00 = cornerSample(map: map, x: x0, y: y0)
        let s10 = cornerSample(map: map, x: x0 + 1, y: y0)
        let s01 = cornerSample(map: map, x: x0, y: y0 + 1)
        let s11 = cornerSample(map: map, x: x0 + 1, y: y0 + 1)
        return mix(mix(s00, s10, tx), mix(s01, s11, tx), ty)
    }

    /// Precomputed tile samples so terrain baking interpolates in microseconds
    /// instead of re-running shoreline scans for every pixel.
    public struct Field: Sendable {
        public let mapSize: Int
        public let seed: UInt64
        private let tiles: [Sample]

        public init(map: GameMap) {
            mapSize = max(map.size, 0)
            seed = map.seed
            var built: [Sample] = []
            built.reserveCapacity(mapSize * mapSize)
            if mapSize > 0 {
                for y in 0..<mapSize {
                    for x in 0..<mapSize {
                        built.append(Heightfield3D.tileSample(map: map, point: GridPoint(x, y)))
                    }
                }
            }
            tiles = built
        }

        public func tileSample(x: Int, y: Int) -> Sample {
            guard mapSize > 0, !tiles.isEmpty else {
                return Sample(
                    height: 0.48,
                    grass: 0.9,
                    dirt: 0.1,
                    rock: 0,
                    snow: 0,
                    sand: 0,
                    waterDepth: 0
                )
            }
            let cx = min(max(x, 0), mapSize - 1)
            let cy = min(max(y, 0), mapSize - 1)
            return tiles[cy * mapSize + cx]
        }

        public func cornerSample(x: Int, y: Int) -> Sample {
            var height = 0.0
            var grass = 0.0
            var dirt = 0.0
            var rock = 0.0
            var snow = 0.0
            var sand = 0.0
            var weight = 0.0
            for oy in -1...0 {
                for ox in -1...0 {
                    let tile = tileSample(x: x + ox, y: y + oy)
                    height += tile.height
                    grass += tile.grass
                    dirt += tile.dirt
                    rock += tile.rock
                    snow += tile.snow
                    sand += tile.sand
                    weight += 1
                }
            }
            let inv = 1 / max(weight, 1)
            height *= inv
            grass *= inv
            dirt *= inv
            rock *= inv
            snow *= inv
            sand *= inv
            let depth = max(0, waterLevel - height)
            return Sample(
                height: height,
                grass: grass,
                dirt: dirt,
                rock: rock,
                snow: snow,
                sand: sand,
                waterDepth: depth
            )
        }

        public func sample(gridX: Double, gridY: Double) -> Sample {
            let x = finite(gridX)
            let y = finite(gridY)
            let x0 = Int(floor(x))
            let y0 = Int(floor(y))
            let tx = x - Double(x0)
            let ty = y - Double(y0)
            let s00 = cornerSample(x: x0, y: y0)
            let s10 = cornerSample(x: x0 + 1, y: y0)
            let s01 = cornerSample(x: x0, y: y0 + 1)
            let s11 = cornerSample(x: x0 + 1, y: y0 + 1)
            return mix(mix(s00, s10, tx), mix(s01, s11, tx), ty)
        }

        public func height(gridX: Double, gridY: Double) -> Double {
            let x = finite(gridX)
            let y = finite(gridY)
            let x0 = Int(floor(x))
            let y0 = Int(floor(y))
            let tx = x - Double(x0)
            let ty = y - Double(y0)
            let h00 = cornerHeight(x: x0, y: y0)
            let h10 = cornerHeight(x: x0 + 1, y: y0)
            let h01 = cornerHeight(x: x0, y: y0 + 1)
            let h11 = cornerHeight(x: x0 + 1, y: y0 + 1)
            let h0 = h00 + (h10 - h00) * tx
            let h1 = h01 + (h11 - h01) * tx
            return h0 + (h1 - h0) * ty
        }

        private func cornerHeight(x: Int, y: Int) -> Double {
            var height = 0.0
            var weight = 0.0
            for oy in -1...0 {
                for ox in -1...0 {
                    height += tileSample(x: x + ox, y: y + oy).height
                    weight += 1
                }
            }
            return height / max(weight, 1)
        }
    }

    public static func height(map: GameMap, gridX: Double, gridY: Double) -> Double {
        sample(map: map, gridX: gridX, gridY: gridY).height
    }

    public static func cornerSample(map: GameMap, x: Int, y: Int) -> Sample {
        var height = 0.0
        var grass = 0.0
        var dirt = 0.0
        var rock = 0.0
        var snow = 0.0
        var sand = 0.0
        var weight = 0.0
        for oy in -1...0 {
            for ox in -1...0 {
                let point = GridPoint(x + ox, y + oy)
                let tile = tileSample(map: map, point: point)
                height += tile.height
                grass += tile.grass
                dirt += tile.dirt
                rock += tile.rock
                snow += tile.snow
                sand += tile.sand
                weight += 1
            }
        }
        let inv = 1 / max(weight, 1)
        height *= inv
        grass *= inv
        dirt *= inv
        rock *= inv
        snow *= inv
        sand *= inv
        let depth = max(0, waterLevel - height)
        return Sample(
            height: height,
            grass: grass,
            dirt: dirt,
            rock: rock,
            snow: snow,
            sand: sand,
            waterDepth: depth
        )
    }

    public static func tileSample(map: GameMap, point: GridPoint) -> Sample {
        let terrain = clampedTerrain(map: map, point: point)
        let n = noise(point.x, point.y, salt: Int(map.seed % 10_007))
        let shore = shorelineFactor(map: map, point: point)
        var height: Double
        var grass = 0.0
        var dirt = 0.0
        var rock = 0.0
        var snow = 0.0
        var sand = 0.0

        switch terrain {
        case .water:
            height = -1.55 - 1.35 * shore - 0.25 * n
            sand = 0.35
            grass = 0.05
        case .mountains:
            let peak = 11.5 + 9.5 * ridge(point.x, point.y, salt: Int(map.seed % 997))
            height = peak + 1.4 * n
            rock = 0.62
            snow = min(1, max(0, (height - 16) / 8))
            grass = max(0, 0.28 - snow)
            dirt = 0.12
        case .mountainTrail:
            let pass = 4.4 + 1.6 * n
            height = pass
            dirt = 0.72
            rock = 0.22
            grass = 0.06
        case .stone:
            height = 1.35 + 0.45 * n
            rock = 0.7
            dirt = 0.2
            grass = 0.1
        case .coal, .iron, .gold:
            height = 1.15 + 0.35 * n
            rock = 0.55
            dirt = 0.3
            grass = 0.15
        case .forest:
            height = 0.72 + 0.55 * n + 0.18 * ridge(point.x, point.y, salt: 17)
            grass = 0.86
            dirt = 0.14
        case .plains:
            height = 0.48 + 0.42 * n + 0.16 * ridge(point.x, point.y, salt: 9)
            grass = 0.9
            dirt = 0.1
        }

        if terrain != .water, shore > 0.02 {
            let beach = min(1, shore * 1.15)
            height = height * (1 - beach) + (0.08 + 0.12 * n) * beach
            sand = max(sand, beach)
            grass *= (1 - beach * 0.85)
            dirt = max(dirt, beach * 0.35)
        }

        if terrain == .mountainTrail {
            height = min(height, 6.4)
        }

        let depth = max(0, waterLevel - height)
        return Sample(
            height: height,
            grass: grass,
            dirt: dirt,
            rock: rock,
            snow: snow,
            sand: sand,
            waterDepth: depth
        )
    }

    public static func isBeach(map: GameMap, point: GridPoint) -> Bool {
        guard map.inBounds(point), map.terrain(at: point) != .water else { return false }
        return shorelineFactor(map: map, point: point) > 0.2
    }

    private static func shorelineFactor(map: GameMap, point: GridPoint) -> Double {
        guard map.inBounds(point) else { return 0 }
        if map.terrain(at: point) == .water {
            var land = 0
            for neighbor in point.neighbors8 where map.inBounds(neighbor) && map.terrain(at: neighbor) != .water {
                land += 1
            }
            return Double(land) / 8
        }
        var water = 0
        var nearest = 4
        for radius in 1...3 {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    let other = GridPoint(point.x + dx, point.y + dy)
                    guard map.inBounds(other), map.terrain(at: other) == .water else { continue }
                    water += 1
                    nearest = min(nearest, max(abs(dx), abs(dy)))
                }
            }
        }
        if water == 0 { return 0 }
        return max(0, 1 - Double(nearest - 1) / 3)
    }

    private static func clampedTerrain(map: GameMap, point: GridPoint) -> Terrain {
        let x = min(max(point.x, 0), max(map.size - 1, 0))
        let y = min(max(point.y, 0), max(map.size - 1, 0))
        guard map.size > 0 else { return .plains }
        return map.terrain(at: GridPoint(x, y))
    }

    private static func mix(_ a: Sample, _ b: Sample, _ t: Double) -> Sample {
        let u = min(1, max(0, finite(t)))
        return Sample(
            height: a.height + (b.height - a.height) * u,
            grass: a.grass + (b.grass - a.grass) * u,
            dirt: a.dirt + (b.dirt - a.dirt) * u,
            rock: a.rock + (b.rock - a.rock) * u,
            snow: a.snow + (b.snow - a.snow) * u,
            sand: a.sand + (b.sand - a.sand) * u,
            waterDepth: a.waterDepth + (b.waterDepth - a.waterDepth) * u
        )
    }

    private static func noise(_ x: Int, _ y: Int, salt: Int) -> Double {
        let n = abs(x &* 374761393 &+ y &* 668265263 &+ salt &* 1274126177)
        return Double(n % 1000) / 1000
    }

    private static func ridge(_ x: Int, _ y: Int, salt: Int) -> Double {
        let a = noise(x, y, salt: salt)
        let b = noise(x / 2, y / 2, salt: salt &+ 31)
        return min(1, a * 0.45 + b * 0.55)
    }

    private static func finite(_ value: Double, fallback: Double = 0) -> Double {
        value.isFinite ? value : fallback
    }
}
