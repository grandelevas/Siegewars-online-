import SceneKit
import SiegeWarsCore
import UIKit

/// Native SceneKit fog mesh: no custom shader modifiers. The overlay follows
/// the heightfield and paints unexplored / explored / visible from a texture.
enum Fog3DOverlay {
    static let textureSize = 256

    static func build(map: GameMap) -> SCNNode {
        let field = Heightfield3D.Field(map: map)
        let size = map.size
        let verts = size + 1
        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        positions.reserveCapacity(verts * verts)

        for y in 0...size {
            for x in 0...size {
                let sample = field.cornerSample(x: x, y: y)
                positions.append(
                    SCNVector3(
                        Float(x) * Float(Heightfield3D.metersPerTile),
                        Float(sample.height) + 0.42,
                        Float(y) * Float(Heightfield3D.metersPerTile)
                    )
                )
                normals.append(SCNVector3(0, 1, 0))
                uvs.append(CGPoint(x: CGFloat(x) / CGFloat(max(size, 1)), y: CGFloat(y) / CGFloat(max(size, 1))))
            }
        }

        var indices: [UInt32] = []
        for y in 0..<size {
            for x in 0..<size {
                let i0 = UInt32(y * verts + x)
                let i1 = i0 + 1
                let i2 = i0 + UInt32(verts)
                let i3 = i2 + 1
                indices.append(contentsOf: [i0, i2, i1, i1, i2, i3])
            }
        }

        let geometry = SCNGeometry(
            sources: [
                SCNGeometrySource(vertices: positions),
                SCNGeometrySource(normals: normals),
                SCNGeometrySource(textureCoordinates: uvs)
            ],
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
        )
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = texture(for: FogOfWar(width: size, height: size))
        material.diffuse.magnificationFilter = .linear
        material.diffuse.minificationFilter = .linear
        material.diffuse.wrapS = .clamp
        material.diffuse.wrapT = .clamp
        material.transparencyMode = .aOne
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        geometry.materials = [material]

        let node = SCNNode(geometry: geometry)
        node.name = "fog3D"
        node.castsShadow = false
        node.renderingOrder = 40
        return node
    }

    static func apply(_ fog: FogOfWar, to node: SCNNode) {
        node.geometry?.firstMaterial?.diffuse.contents = texture(for: fog)
    }

    static func texture(for fog: FogOfWar) -> UIImage {
        let size = textureSize
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let mapW = max(fog.width, 1)
        let mapH = max(fog.height, 1)
        for py in 0..<size {
            let gy = min(mapH - 1, Int((Double(py) + 0.5) / Double(size) * Double(mapH)))
            for px in 0..<size {
                let gx = min(mapW - 1, Int((Double(px) + 0.5) / Double(size) * Double(mapW)))
                let visibility = fog.visibility(x: gx, y: gy)
                let i = (py * size + px) * 4
                switch visibility {
                case .visible:
                    pixels[i] = 0
                    pixels[i + 1] = 0
                    pixels[i + 2] = 0
                    pixels[i + 3] = 0
                case .explored:
                    pixels[i] = 8
                    pixels[i + 1] = 13
                    pixels[i + 2] = 19
                    pixels[i + 3] = 118
                case .unexplored:
                    pixels[i] = 7
                    pixels[i + 1] = 13
                    pixels[i + 2] = 22
                    pixels[i + 3] = 236
                }
            }
        }
        return TextureRaster.image(pixels: pixels, size: size) ?? UIImage()
    }
}
