import SceneKit
import SiegeWarsCore
import UIKit

enum Water3DBuilder {
    static func build(map: GameMap) -> SCNNode {
        let size = map.size
        let field = Heightfield3D.Field(map: map)
        let verts = size + 1
        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        var colors: [SIMD4<Float>] = []
        var depths: [Float] = []
        positions.reserveCapacity(verts * verts)

        for y in 0...size {
            for x in 0...size {
                let sample = field.cornerSample(x: x, y: y)
                let depth = Float(max(sample.waterDepth, sample.height < 0 ? -sample.height : 0))
                positions.append(
                    SCNVector3(
                        Float(x) * Float(Heightfield3D.metersPerTile),
                        0,
                        Float(y) * Float(Heightfield3D.metersPerTile)
                    )
                )
                normals.append(SCNVector3(0, 1, 0))
                uvs.append(CGPoint(x: CGFloat(x) * 0.12, y: CGFloat(y) * 0.12))
                colors.append(waterVertexColor(depth: depth, shoreline: sample.height < 0.18))
                depths.append(depth)
            }
        }

        var indices: [UInt32] = []
        for y in 0..<size {
            for x in 0..<size {
                let i0 = UInt32(y * verts + x)
                let i1 = i0 + 1
                let i2 = i0 + UInt32(verts)
                let i3 = i2 + 1
                let wet = depths[Int(i0)] + depths[Int(i1)] + depths[Int(i2)] + depths[Int(i3)]
                if wet <= 0.02 { continue }
                indices.append(contentsOf: [i0, i2, i1, i1, i2, i3])
            }
        }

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
        let geometry = SCNGeometry(
            sources: [
                SCNGeometrySource(vertices: positions),
                SCNGeometrySource(normals: normals),
                SCNGeometrySource(textureCoordinates: uvs),
                colorSource
            ],
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
        )
        geometry.materials = [waterMaterial()]
        let node = SCNNode(geometry: geometry)
        node.name = "water3D"
        node.castsShadow = false
        // Draw after the path overlay so shoreline sand cannot cover the water plane.
        node.renderingOrder = 12
        return node
    }

    static func animate(in scene: SCNScene, time: TimeInterval) {
        guard let water = scene.rootNode.childNode(withName: "water3D", recursively: true),
              let material = water.geometry?.firstMaterial else { return }
        let t = Float(time)
        var diffuse = SCNMatrix4Identity
        diffuse = SCNMatrix4Translate(diffuse, t * 0.035, t * 0.02, 0)
        material.diffuse.contentsTransform = diffuse
        var normal = SCNMatrix4Identity
        normal = SCNMatrix4Translate(normal, -t * 0.028, t * 0.04, 0)
        material.normal.contentsTransform = normal
    }

    private static func waterVertexColor(depth: Float, shoreline: Bool) -> SIMD4<Float> {
        let d = max(depth, 0)
        let shore = max(0, min(1, 1 - d / 1.6))
        let shallow = SIMD3<Float>(0.62, 0.92, 0.86)
        let turquoise = SIMD3<Float>(0.16, 0.76, 0.78)
        let deep = SIMD3<Float>(0.07, 0.40, 0.52)
        var rgb = mix(shallow, turquoise, min(1, d / 1.1))
        rgb = mix(rgb, deep, min(1, max(0, (d - 1.1) / 2.2)))
        let foam = shoreline ? max(0, min(1, (0.22 - d) / 0.22)) * 0.72 : shore * 0.18
        rgb = mix(rgb, SIMD3(0.93, 0.96, 0.95), foam)
        return SIMD4(rgb.x, rgb.y, rgb.z, 1)
    }

    private static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        a + (b - a) * max(0, min(1, t))
    }

    private static func waterMaterial() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        let maps = WaterMaps.shared
        material.diffuse.contents = maps.diffuse
        material.diffuse.wrapS = .repeat
        material.diffuse.wrapT = .repeat
        material.normal.contents = maps.normal
        material.normal.wrapS = .repeat
        material.normal.wrapT = .repeat
        material.metalness.contents = 0.08
        material.roughness.contents = 0.12
        material.specular.contents = UIColor(white: 0.92, alpha: 1)
        material.transparency = 0.92
        material.transparencyMode = .aOne
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.readsFromDepthBuffer = true
        material.isDoubleSided = true
        material.locksAmbientWithDiffuse = true
        return material
    }
}

private struct WaterMaps {
    let diffuse: UIImage
    let normal: UIImage

