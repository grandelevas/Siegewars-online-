import SceneKit
import SiegeWarsCore
import UIKit

enum World3D {
    static func position(map: GameMap, gridX: Double, gridY: Double, lift: Float = 0) -> SCNVector3 {
        let height = Heightfield3D.height(map: map, gridX: gridX, gridY: gridY)
        return SCNVector3(
            Float(Heightfield3D.worldX(gridX: gridX)),
            Float(height) + lift,
            Float(Heightfield3D.worldZ(gridY: gridY))
        )
    }

    static func tileCenter(map: GameMap, _ point: GridPoint, lift: Float = 0) -> SCNVector3 {
        position(map: map, gridX: Double(point.x) + 0.5, gridY: Double(point.y) + 0.5, lift: lift)
    }

    static func footprintCenter(map: GameMap, origin: GridPoint, size: GridSize, lift: Float = 0) -> SCNVector3 {
        position(
            map: map,
            gridX: Double(origin.x) + Double(size.width) * 0.5,
            gridY: Double(origin.y) + Double(size.height) * 0.5,
            lift: lift
        )
    }

    static func yawFacing(dx: Double, dy: Double) -> Float {
        Float(atan2(dx, dy))
    }

    static func loadMedievalTexture(_ name: String) -> UIImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "MedievalArt") {
            return UIImage(contentsOfFile: url.path)
        }
        return UIImage(named: name)
    }
}

enum Material3D {
    static let foliageNames: Set<String> = [
        "leaves_oak", "leaves_pine", "leaves_bush", "leaves_plant", "leaves_autumn",
        "flowers", "grass"
    ]

    static func isFoliage(_ material: SCNMaterial) -> Bool {
        let name = (material.name ?? "").lowercased()
        if foliageNames.contains(name) { return true }
        if name.contains("leaf") || name.contains("leaves") || name.contains("flower") || name.contains("grass") || name.contains("reed") {
            return true
        }
        return material.transparencyMode == .rgbZero || material.transparencyMode == .aOne
    }

    /// Keep GLTFKit2 alpha-mask discard, then add optional wind. Never replace
    /// an existing fragment modifier that already discards transparent texels.
    static func prepareLoadedMaterials(on root: SCNNode, wind: Bool, tint: UIColor? = nil) {
        root.enumerateHierarchy { node, _ in
            guard let geometry = node.geometry else { return }
            for material in geometry.materials {
                preserveAlphaMask(material)
                if wind, isFoliage(material) {
                    addWind(material)
                }
                if let tint {
                    material.multiply.contents = tint
                }
                material.isDoubleSided = material.isDoubleSided || isFoliage(material)
            }
        }
    }

    static func preserveAlphaMask(_ material: SCNMaterial) {
        var modifiers = material.shaderModifiers ?? [:]
        let fragment = modifiers[.fragment] ?? ""
        let surface = modifiers[.surface] ?? ""
        let alreadyDiscards = fragment.contains("discard_fragment") || surface.contains("discard_fragment")
        if isFoliage(material) || material.transparencyMode != .default {
            material.transparencyMode = .aOne
            material.blendMode = .alpha
            material.writesToDepthBuffer = true
            if !alreadyDiscards {
                let discard = """
                #pragma transparent
                #pragma body
                if (_surface.diffuse.a < 0.35) {
                    discard_fragment();
                }
                """
                modifiers[.fragment] = fragment.isEmpty ? discard : fragment + "\n" + discard
            }
        }
        if !modifiers.isEmpty {
            material.shaderModifiers = modifiers
        }
    }

    static func addWind(_ material: SCNMaterial) {
        var modifiers = material.shaderModifiers ?? [:]
        let geometry = modifiers[.geometry] ?? ""
        guard !geometry.contains("sw_wind") else { return }
        let wind = """
        #pragma body
        float sw_wind = sin(u_time * 1.35 + _geometry.position.x * 0.41 + _geometry.position.z * 0.29);
        float sw_amp = 0.045 * max(_geometry.position.y, 0.0);
        _geometry.position.x += sw_wind * sw_amp;
        _geometry.position.z += cos(u_time * 1.1 + _geometry.position.x * 0.22) * sw_amp * 0.45;
        """
        modifiers[.geometry] = geometry.isEmpty ? wind : geometry + "\n" + wind
        material.shaderModifiers = modifiers
        preserveAlphaMask(material)
    }

    static func ghost(valid: Bool) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = valid
            ? UIColor(red: 0.28, green: 0.78, blue: 0.38, alpha: 0.55)
            : UIColor(red: 0.86, green: 0.22, blue: 0.2, alpha: 0.55)
        material.transparency = 0.55
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        return material
    }

    static func applyGhost(_ root: SCNNode, valid: Bool) {
        let material = ghost(valid: valid)
        root.enumerateHierarchy { node, _ in
            guard let geometry = node.geometry else { return }
            geometry.materials = Array(repeating: material, count: max(geometry.materials.count, 1))
        }
        root.opacity = 0.72
    }
}

enum SceneKitClone {
    static func cloneSharingGeometry(_ root: SCNNode) -> SCNNode {
        let clone = root.clone()
        clone.enumerateHierarchy { node, _ in
            node.geometry = node.geometry
        }
        return clone
    }

    /// Clone a skinned hierarchy so every unit owns an independent skeleton.
    static func cloneSkinned(_ root: SCNNode) -> SCNNode {
        let clone = root.clone()
        var map: [ObjectIdentifier: SCNNode] = [:]
        func pair(_ original: SCNNode, _ cloned: SCNNode) {
            map[ObjectIdentifier(original)] = cloned
            let count = min(original.childNodes.count, cloned.childNodes.count)
            for index in 0..<count {
                pair(original.childNodes[index], cloned.childNodes[index])
            }
        }
        pair(root, clone)

        func remap(_ node: SCNNode) {
            if let skinner = node.skinner {
                let bones = skinner.bones.map { map[ObjectIdentifier($0)] ?? $0 }
                let geometry = skinner.baseGeometry ?? node.geometry
                if let geometry {
                    let rebuilt = SCNSkinner(
                        baseGeometry: geometry,
                        bones: bones,
                        boneInverseBindTransforms: skinner.boneInverseBindTransforms,
                        boneWeights: skinner.boneWeights,
                        boneIndices: skinner.boneIndices
                    )
                    if let skeleton = skinner.skeleton {
                        rebuilt.skeleton = map[ObjectIdentifier(skeleton)] ?? clone
                    } else {
                        rebuilt.skeleton = clone
                    }
                    node.skinner = rebuilt
                    node.geometry = geometry.copy() as? SCNGeometry ?? geometry
                }
            }
            node.childNodes.forEach(remap)
        }
        remap(clone)
        return clone
    }
}
