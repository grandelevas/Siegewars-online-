import SceneKit
import SiegeWarsCore
import UIKit

enum Terrain3DBuilder {
    static func build(map: GameMap, buildings: [Building]) -> SCNNode {
        let root = SCNNode()
        root.name = "terrain3D"
        let dirtTiles = pathTiles(map: map, buildings: buildings)
        let chunks = Heightfield3D.chunkCount(mapSize: map.size)
        for cy in 0..<chunks {
            for cx in 0..<chunks {
                if let node = chunkNode(map: map, chunkX: cx, chunkY: cy, dirtTiles: dirtTiles) {
                    root.addChildNode(node)
                }
            }
        }
        return root
    }

    static func refreshPaths(on root: SCNNode, map: GameMap, buildings: [Building]) {
        let dirtTiles = pathTiles(map: map, buildings: buildings)
        let chunks = Heightfield3D.chunkCount(mapSize: map.size)
        root.childNodes.forEach { $0.removeFromParentNode() }
        for cy in 0..<chunks {
            for cx in 0..<chunks {
                if let node = chunkNode(map: map, chunkX: cx, chunkY: cy, dirtTiles: dirtTiles) {
                    root.addChildNode(node)
                }
            }
        }
    }

    private static func chunkNode(
        map: GameMap,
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
        var colors: [SIMD4<Float>] = []
        positions.reserveCapacity(vertsX * vertsY)
        normals.reserveCapacity(vertsX * vertsY)
        uvs.reserveCapacity(vertsX * vertsY)
        colors.reserveCapacity(vertsX * vertsY)

        for iy in 0..<vertsY {
            for ix in 0..<vertsX {
                let gx = startX + ix
                let gy = startY + iy
                var sample = Heightfield3D.cornerSample(map: map, x: gx, y: gy)
                if dirtTiles.contains(GridPoint(min(gx, map.size - 1), min(gy, map.size - 1)))
                    || dirtTiles.contains(GridPoint(max(gx - 1, 0), max(gy - 1, 0))) {
                    sample.dirt = max(sample.dirt, 0.78)
                    sample.grass *= 0.25
                    sample.sand *= 0.4
                }
                let wx = Float(gx) * Float(Heightfield3D.metersPerTile)
                let wz = Float(gy) * Float(Heightfield3D.metersPerTile)
                positions.append(SCNVector3(wx, Float(sample.height), wz))
                uvs.append(CGPoint(x: CGFloat(gx) * 0.18, y: CGFloat(gy) * 0.18))
                colors.append(splatColor(sample))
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
            colors: &colors,
            indices: &indices,
            vertsX: vertsX,
            vertsY: vertsY
        )

        let positionSource = SCNGeometrySource(vertices: positions)
        let normalSource = SCNGeometrySource(normals: normals)
        let uvSource = SCNGeometrySource(textureCoordinates: uvs)
        let colorData = colors.withUnsafeBytes { Data($0) }
        let colorSource = SCNGeometrySource(
            data: colorData,
            semantic: .color,
            vectorCount: colors.count,
            usesFloatComponents: true,
            componentsPerVector: 4,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<SIMD4<Float>>.stride
        )
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(sources: [positionSource, normalSource, uvSource, colorSource], elements: [element])
        geometry.materials = [terrainMaterial()]

        let node = SCNNode(geometry: geometry)
        node.name = "terrainChunk-\(chunkX)-\(chunkY)"
        node.castsShadow = false
        return node
    }

    private static func appendSkirt(
        positions: inout [SCNVector3],
        normals: inout [SCNVector3],
        uvs: inout [CGPoint],
        colors: inout [SIMD4<Float>],
        indices: inout [UInt32],
        vertsX: Int,
        vertsY: Int
    ) {
        let drop = Float(Heightfield3D.skirtDrop)
        func addEdge(_ a: Int, _ b: Int) {
            let ia = UInt32(positions.count)
            var pa = positions[a]
            var pb = positions[b]
            let ca = colors[a]
            let cb = colors[b]
            positions.append(pa)
            positions.append(pb)
            pa.y -= drop
            pb.y -= drop
            positions.append(pa)
            positions.append(pb)
            normals.append(contentsOf: [SCNVector3(0, 0, 1), SCNVector3(0, 0, 1), SCNVector3(0, 0, 1), SCNVector3(0, 0, 1)])
            uvs.append(contentsOf: [uvs[a], uvs[b], uvs[a], uvs[b]])
            colors.append(contentsOf: [ca, cb, ca, cb])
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

    private static func splatColor(_ sample: Heightfield3D.Sample) -> SIMD4<Float> {
        var grass = Float(sample.grass)
        var dirt = Float(max(sample.dirt, sample.sand))
        var rock = Float(sample.rock)
        var snow = Float(sample.snow)
        let sum = max(0.0001, grass + dirt + rock + snow)
        grass /= sum
        dirt /= sum
        rock /= sum
        snow /= sum
        return SIMD4(grass, dirt, rock, snow)
    }

    private static func terrainMaterial() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = World3D.loadMedievalTexture("terrain_meadow")
            ?? UIColor(red: 0.38, green: 0.58, blue: 0.24, alpha: 1)
        material.diffuse.wrapS = .repeat
        material.diffuse.wrapT = .repeat
        material.roughness.contents = 0.86
        material.metalness.contents = 0.02
        material.locksAmbientWithDiffuse = true
        material.shaderModifiers = [
            .surface: """
            #pragma arguments
            texture2d<float> dirtTex;
            #pragma body
            float4 splat = _surface.diffuse;
            float grassW = _geometry.color.r;
            float dirtW = _geometry.color.g;
            float rockW = _geometry.color.b;
            float snowW = _geometry.color.a;
            constexpr sampler samp(coord::normalized, address::repeat, filter::linear);
            float2 uv = _surface.diffuseTexcoord * 1.0;
            float3 meadow = _surface.diffuse.rgb;
            float3 dirt = dirtTex.sample(samp, uv).rgb;
            float3 rock = float3(0.42, 0.43, 0.40);
            float3 snow = float3(0.90, 0.93, 0.96);
            float3 blended = meadow * grassW + dirt * dirtW + rock * rockW + snow * snowW;
            _surface.diffuse = float4(blended, 1.0);
            """
        ]
        if let dirt = World3D.loadMedievalTexture("terrain_dirt_sand") {
            material.setValue(dirt, forKey: "dirtTex")
        } else {
            material.shaderModifiers = nil
        }
        return material
    }

    private static func pathTiles(map: GameMap, buildings: [Building]) -> Set<GridPoint> {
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
