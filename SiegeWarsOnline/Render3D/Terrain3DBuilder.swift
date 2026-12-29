import SceneKit
import SiegeWarsCore
import UIKit

enum Terrain3DBuilder {
    static let fullMapTextureSize = Camera3DMath.terrainTextureSize
    private static let bakeQueue = DispatchQueue(label: "siegewars.terrain.bake", qos: .userInitiated)
    private static var bakeGeneration = 0

    static func build(map: GameMap, buildings: [Building]) -> SCNNode {
        let root = SCNNode()
        root.name = "terrain3D"
        let dirtTiles = pathTiles(map: map, buildings: buildings)
        let field = Heightfield3D.Field(map: map)
        let chunks = Heightfield3D.chunkCount(mapSize: map.size)
        for cy in 0..<chunks {
            for cx in 0..<chunks {
                if let node = chunkNode(map: map, field: field, chunkX: cx, chunkY: cy, dirtTiles: dirtTiles) {
                    root.addChildNode(node)
                }
            }
        }
        scheduleBake(on: root, map: map, field: field, dirtTiles: dirtTiles)
        return root
    }

    static func refreshPaths(on root: SCNNode, map: GameMap, buildings: [Building]) {
        let dirtTiles = pathTiles(map: map, buildings: buildings)
        let field = Heightfield3D.Field(map: map)
        let chunks = Heightfield3D.chunkCount(mapSize: map.size)
        root.childNodes.forEach { $0.removeFromParentNode() }
        for cy in 0..<chunks {
            for cx in 0..<chunks {
                if let node = chunkNode(map: map, field: field, chunkX: cx, chunkY: cy, dirtTiles: dirtTiles) {
                    root.addChildNode(node)
                }
            }
        }
        scheduleBake(on: root, map: map, field: field, dirtTiles: dirtTiles)
    }

    private static func chunkNode(
        map: GameMap,
        field: Heightfield3D.Field,
        chunkX: Int,
        chunkY: Int,
        dirtTiles: Set<GridPoint>
    ) -> SCNNode? {
        let startX = chunkX * Heightfield3D.chunkTiles
        let startY = chunkY * Heightfield3D.chunkTiles
        let endX = min(map.size, startX + Heightfield3D.chunkTiles)
        let endY = min(map.size, startY + Heightfield3D.chunkTiles)
        guard startX < map.size, startY < map.size else { return nil }

        let vertsX = endX - startX + 1
        let vertsY = endY - startY + 1
        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        positions.reserveCapacity(vertsX * vertsY)
        normals.reserveCapacity(vertsX * vertsY)
        uvs.reserveCapacity(vertsX * vertsY)

        let mapSize = CGFloat(max(map.size, 1))

        for iy in 0..<vertsY {
            for ix in 0..<vertsX {
                let gx = startX + ix
                let gy = startY + iy
                var sample = field.cornerSample(x: gx, y: gy)
                if dirtTiles.contains(GridPoint(min(gx, map.size - 1), min(gy, map.size - 1)))
                    || dirtTiles.contains(GridPoint(max(gx - 1, 0), max(gy - 1, 0))) {
                    sample.dirt = max(sample.dirt, 0.78)
                    sample.grass *= 0.25
                    sample.sand *= 0.4
                }
                let wx = Float(gx) * Float(Heightfield3D.metersPerTile)
                let wz = Float(gy) * Float(Heightfield3D.metersPerTile)
                positions.append(SCNVector3(wx, Float(sample.height), wz))
                uvs.append(
                    CGPoint(
                        x: CGFloat(gx) / mapSize,
                        y: CGFloat(gy) / mapSize
                    )
                )
                normals.append(SCNVector3(0, 1, 0))
            }
        }

        for iy in 0..<vertsY {
            for ix in 0..<vertsX {
                let i = iy * vertsX + ix
                let l = positions[iy * vertsX + max(ix - 1, 0)]
                let r = positions[iy * vertsX + min(ix + 1, vertsX - 1)]
                let d = positions[max(iy - 1, 0) * vertsX + ix]
                let u = positions[min(iy + 1, vertsY - 1) * vertsX + ix]
                let dx = SCNVector3(r.x - l.x, r.y - l.y, r.z - l.z)
                let dz = SCNVector3(u.x - d.x, u.y - d.y, u.z - d.z)
                var nx = dy_cross(dz, dx)
                let len = max(Float(0.0001), sqrt(nx.x * nx.x + nx.y * nx.y + nx.z * nx.z))
                nx = SCNVector3(nx.x / len, nx.y / len, nx.z / len)
                normals[i] = nx
            }
        }

        var indices: [UInt32] = []
        for iy in 0..<(vertsY - 1) {
            for ix in 0..<(vertsX - 1) {
                let i0 = UInt32(iy * vertsX + ix)
                let i1 = i0 + 1
                let i2 = i0 + UInt32(vertsX)
                let i3 = i2 + 1
                indices.append(contentsOf: [i0, i2, i1, i1, i2, i3])
            }
        }

        appendSkirt(
            positions: &positions,
            normals: &normals,
            uvs: &uvs,
            indices: &indices,
            vertsX: vertsX,
            vertsY: vertsY
        )

        let geometry = SCNGeometry(
            sources: [
                SCNGeometrySource(vertices: positions),
                SCNGeometrySource(normals: normals),
                SCNGeometrySource(textureCoordinates: uvs)
            ],
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
        )
        geometry.materials = [terrainMaterial(diffuse: fallbackColor)]

        let node = SCNNode(geometry: geometry)
        node.name = "terrainChunk-\(chunkX)-\(chunkY)"
        node.castsShadow = false
        return node
    }