    static let shared = WaterMaps.make()

    static func make() -> WaterMaps {
        if let baked = TextureRaster.cached("terrain_water"),
           let diffuse = TextureRaster.image(pixels: baked.pixels, width: baked.width, height: baked.height) {
            return WaterMaps(diffuse: diffuse, normal: normalMap(from: baked))
        }
        let generated = generateRipples(size: 256)
        return WaterMaps(
            diffuse: TextureRaster.image(pixels: generated.diffuse, size: 256) ?? UIImage(),
            normal: TextureRaster.image(pixels: generated.normal, size: 256) ?? UIImage()
        )
    }

    private static func normalMap(from raster: TextureRaster) -> UIImage {
        var pixels = [UInt8](repeating: 255, count: raster.width * raster.height * 4)
        for y in 0..<raster.height {
            for x in 0..<raster.width {
                let l = luminance(raster, x: (x - 1 + raster.width) % raster.width, y: y)
                let r = luminance(raster, x: (x + 1) % raster.width, y: y)
                let d = luminance(raster, x: x, y: (y - 1 + raster.height) % raster.height)
                let u = luminance(raster, x: x, y: (y + 1) % raster.height)
                var nx = (l - r) * 2.4
                var ny = (d - u) * 2.4
                var nz: Float = 1
                let len = max(0.0001, sqrt(nx * nx + ny * ny + nz * nz))
                nx /= len
                ny /= len
                nz /= len
                let i = (y * raster.width + x) * 4
                pixels[i] = UInt8(max(0, min(255, Int(((nx * 0.5 + 0.5) * 255).rounded()))))
                pixels[i + 1] = UInt8(max(0, min(255, Int(((ny * 0.5 + 0.5) * 255).rounded()))))
                pixels[i + 2] = UInt8(max(0, min(255, Int(((nz * 0.5 + 0.5) * 255).rounded()))))
                pixels[i + 3] = 255
            }
        }
        return TextureRaster.image(pixels: pixels, width: raster.width, height: raster.height) ?? UIImage()
    }

    private static func luminance(_ raster: TextureRaster, x: Int, y: Int) -> Float {
        let i = (y * raster.width + x) * 4
        return (Float(raster.pixels[i]) * 0.30 + Float(raster.pixels[i + 1]) * 0.59 + Float(raster.pixels[i + 2]) * 0.11) / 255
    }

    private static func generateRipples(size: Int) -> (diffuse: [UInt8], normal: [UInt8]) {
        var diffuse = [UInt8](repeating: 255, count: size * size * 4)
        var height = [Float](repeating: 0, count: size * size)
        for y in 0..<size {
            for x in 0..<size {
                let u = Float(x) / Float(size)
                let v = Float(y) / Float(size)
                let wave = 0.5 + 0.5 * sin((u + v) * 28) * cos((u - v) * 22)
                let caustic = pow(max(0, sin(u * 40) * sin(v * 36)), 4)
                height[y * size + x] = wave * 0.65 + caustic * 0.35
                let i = (y * size + x) * 4
                diffuse[i] = UInt8(min(255, Int((0.18 + wave * 0.10 + caustic * 0.12) * 255)))
                diffuse[i + 1] = UInt8(min(255, Int((0.72 + wave * 0.10 + caustic * 0.12) * 255)))
                diffuse[i + 2] = UInt8(min(255, Int((0.76 + wave * 0.08 + caustic * 0.10) * 255)))
                diffuse[i + 3] = 255
            }
        }
        var normal = [UInt8](repeating: 255, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let l = height[y * size + (x - 1 + size) % size]
                let r = height[y * size + (x + 1) % size]
                let d = height[((y - 1 + size) % size) * size + x]
                let u = height[((y + 1) % size) * size + x]
                var nx = (l - r) * 2.2
                var ny = (d - u) * 2.2
                var nz: Float = 1
                let len = max(0.0001, sqrt(nx * nx + ny * ny + nz * nz))
                nx /= len
                ny /= len
                nz /= len
                let i = (y * size + x) * 4
                normal[i] = UInt8(max(0, min(255, Int(((nx * 0.5 + 0.5) * 255).rounded()))))
                normal[i + 1] = UInt8(max(0, min(255, Int(((ny * 0.5 + 0.5) * 255).rounded()))))
                normal[i + 2] = UInt8(max(0, min(255, Int(((nz * 0.5 + 0.5) * 255).rounded()))))
                normal[i + 3] = 255
            }
        }
        return (diffuse, normal)
    }
}
