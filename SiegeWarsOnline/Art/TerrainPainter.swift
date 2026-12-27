import CoreGraphics
import SiegeWarsCore
import SpriteKit
import UIKit

/// Continuous meadow, curved shores, living water, and dirt passes baked as
/// high-density Retina chunks. No SKShader and no oversized GPU textures.
struct TerrainPad {
    var id: Int
    var origin: GridPoint
    var rotation: Int
    var tiles: [GridPoint]

    init(id: Int, origin: GridPoint, rotation: Int, tiles: [GridPoint]) {
        self.id = id
        self.origin = origin
        self.rotation = rotation
        self.tiles = tiles
    }

    init(_ building: Building) {
        self.init(id: building.id, origin: building.origin, rotation: building.rotation, tiles: building.tiles)
    }

    init(_ building: BattleBuilding) {
        self.init(id: building.id, origin: building.origin, rotation: building.rotation, tiles: building.tiles)
    }
}

final class TerrainPainter {
    private struct ChunkKey: Hashable {
        var x: Int
        var y: Int
    }

    private struct BakedChunk {
        var terrain: SKTexture
        var water: SKTexture?
        var node: SKSpriteNode
        var waterNode: SKSpriteNode?
    }

    private let root = SKNode()
    private var chunks: [ChunkKey: BakedChunk] = [:]
    private var map: GameMap?
    private var pads: [TerrainPad] = []
    private var tileWidth: CGFloat = 80
    private var tileHeight: CGFloat = 40
    private var pathSignature = ""
    private var meadow = RasterImage.empty
    private var water = RasterImage.empty
    private var dirt = RasterImage.empty
    private var biome: BiomeField?

    var node: SKNode { root }

    init() {
        root.name = "terrainCanvas"
        root.zPosition = -20
    }

    func rebuild(map: GameMap, buildings: [Building], tileWidth: CGFloat, tileHeight: CGFloat) {
        rebuild(map: map, pads: buildings.map(TerrainPad.init), tileWidth: tileWidth, tileHeight: tileHeight)
    }

    func rebuild(map: GameMap, buildings: [BattleBuilding], tileWidth: CGFloat, tileHeight: CGFloat) {
        rebuild(map: map, pads: buildings.map(TerrainPad.init), tileWidth: tileWidth, tileHeight: tileHeight)
    }

    func rebuild(map: GameMap, pads: [TerrainPad], tileWidth: CGFloat, tileHeight: CGFloat) {
        self.map = map
        self.pads = pads
        self.tileWidth = tileWidth
        self.tileHeight = tileHeight
        pathSignature = Self.signature(pads)
        loadSourcesIfNeeded()
        biome = BiomeField(map: map, pads: pads)
        clearChunks()
    }

    func refreshPaths(map: GameMap, buildings: [Building]) {
        refreshPaths(map: map, pads: buildings.map(TerrainPad.init))
    }

    func refreshPaths(map: GameMap, buildings: [BattleBuilding]) {
        refreshPaths(map: map, pads: buildings.map(TerrainPad.init))
    }

    func refreshPaths(map: GameMap, pads: [TerrainPad]) {
        let signature = Self.signature(pads)
        guard signature != pathSignature else { return }
        pathSignature = signature
        self.map = map
        self.pads = pads
        biome = BiomeField(map: map, pads: pads)
        let keys = Array(chunks.keys)
        for key in keys {
            bake(key, force: true)
        }
    }