    private static func appendSkirt(
        positions: inout [SCNVector3],
        normals: inout [SCNVector3],
        uvs: inout [CGPoint],
        indices: inout [UInt32],
        vertsX: Int,
        vertsY: Int
    ) {
        let drop = Float(Heightfield3D.skirtDrop)
        func addEdge(_ a: Int, _ b: Int) {
            let ia = UInt32(positions.count)
            var pa = positions[a]
            var pb = positions[b]
            positions.append(pa)
            positions.append(pb)
            pa.y -= drop
            pb.y -= drop
            positions.append(pa)
            positions.append(pb)
            normals.append(contentsOf: [SCNVector3(0, 0, 1), SCNVector3(0, 0, 1), SCNVector3(0, 0, 1), SCNVector3(0, 0, 1)])
            uvs.append(contentsOf: [uvs[a], uvs[b], uvs[a], uvs[b]])
            indices.append(contentsOf: [ia, ia + 2, ia + 1, ia + 1, ia + 2, ia + 3])
        }
        for ix in 0..<(vertsX - 1) {
            addEdge(ix, ix + 1)
            addEdge((vertsY - 1) * vertsX + ix, (vertsY - 1) * vertsX + ix + 1)
        }
        for iy in 0..<(vertsY - 1) {
            addEdge(iy * vertsX, (iy + 1) * vertsX)
            addEdge(iy * vertsX + (vertsX - 1), (iy + 1) * vertsX + (vertsX - 1))
        }
    }

    private static let fallbackColor = UIColor(red: 0.38, green: 0.58, blue: 0.24, alpha: 1)

    private static func terrainMaterial(diffuse: Any) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = diffuse
        material.diffuse.wrapS = .clamp
        material.diffuse.wrapT = .clamp
        material.diffuse.magnificationFilter = .linear
        material.diffuse.minificationFilter = .linear
        material.roughness.contents = 0.86
        material.metalness.contents = 0.02
        material.locksAmbientWithDiffuse = true
        material.isDoubleSided = true
        return material
    }

    private static func scheduleBake(
        on root: SCNNode,
        map: GameMap,
        field: Heightfield3D.Field,
        dirtTiles: Set<GridPoint>
    ) {
        bakeGeneration += 1
        let generation = bakeGeneration
        bakeQueue.async {
            let image: UIImage = autoreleasepool {
                bakeFullMapTexture(map: map, field: field, dirtTiles: dirtTiles)
            }
            DispatchQueue.main.async {
                guard generation == bakeGeneration else { return }
                apply(texture: image, to: root)
            }
        }
    }

    private static func apply(texture: UIImage, to root: SCNNode) {
        root.enumerateChildNodes { node, _ in
            guard node.name?.hasPrefix("terrainChunk-") == true else { return }
            node.geometry?.firstMaterial?.diffuse.contents = texture
        }
    }

    private static func bakeFullMapTexture(
        map: GameMap,
        field: Heightfield3D.Field,
        dirtTiles: Set<GridPoint>
    ) -> UIImage {
        let size = fullMapTextureSize
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        let meadow = TextureRaster.cached("terrain_meadow")
        let dirt = TextureRaster.cached("terrain_dirt_sand")
        let mapSize = Double(max(map.size, 1))

        for py in 0..<size {
            let v = (Double(py) + 0.5) / Double(size)
            let gy = v * mapSize
            for px in 0..<size {
                let u = (Double(px) + 0.5) / Double(size)
                let gx = u * mapSize
                var sample = field.sample(gridX: gx, gridY: gy)
                let tile = GridPoint(
                    min(max(Int(floor(gx)), 0), max(map.size - 1, 0)),
                    min(max(Int(floor(gy)), 0), max(map.size - 1, 0))
                )
                if dirtTiles.contains(tile) {
                    sample.dirt = max(sample.dirt, 0.82)
                    sample.grass *= 0.18
                    sample.sand *= 0.35
                }

                let meadowRGB = meadow?.sample(u: gx * 0.22, v: gy * 0.22) ?? SIMD3(0.38, 0.58, 0.24)
                let dirtRGB = dirt?.sample(u: gx * 0.28, v: gy * 0.28) ?? SIMD3(0.62, 0.48, 0.28)
                let sandRGB = dirtRGB * SIMD3(1.08, 1.02, 0.82) + SIMD3(0.08, 0.06, 0.02)
                let rockNoise = Float(field.sample(gridX: gx * 1.7, gridY: gy * 1.7).rock)
                let granite = SIMD3<Float>(0.40, 0.41, 0.38) + SIMD3(repeating: rockNoise * 0.08)
                let moss = meadowRGB * SIMD3(0.55, 0.62, 0.42)
                let rockRGB = mix(granite, moss, 0.28)
                let snowRGB = SIMD3<Float>(0.90, 0.93, 0.96)

                var grassW = Float(sample.grass)
                var dirtW = Float(sample.dirt)
                var sandW = Float(sample.sand)
                var rockW = Float(sample.rock)
                var snowW = Float(sample.snow)
                let sum = max(0.0001, grassW + dirtW + sandW + rockW + snowW)
                grassW /= sum
                dirtW /= sum
                sandW /= sum
                rockW /= sum
                snowW /= sum

                var color = meadowRGB * grassW
                color += dirtRGB * dirtW
                color += sandRGB * sandW
                color += rockRGB * rockW
                color += snowRGB * snowW

                let i = (py * size + px) * 4
                pixels[i] = byte(color.x)
                pixels[i + 1] = byte(color.y)
                pixels[i + 2] = byte(color.z)
                pixels[i + 3] = 255
            }
        }
        return TextureRaster.image(pixels: pixels, size: size)
            ?? UIImage.solid(fallbackColor, size: size)
    }

    private static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        a + (b - a) * t
    }

    private static func byte(_ value: Float) -> UInt8 {
        UInt8(max(0, min(255, Int((value * 255).rounded()))))
    }

    static func pathTiles(map: GameMap, buildings: [Building]) -> Set<GridPoint> {
        var tiles = Set<GridPoint>()
        for building in buildings {
            for tile in building.tiles {
                tiles.insert(tile)
                for neighbor in tile.neighbors8 where map.inBounds(neighbor) {
                    tiles.insert(neighbor)
                }
            }
        }
        if let castle = buildings.first(where: { $0.kind == .castle }) {
            for building in buildings {
                var x = castle.center.x
                var y = castle.center.y
                let tx = building.center.x
                let ty = building.center.y
                while x != tx || y != ty {
                    tiles.insert(GridPoint(x, y))
                    if x < tx { x += 1 } else if x > tx { x -= 1 }
                    if y < ty { y += 1 } else if y > ty { y -= 1 }
                }
            }
        }
        return tiles
    }

    private static func dy_cross(_ a: SCNVector3, _ b: SCNVector3) -> SCNVector3 {
        SCNVector3(
            a.y * b.z - a.z * b.y,
            a.z * b.x - a.x * b.z,
            a.x * b.y - a.y * b.x
        )
    }
}

