import SceneKit
import SiegeWarsCore
import UIKit

enum Water3DBuilder {
    static func build(map: GameMap) -> SCNNode {
        let size = map.size
        let verts = size + 1
        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        var depths: [SIMD4<Float>] = []
        positions.reserveCapacity(verts * verts)

        for y in 0...size {
            for x in 0...size {
                let sample = Heightfield3D.cornerSample(map: map, x: x, y: y)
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
                depths.append(SIMD4(depth, sample.height < 0.15 ? 1 : 0, 0, 1))
            }
        }

        var indices: [UInt32] = []
        for y in 0..<size {
            for x in 0..<size {
                let i0 = UInt32(y * verts + x)
                let i1 = i0 + 1
                let i2 = i0 + UInt32(verts)
                let i3 = i2 + 1
                let wet = depths[Int(i0)].x + depths[Int(i1)].x + depths[Int(i2)].x + depths[Int(i3)].x
                if wet <= 0.02 { continue }
                indices.append(contentsOf: [i0, i2, i1, i1, i2, i3])
            }
        }

        let colorData = depths.withUnsafeBytes { Data($0) }
        let colorSource = SCNGeometrySource(
            data: colorData,
            semantic: .color,
            vectorCount: depths.count,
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
        return node
    }

    private static func waterMaterial() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor(red: 0.12, green: 0.62, blue: 0.64, alpha: 0.92)
        material.metalness.contents = 0.08
        material.roughness.contents = 0.12
        material.transparency = 0.88
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = false
        material.shaderModifiers = [
            .geometry: """
            #pragma body
            float wave = sin(u_time * 1.4 + _geometry.position.x * 0.18 + _geometry.position.z * 0.13) * 0.045;
            wave += cos(u_time * 1.9 + _geometry.position.z * 0.22) * 0.03;
            _geometry.position.y += wave;
            """,
            .surface: """
            #pragma body
            float depth = max(_geometry.color.r, 0.0);
            float shore = saturate(1.0 - depth / 1.6);
            float3 shallow = float3(0.55, 0.86, 0.78);
            float3 turquoise = float3(0.10, 0.70, 0.72);
            float3 deep = float3(0.04, 0.32, 0.38);
            float3 water = mix(shallow, turquoise, saturate(depth / 1.1));
            water = mix(water, deep, saturate((depth - 1.1) / 2.2));
            float2 uv1 = _surface.diffuseTexcoord + float2(u_time * 0.035, u_time * 0.02);
            float2 uv2 = _surface.diffuseTexcoord * 1.7 - float2(u_time * 0.028, u_time * 0.04);
            float ripples = 0.5 + 0.5 * sin((uv1.x + uv1.y) * 28.0) * cos((uv2.x - uv2.y) * 22.0);
            water += ripples * 0.045;
            float foam = smoothstep(0.18, 0.0, depth) * (0.55 + 0.45 * ripples);
            water = mix(water, float3(0.93, 0.96, 0.95), foam * 0.7);
            float caustic = pow(saturate(sin(uv1.x * 40.0 + u_time) * sin(uv2.y * 36.0 - u_time * 1.3)), 4.0);
            water += caustic * shore * 0.12;
            _surface.diffuse = float4(water, 0.90);
            _surface.roughness = 0.08 + shore * 0.1;
            """,
            .fragment: """
            #pragma body
            float spec = pow(saturate(dot(normalize(_surface.normal), normalize(float3(0.35, 0.82, 0.28)))), 48.0);
            _output.color.rgb += spec * float3(1.0, 0.93, 0.72) * 0.55;
            """
        ]
        return material
    }
}