    func updateVisible(camera: CGPoint, viewSize: CGSize, cameraScale: CGFloat) {
        guard let map else { return }
        let pad = max(viewSize.width, viewSize.height) * cameraScale * 0.85
        let minIso = CGPoint(x: camera.x - pad, y: camera.y - pad)
        let maxIso = CGPoint(x: camera.x + pad, y: camera.y + pad)
        let a = IsoLayout.isoToGrid(minIso, tileWidth: tileWidth, tileHeight: tileHeight)
        let b = IsoLayout.isoToGrid(CGPoint(x: maxIso.x, y: minIso.y), tileWidth: tileWidth, tileHeight: tileHeight)
        let c = IsoLayout.isoToGrid(CGPoint(x: minIso.x, y: maxIso.y), tileWidth: tileWidth, tileHeight: tileHeight)
        let d = IsoLayout.isoToGrid(maxIso, tileWidth: tileWidth, tileHeight: tileHeight)
        let minGX = min(a.x, b.x, c.x, d.x) - 2
        let maxGX = max(a.x, b.x, c.x, d.x) + 2
        let minGY = min(a.y, b.y, c.y, d.y) - 2
        let maxGY = max(a.y, b.y, c.y, d.y) + 2
        let tiles = TerrainChunks.tilesPerChunk
        let count = TerrainChunks.chunkCount(mapSize: map.size)
        var needed = Set<ChunkKey>()
        let minCX = max(0, Int(floor(minGX / CGFloat(tiles))))
        let maxCX = min(count - 1, Int(floor(maxGX / CGFloat(tiles))))
        let minCY = max(0, Int(floor(minGY / CGFloat(tiles))))
        let maxCY = min(count - 1, Int(floor(maxGY / CGFloat(tiles))))
        if minCX <= maxCX && minCY <= maxCY {
            for cy in minCY...maxCY {
                for cx in minCX...maxCX {
                    needed.insert(ChunkKey(x: cx, y: cy))
                }
            }
        }
        if needed.isEmpty {
            needed.insert(ChunkKey(x: count / 2, y: count / 2))
        }
        for key in needed {
            bake(key, force: false)
        }
        for key in chunks.keys where !needed.contains(key) {
            chunks[key]?.node.removeFromParent()
            chunks.removeValue(forKey: key)
        }
    }

    func tick(time: TimeInterval) {
        let pulse = 0.18 + 0.10 * CGFloat((sin(time * 1.7) + 1) * 0.5)
        let drift = CGFloat(sin(time * 0.85)) * 1.6
        for chunk in chunks.values {
            chunk.waterNode?.alpha = pulse
            chunk.waterNode?.position = CGPoint(x: drift, y: CGFloat(cos(time * 0.7)) * 0.8)
        }
    }