struct TextureRaster {
    var width: Int
    var height: Int
    var pixels: [UInt8]

    private static var cache: [String: TextureRaster] = [:]
    private static let cacheLock = NSLock()

    static func cached(_ name: String) -> TextureRaster? {
        cacheLock.lock()
        if let hit = cache[name] {
            cacheLock.unlock()
            return hit
        }
        cacheLock.unlock()
        guard let image = World3D.loadMedievalTexture(name), let raster = TextureRaster(image: image) else {
            return nil
        }
        cacheLock.lock()
        cache[name] = raster
        cacheLock.unlock()
        return raster
    }

    init?(image: UIImage) {
        guard let cg = image.cgImage else { return nil }
        width = cg.width
        height = cg.height
        pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        if !drawn { return nil }
    }

    func sample(u: Double, v: Double) -> SIMD3<Float> {
        let fu = u - floor(u)
        let fv = v - floor(v)
        let x = fu * Double(max(width - 1, 1))
        let y = fv * Double(max(height - 1, 1))
        let x0 = Int(floor(x))
        let y0 = Int(floor(y))
        let x1 = min(x0 + 1, width - 1)
        let y1 = min(y0 + 1, height - 1)
        let tx = Float(x - Double(x0))
        let ty = Float(y - Double(y0))
        let c00 = texel(x0, y0)
        let c10 = texel(x1, y0)
        let c01 = texel(x0, y1)
        let c11 = texel(x1, y1)
        let a = c00 + (c10 - c00) * tx
        let b = c01 + (c11 - c01) * tx
        return a + (b - a) * ty
    }

    private func texel(_ x: Int, _ y: Int) -> SIMD3<Float> {
        let i = (y * width + x) * 4
        return SIMD3(
            Float(pixels[i]) / 255,
            Float(pixels[i + 1]) / 255,
            Float(pixels[i + 2]) / 255
        )
    }

    static func image(pixels: [UInt8], size: Int) -> UIImage? {
        image(pixels: pixels, width: size, height: size)
    }

    static func image(pixels: [UInt8], width: Int, height: Int) -> UIImage? {
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        guard let cg = CGImage(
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
        ) else { return nil }
        return UIImage(cgImage: cg)
    }
}

private extension UIImage {
    static func solid(_ color: UIColor, size: Int) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { ctx in
            color.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        }
    }
}
