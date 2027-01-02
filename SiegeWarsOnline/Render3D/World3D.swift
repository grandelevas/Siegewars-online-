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

    /// Cached heightfield sample. Placement ghosts and unit grounding must use
    /// this path so a drag never re-runs shoreline scans on the live map.
    static func position(field: Heightfield3D.Field, gridX: Double, gridY: Double, lift: Float = 0) -> SCNVector3 {
        let height = field.height(gridX: gridX, gridY: gridY)
        return SCNVector3(
            Float(Heightfield3D.worldX(gridX: gridX)),
            Float(height) + lift,
            Float(Heightfield3D.worldZ(gridY: gridY))
        )
    }

    static func tileCenter(map: GameMap, _ point: GridPoint, lift: Float = 0) -> SCNVector3 {
        position(map: map, gridX: Double(point.x) + 0.5, gridY: Double(point.y) + 0.5, lift: lift)
    }

    static func tileCenter(field: Heightfield3D.Field, _ point: GridPoint, lift: Float = 0) -> SCNVector3 {
        position(field: field, gridX: Double(point.x) + 0.5, gridY: Double(point.y) + 0.5, lift: lift)
    }

    static func footprintCenter(map: GameMap, origin: GridPoint, size: GridSize, lift: Float = 0) -> SCNVector3 {
        position(
            map: map,
            gridX: Double(origin.x) + Double(size.width) * 0.5,
            gridY: Double(origin.y) + Double(size.height) * 0.5,
            lift: lift
        )
    }

    static func footprintCenter(field: Heightfield3D.Field, origin: GridPoint, size: GridSize, lift: Float = 0) -> SCNVector3 {
        position(
            field: field,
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
        field: Heightfield3D.Field? = nil,
        cachedMinY: Float? = nil
    ) -> SCNVector3 {
        let height: Double
        if let field {
            height = field.height(gridX: gridX, gridY: gridY)
        } else {
            height = Heightfield3D.height(map: map, gridX: gridX, gridY: gridY)
        }
        let y = CharacterGrounding.groundedY(
            terrainHeight: height,
            modelMinY: Double(cachedMinY ?? modelMinY(node)),
            scale: 1
        )
        return SCNVector3(
            Float(Heightfield3D.worldX(gridX: gridX)),
            Float(y),
            Float(Heightfield3D.worldZ(gridY: gridY))
        )
    }

    static func loadMedievalTexture(_ name: String) -> UIImage? {
        let bundle = Bundle.main
        let candidates: [URL?] = [
            bundle.url(forResource: name, withExtension: "png", subdirectory: "MedievalArt"),
            bundle.url(forResource: name, withExtension: "png"),
            bundle.url(forResource: name, withExtension: "jpg", subdirectory: "MedievalArt"),
            bundle.url(forResource: name, withExtension: "jpg", subdirectory: "Models3D/nature/textures"),
            bundle.url(forResource: name, withExtension: "jpg")
        ]
        for url in candidates {
            if let url, let image = UIImage(contentsOfFile: url.path) ?? (try? Data(contentsOf: url)).flatMap(UIImage.init(data:)) {
                return image
            }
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
    /// `SCNNode.clone()` copies nodes but the cloned `SCNSkinner` often still
    /// references the template bones. Rebuild every skinner against this clone.
    static func cloneSkinned(_ root: SCNNode) -> SCNNode {
        let clone = root.clone()
        var cloneForOriginal: [ObjectIdentifier: SCNNode] = [:]
        var originalForClone: [ObjectIdentifier: SCNNode] = [:]
        var clonedIDs: Set<ObjectIdentifier> = []

        func pair(_ original: SCNNode, _ cloned: SCNNode) {
            cloneForOriginal[ObjectIdentifier(original)] = cloned
            originalForClone[ObjectIdentifier(cloned)] = original
            clonedIDs.insert(ObjectIdentifier(cloned))
            let count = min(original.childNodes.count, cloned.childNodes.count)
            for index in 0..<count {
                pair(original.childNodes[index], cloned.childNodes[index])
            }
        }
        pair(root, clone)

        func clonedBone(_ bone: SCNNode) -> SCNNode {
            if clonedIDs.contains(ObjectIdentifier(bone)) {
                return bone
            }
            if let mapped = cloneForOriginal[ObjectIdentifier(bone)] {
                return mapped
            }
            if let name = bone.name, let named = clone.childNode(withName: name, recursively: true) {
                return named
            }
            return bone
        }

        func remap(_ cloned: SCNNode) {
            let original = originalForClone[ObjectIdentifier(cloned)]
            if let skinner = original?.skinner ?? cloned.skinner {
                let bones = skinner.bones.map(clonedBone)
                let sourceGeometry = skinner.baseGeometry ?? cloned.geometry ?? original?.geometry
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
                        rebuilt.skeleton = clonedBone(skeleton)
                    } else {
                        // Quaternius animals omit `skin.skeleton`. SceneKit then
                        // treats the mesh node as the skeleton, even though the
                        // leg joints live under AnimalArmature / Main / root.
                        rebuilt.skeleton =
                            clone.childNode(withName: "AnimalArmature", recursively: true)
                            ?? clone.childNode(withName: "Armature", recursively: true)
                            ?? clone.childNode(withName: "Main", recursively: true)
                            ?? clone.childNode(withName: "root", recursively: true)
                            ?? clone
                    }
                    rebuilt.baseGeometryBindTransform = skinner.baseGeometryBindTransform
                    cloned.geometry = geometry
                    cloned.skinner = rebuilt
                }
            }
            cloned.childNodes.forEach(remap)
        }
        remap(clone)
        return clone
    }

    static func skinnerBonesBelong(to root: SCNNode) -> Bool {
        var owned: Set<ObjectIdentifier> = [ObjectIdentifier(root)]
        root.enumerateChildNodes { node, _ in
            owned.insert(ObjectIdentifier(node))
        }
        var ok = true
        root.enumerateHierarchy { node, _ in
            guard let skinner = node.skinner else { return }
            if skinner.bones.contains(where: { !owned.contains(ObjectIdentifier($0)) }) {
                ok = false
            }
            if let skeleton = skinner.skeleton, !owned.contains(ObjectIdentifier(skeleton)) {
                ok = false
            }
        }
        return ok
    }
}