    private func bake(_ key: ChunkKey, force: Bool) {
        guard let map, let biome else { return }
        if !force, chunks[key] != nil { return }
        chunks[key]?.node.removeFromParent()

        let tiles = TerrainChunks.tilesPerChunk
        let x0 = key.x * tiles
        let y0 = key.y * tiles
        let x1 = min(map.size, x0 + tiles)
        let y1 = min(map.size, y0 + tiles)
        let bounds = chunkBounds(x0: x0, y0: y0, x1: x1, y1: y1)
        let width = TerrainChunks.chunkPixelWidth
        let height = TerrainChunks.chunkPixelHeight
        precondition(width <= TerrainChunks.maxTextureDimension && height <= TerrainChunks.maxTextureDimension)

        var terrainPixels = [UInt8](repeating: 0, count: width * height * 4)
        var waterPixels = [UInt8](repeating: 0, count: width * height * 4)
        var hasWater = false

        for py in 0..<height {
            for px in 0..<width {
                let isoX = bounds.minX + (CGFloat(px) + 0.5) / CGFloat(width) * bounds.width
                let isoY = bounds.maxY - (CGFloat(py) + 0.5) / CGFloat(height) * bounds.height
                let grid = IsoLayout.isoToGrid(CGPoint(x: isoX, y: isoY), tileWidth: tileWidth, tileHeight: tileHeight)
                let sample = biome.sample(gx: grid.x, gy: grid.y)
                let meadowSample = meadow.sample(u: Float(grid.x) * 0.28, v: Float(grid.y) * 0.28)
                let dirtSample = dirt.sample(u: Float(grid.x) * 0.34, v: Float(grid.y) * 0.34)
                let waterSample = water.sample(
                    u: Float(grid.x) * 0.31 + 0.04,
                    v: Float(grid.y) * 0.31
                )

                var r = meadowSample.0
                var g = meadowSample.1
                var b = meadowSample.2
                if sample.forest > 0.08 {
                    r *= 1 - 0.10 * sample.forest
                    g *= 1 - 0.04 * sample.forest
                    b *= 1 - 0.12 * sample.forest
                }
                let dirtMix = min(1, sample.shore * 0.95 + sample.rock * 0.48 + sample.trail * 0.92 + sample.path * 0.70)
                r = r + (dirtSample.0 - r) * dirtMix
                g = g + (dirtSample.1 - g) * dirtMix
                b = b + (dirtSample.2 - b) * dirtMix
                let waterMask = smoothstep(0.38, 0.64, sample.water)
                r = r + (waterSample.0 - r) * waterMask
                g = g + (waterSample.1 - g) * waterMask
                b = b + (waterSample.2 - b) * waterMask

                let inside = grid.x >= -0.02 && grid.y >= -0.02 && grid.x <= CGFloat(map.size) + 0.02 && grid.y <= CGFloat(map.size) + 0.02
                let alpha: Float = inside ? 1 : 0
                let index = (py * width + px) * 4
                terrainPixels[index] = u8(r * alpha)
                terrainPixels[index + 1] = u8(g * alpha)
                terrainPixels[index + 2] = u8(b * alpha)
                terrainPixels[index + 3] = u8(alpha)

                if waterMask > 0.04 && inside {
                    hasWater = true
                    waterPixels[index] = u8(min(1, waterSample.0 + 0.18))
                    waterPixels[index + 1] = u8(min(1, waterSample.1 + 0.22))
                    waterPixels[index + 2] = u8(min(1, waterSample.2 + 0.16))
                    waterPixels[index + 3] = u8(waterMask * 0.85)
                }
            }
        }

        let terrainTexture = texture(pixels: terrainPixels, width: width, height: height)
        let node = SKSpriteNode(texture: terrainTexture, size: CGSize(width: bounds.width, height: bounds.height))
        node.position = CGPoint(x: bounds.midX, y: bounds.midY)
        node.zPosition = 0
        node.name = "terrainChunk"
        root.addChild(node)

        var waterNode: SKSpriteNode?
        var waterTexture: SKTexture?
        if hasWater {
            let texture = texture(pixels: waterPixels, width: width, height: height)
            let overlay = SKSpriteNode(texture: texture, size: node.size)
            overlay.zPosition = 0.2
            overlay.blendMode = .add
            overlay.alpha = 0.24
            overlay.name = "waterShimmer"
            node.addChild(overlay)
            waterNode = overlay
            waterTexture = texture
        }
        chunks[key] = BakedChunk(terrain: terrainTexture, water: waterTexture, node: node, waterNode: waterNode)
    }

    private func loadSourcesIfNeeded() {
        if meadow.width > 0 { return }
        meadow = RasterImage.load("terrain_meadow")
        water = RasterImage.load("terrain_water")
        dirt = RasterImage.load("terrain_dirt_sand")
    }

    private func clearChunks() {
        root.removeAllChildren()
        chunks.removeAll()
    }

    private struct Bounds {
        var minX: CGFloat
        var maxX: CGFloat
        var minY: CGFloat
        var maxY: CGFloat
        var width: CGFloat { max(1, maxX - minX) }
        var height: CGFloat { max(1, maxY - minY) }
        var midX: CGFloat { (minX + maxX) * 0.5 }
        var midY: CGFloat { (minY + maxY) * 0.5 }
    }

