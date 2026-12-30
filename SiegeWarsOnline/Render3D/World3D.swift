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

    static func modelMinY(_ node: SCNNode) -> Float {
        var lowest = Float.greatestFiniteMagnitude
        var found = false
        node.enumerateHierarchy { child, _ in
            guard child.geometry != nil else { return }
            let box = child.boundingBox
            let corners = [
                SCNVector3(box.min.x, box.min.y, box.min.z),
                SCNVector3(box.min.x, box.min.y, box.max.z),
                SCNVector3(box.max.x, box.min.y, box.min.z),
                SCNVector3(box.max.x, box.min.y, box.max.z)
            ]
            for corner in corners {
                let world = child.convertPosition(corner, to: node)
                lowest = min(lowest, world.y)
                found = true
            }
        }
        if found, lowest.isFinite { return lowest }
        let box = node.boundingBox
        return box.min.y.isFinite ? box.min.y : 0
    }

    static func groundedPosition(
        map: GameMap,
        gridX: Double,
        gridY: Double,
        node: SCNNode,
        field: Heightfield3D.Field? = nil
    ) -> SCNVector3 {
        let height: Double
        if let field {
            height = field.height(gridX: gridX, gridY: gridY)
        } else {
            height = Heightfield3D.height(map: map, gridX: gridX, gridY: gridY)
        }
        let y = CharacterGrounding.groundedY(
            terrainHeight: height,
            modelMinY: Double(modelMinY(node)),
            scale: 1
        )
        return SCNVector3(
            Float(Heightfield3D.worldX(gridX: gridX)),
            Float(y),
            Float(Heightfield3D.worldZ(gridY: gridY))
        )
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

    /// Leave GLTFKit2 materials untouched. Optional tint is the only override
    /// (battle damage / enemy colors). Never attach custom shader modifiers.
    static func prepareLoadedMaterials(on root: SCNNode, wind: Bool, tint: UIColor? = nil) {
        root.enumerateHierarchy { node, _ in
            guard let geometry = node.geometry else { return }
            for material in geometry.materials {
                if let tint {
                    material.multiply.contents = tint
                }
                if isFoliage(material) {
                    material.isDoubleSided = true
                }
            }
        }
        _ = wind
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
            let copy = (geometry.copy() as? SCNGeometry) ?? geometry
            copy.materials = Array(repeating: material, count: max(copy.materials.count, 1))
            node.geometry = copy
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
        var clonedByName: [String: SCNNode] = [:]
        func pair(_ original: SCNNode, _ cloned: SCNNode) {
            map[ObjectIdentifier(original)] = cloned
            if let name = cloned.name, clonedByName[name] == nil {
                clonedByName[name] = cloned
            }
            var unused = cloned.childNodes
            for child in original.childNodes {
                if let name = child.name, let index = unused.firstIndex(where: { $0.name == name }) {
                    pair(child, unused.remove(at: index))
                } else if !unused.isEmpty {
                    pair(child, unused.removeFirst())
                }
            }
        }
        pair(root, clone)

        func remap(_ node: SCNNode) {
            if let skinner = node.skinner {
                let bones = skinner.bones.map { bone -> SCNNode in
                    if let mapped = map[ObjectIdentifier(bone)] { return mapped }
                    if let name = bone.name, let named = clonedByName[name] { return named }
                    return bone
                }
                let sourceGeometry = skinner.baseGeometry ?? node.geometry
                if let sourceGeometry {
                    let geometry = (sourceGeometry.copy() as? SCNGeometry) ?? sourceGeometry
                    let rebuilt = SCNSkinner(
                        baseGeometry: geometry,
                        bones: bones,
                        boneInverseBindTransforms: skinner.boneInverseBindTransforms,
                        boneWeights: skinner.boneWeights,
                        boneIndices: skinner.boneIndices
                    )
                    if let skeleton = skinner.skeleton {
                        rebuilt.skeleton = map[ObjectIdentifier(skeleton)]
                            ?? skeleton.name.flatMap { clonedByName[$0] }
                            ?? clone
                    } else {
                        rebuilt.skeleton = clone
                    }
                    node.geometry = geometry
                    node.skinner = rebuilt
                }
            }
            node.childNodes.forEach(remap)
        }
        remap(clone)
        return clone
    }
}