    private func chunkBounds(x0: Int, y0: Int, x1: Int, y1: Int) -> Bounds {
        let corners = [
            IsoLayout.gridToIso(x: CGFloat(x0), y: CGFloat(y0), tileWidth: tileWidth, tileHeight: tileHeight),
            IsoLayout.gridToIso(x: CGFloat(x1), y: CGFloat(y0), tileWidth: tileWidth, tileHeight: tileHeight),
            IsoLayout.gridToIso(x: CGFloat(x0), y: CGFloat(y1), tileWidth: tileWidth, tileHeight: tileHeight),
            IsoLayout.gridToIso(x: CGFloat(x1), y: CGFloat(y1), tileWidth: tileWidth, tileHeight: tileHeight)
        ]
        return Bounds(
            minX: corners.map(\.x).min() ?? 0,
            maxX: corners.map(\.x).max() ?? 0,
            minY: corners.map(\.y).min() ?? 0,
            maxY: corners.map(\.y).max() ?? 0
        )
    }

    private static func signature(_ pads: [TerrainPad]) -> String {
        pads.map { "\($0.id):\($0.origin.x),\($0.origin.y),\($0.rotation)" }.joined(separator: "|")
    }
}

private struct BiomeField {
    var size: Int
    var dim: Int
    var water: [Float]
    var trail: [Float]
    var rock: [Float]
    var forest: [Float]
    var path: [Float]

    init(map: GameMap, pads: [TerrainPad]) {
        size = map.size
        let samples = 4
        dim = map.size * samples
        var water = [Float](repeating: 0, count: dim * dim)
        var trail = [Float](repeating: 0, count: dim * dim)
        var rock = [Float](repeating: 0, count: dim * dim)
        var forest = [Float](repeating: 0, count: dim * dim)
        var path = [Float](repeating: 0, count: dim * dim)
        for y in 0..<map.size {
            for x in 0..<map.size {
                let terrain = map.terrain(at: GridPoint(x, y))
                let waterValue: Float = terrain == .water ? 1 : 0
                let trailValue: Float = terrain == .mountainTrail ? 1 : 0
                let rockValue: Float = (terrain == .mountains || terrain == .stone || terrain == .coal || terrain == .iron || terrain == .gold) ? 1 : 0
                let forestValue: Float = terrain == .forest ? 1 : 0
                for oy in 0..<samples {
                    for ox in 0..<samples {
                        let index = (y * samples + oy) * dim + (x * samples + ox)
                        water[index] = waterValue
                        trail[index] = trailValue
                        rock[index] = rockValue
                        forest[index] = forestValue
                    }
                }
            }
        }
        for pad in pads {
            for tile in pad.tiles {
                for neighbor in tile.neighbors8 + [tile] where map.inBounds(neighbor) {
                    let terrain = map.terrain(at: neighbor)
                    guard terrain == .plains || terrain == .forest else { continue }
                    for oy in 0..<samples {
                        for ox in 0..<samples {
                            path[(neighbor.y * samples + oy) * dim + neighbor.x * samples + ox] = 1
                        }
                    }
                }
            }
        }
        self.water = blur(water, size: dim, radius: 5)
        self.trail = blur(trail, size: dim, radius: 4)
        self.rock = blur(rock, size: dim, radius: 3)
        self.forest = blur(forest, size: dim, radius: 2)
        self.path = blur(path, size: dim, radius: 3)
    }

    struct Sample {
        var water: Float
        var trail: Float
        var rock: Float
        var forest: Float
        var path: Float
        var shore: Float
    }

    func sample(gx: CGFloat, gy: CGFloat) -> Sample {
        let u = Float(gx / CGFloat(size))
        let v = Float(gy / CGFloat(size))
        let water = bilinear(self.water, u: u, v: v)
        let trail = bilinear(self.trail, u: u, v: v)
        let rock = bilinear(self.rock, u: u, v: v)
        let forest = bilinear(self.forest, u: u, v: v)
        let path = bilinear(self.path, u: u, v: v)
        let shore = smoothstep(0.10, 0.40, water) * (1 - smoothstep(0.52, 0.80, water))
        return Sample(water: water, trail: trail, rock: rock, forest: forest, path: path, shore: shore)
    }

    private func bilinear(_ field: [Float], u: Float, v: Float) -> Float {
        let x = min(Float(dim - 1), max(0, u * Float(dim - 1)))
        let y = min(Float(dim - 1), max(0, v * Float(dim - 1)))
        let x0 = Int(x)
        let y0 = Int(y)
        let x1 = min(dim - 1, x0 + 1)
        let y1 = min(dim - 1, y0 + 1)
        let tx = x - Float(x0)
        let ty = y - Float(y0)
        let a = field[y0 * dim + x0]
        let b = field[y0 * dim + x1]
        let c = field[y1 * dim + x0]
        let d = field[y1 * dim + x1]
        return (a + (b - a) * tx) + ((c + (d - c) * tx) - (a + (b - a) * tx)) * ty
    }
}

private struct RasterImage {
    var width: Int
    var height: Int
    var pixels: [UInt8]

    static let empty = RasterImage(width: 0, height: 0, pixels: [])

    static func load(_ name: String) -> RasterImage {
        guard let image = MedievalArtCache.shared.cgImage(name) else {
            return RasterImage(width: 1, height: 1, pixels: [80, 160, 70, 255])
        }
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        pixels.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return RasterImage(width: width, height: height, pixels: pixels)
    }

    func sample(u: Float, v: Float) -> (Float, Float, Float) {
        guard width > 0, height > 0 else { return (0.34, 0.62, 0.28) }
        let uu = u - floor(u)
        let vv = v - floor(v)
        let x = uu * Float(width)
        let y = vv * Float(height)
        let x0 = Int(x) % width
        let y0 = Int(y) % height
        let x1 = (x0 + 1) % width
        let y1 = (y0 + 1) % height
        let tx = x - floor(x)
        let ty = y - floor(y)
        let c00 = pixel(x0, y0)
        let c10 = pixel(x1, y0)
        let c01 = pixel(x0, y1)
        let c11 = pixel(x1, y1)
        let r = lerp(lerp(c00.0, c10.0, tx), lerp(c01.0, c11.0, tx), ty)
        let g = lerp(lerp(c00.1, c10.1, tx), lerp(c01.1, c11.1, tx), ty)
        let b = lerp(lerp(c00.2, c10.2, tx), lerp(c01.2, c11.2, tx), ty)
        return (r, g, b)
    }

    private func pixel(_ x: Int, _ y: Int) -> (Float, Float, Float) {
        let index = (y * width + x) * 4
        return (Float(pixels[index]) / 255, Float(pixels[index + 1]) / 255, Float(pixels[index + 2]) / 255)
    }
}

private func blur(_ field: [Float], size: Int, radius: Int) -> [Float] {
    var current = field
    for _ in 0..<3 {
        var next = current
        for y in 0..<size {
            for x in 0..<size {
                var sum: Float = 0
                var weightSum: Float = 0
                for oy in -radius...radius {
                    for ox in -radius...radius {
                        let nx = x + ox
                        let ny = y + oy
                        guard nx >= 0, ny >= 0, nx < size, ny < size else { continue }
                        let weight = 1 / (1 + Float(ox * ox + oy * oy))
                        sum += current[ny * size + nx] * weight
                        weightSum += weight
                    }
                }
                next[y * size + x] = weightSum > 0 ? sum / weightSum : 0
            }
        }
        current = next
    }
    return current
}

private func texture(pixels: [UInt8], width: Int, height: Int) -> SKTexture {
    let data = Data(pixels)
    guard let provider = CGDataProvider(data: data as CFData),
          let image = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
          ) else {
        return SKTexture()
    }
    let texture = SKTexture(cgImage: image)
    texture.filteringMode = .linear
    return texture
}

private func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
    let t = min(1, max(0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3 - 2 * t)
}

private func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float {
    a + (b - a) * t
}

private func u8(_ value: Float) -> UInt8 {
    UInt8(max(0, min(255, Int(value * 255))))
}
