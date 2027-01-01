import XCTest
@testable import SiegeWarsCore

final class AnimalSkinningTests: XCTestCase {
    func testQuadrupedSkinsUseArmatureSkeletonsAndRigidLegBones() throws {
        let animals = repoRoot().appendingPathComponent("SiegeWarsOnline/Resources/Models3D/animals")
        let expectedSkeleton = [
            "donkey": "AnimalArmature",
            "deer": "AnimalArmature",
            "doe": "Main",
            "rabbit": "Main",
            "pig": "root"
        ]
        for (name, skeletonName) in expectedSkeleton {
            let payload = try gltfPayload(animals.appendingPathComponent("\(name).gltf"))
            let nodes = payload.json["nodes"] as? [[String: Any]] ?? []
            let skins = payload.json["skins"] as? [[String: Any]] ?? []
            let skin = try XCTUnwrap(skins.first, "\(name) is missing a skin")
            let skeletonIndex = try XCTUnwrap(intValue(skin["skeleton"]), "\(name) skin has no skeleton root")
            XCTAssertEqual(nodes[skeletonIndex]["name"] as? String, skeletonName, "\(name) skeleton root")

            let joints = skin["joints"] as? [Int] ?? []
            let jointNames = joints.map { index -> String in
                (nodes[index]["name"] as? String) ?? ""
            }
            XCTAssertEqual(Set(jointNames).count, jointNames.count, "\(name) has duplicate joint names")

            var ikWeighted = 0
            for mesh in payload.json["meshes"] as? [[String: Any]] ?? [] {
                for primitive in mesh["primitives"] as? [[String: Any]] ?? [] {
                    let attributes = primitive["attributes"] as? [String: Any] ?? [:]
                    let jointsAccessor = try XCTUnwrap(intValue(attributes["JOINTS_0"]))
                    let weightsAccessor = try XCTUnwrap(intValue(attributes["WEIGHTS_0"]))
                    let jointRows = try readJointAccessor(json: payload.json, blob: payload.bin, index: jointsAccessor)
                    let weightRows = try readWeightAccessor(json: payload.json, blob: payload.bin, index: weightsAccessor)
                    XCTAssertEqual(jointRows.count, weightRows.count)
                    for (jointRow, weightRow) in zip(jointRows, weightRows) {
                        let weightSum = weightRow.reduce(0, +)
                        XCTAssertEqual(weightSum, 1, accuracy: 0.02, "\(name) has unnormalized skin weights")
                        for (slot, weight) in zip(jointRow, weightRow) where weight > 0.001 {
                            let bone = jointNames[slot]
                            if bone.hasPrefix("IK") || bone.hasPrefix("FF") || bone.contains("Pole") {
                                ikWeighted += 1
                            }
                        }
                    }
                }
            }
            XCTAssertEqual(ikWeighted, 0, "\(name) still skins vertices to IK/control bones")
        }
    }

    func testDonkeyAndDeerWalkClipsDriveTheDeformLegBones() throws {
        let animals = repoRoot().appendingPathComponent("SiegeWarsOnline/Resources/Models3D/animals")
        for name in ["donkey", "deer"] {
            let payload = try gltfPayload(animals.appendingPathComponent("\(name).gltf"))
            let joints = try skinJointNames(payload.json)
            XCTAssertTrue(joints.contains("FrontLowerLeg_L"))
            XCTAssertTrue(joints.contains("BackLowerLeg_L"))
            let walkBones = try animationBones(payload.json, clip: "Walk")
            XCTAssertTrue(walkBones.contains("FrontUpperLeg_L"))
            XCTAssertTrue(walkBones.contains("FrontLowerLeg_L"))
            XCTAssertTrue(walkBones.contains("BackUpperLeg_L"))
            XCTAssertTrue(walkBones.contains("BackLowerLeg_L"))
            XCTAssertTrue(
                SkeletalAnimationBinding.tracksBind(targets: walkBones, joints: joints.union(nodeNames(payload.json))),
                "\(name) Walk targets bones missing from the rig: \(walkBones.subtracting(joints.union(nodeNames(payload.json))))"
            )
        }
    }

    func testRabbitAndPigWalkWithoutControlBoneWeights() throws {
        let animals = repoRoot().appendingPathComponent("SiegeWarsOnline/Resources/Models3D/animals")
        for name in ["rabbit", "pig"] {
            let payload = try gltfPayload(animals.appendingPathComponent("\(name).gltf"))
            let names = try animationNames(payload.json)
            XCTAssertTrue(names.contains("Walk"), "\(name) is missing Walk")
            let joints = try skinJointNames(payload.json)
            let walkBones = try animationBones(payload.json, clip: "Walk")
            XCTAssertFalse(walkBones.isEmpty)
            XCTAssertTrue(walkBones.isSubset(of: joints.union(nodeNames(payload.json))))
        }
    }

    private func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func gltfPayload(_ url: URL) throws -> (json: [String: Any], bin: Data) {
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] ?? [:]
        let buffers = json["buffers"] as? [[String: Any]] ?? []
        let uri = try XCTUnwrap(buffers.first?["uri"] as? String)
        let bin = try Data(contentsOf: url.deletingLastPathComponent().appendingPathComponent(uri))
        return (json, bin)
    }

    private func nodeNames(_ json: [String: Any]) -> Set<String> {
        let nodes = json["nodes"] as? [[String: Any]] ?? []
        return Set(nodes.compactMap { $0["name"] as? String })
    }

    private func skinJointNames(_ json: [String: Any]) throws -> Set<String> {
        let nodes = json["nodes"] as? [[String: Any]] ?? []
        let skins = json["skins"] as? [[String: Any]] ?? []
        let joints = skins.first?["joints"] as? [Int] ?? []
        return Set(joints.compactMap { index in
            guard nodes.indices.contains(index) else { return nil }
            return nodes[index]["name"] as? String
        })
    }

    private func animationNames(_ json: [String: Any]) throws -> Set<String> {
        let animations = json["animations"] as? [[String: Any]] ?? []
        return Set(animations.compactMap { $0["name"] as? String })
    }

    private func animationBones(_ json: [String: Any], clip: String) throws -> Set<String> {
        let nodes = json["nodes"] as? [[String: Any]] ?? []
        let animations = json["animations"] as? [[String: Any]] ?? []
        let animation = try XCTUnwrap(animations.first(where: { ($0["name"] as? String) == clip }))
        var bones: Set<String> = []
        for channel in animation["channels"] as? [[String: Any]] ?? [] {
            let target = channel["target"] as? [String: Any]
            guard let index = intValue(target?["node"]), nodes.indices.contains(index) else { continue }
            if let name = nodes[index]["name"] as? String {
                bones.insert(name)
            }
        }
        return bones
    }

    private func readJointAccessor(json: [String: Any], blob: Data, index: Int) throws -> [[Int]] {
        let accessors = json["accessors"] as? [[String: Any]] ?? []
        let views = json["bufferViews"] as? [[String: Any]] ?? []
        let accessor = accessors[index]
        XCTAssertEqual(intValue(accessor["componentType"]), 5121)
        XCTAssertEqual(accessor["type"] as? String, "VEC4")
        let view = views[try XCTUnwrap(intValue(accessor["bufferView"]))]
        let count = try XCTUnwrap(intValue(accessor["count"]))
        let start = (intValue(view["byteOffset"]) ?? 0) + (intValue(accessor["byteOffset"]) ?? 0)
        var rows: [[Int]] = []
        for i in 0..<count {
            let offset = start + i * 4
            rows.append([Int(blob[offset]), Int(blob[offset + 1]), Int(blob[offset + 2]), Int(blob[offset + 3])])
        }
        return rows
    }

    private func readWeightAccessor(json: [String: Any], blob: Data, index: Int) throws -> [[Float]] {
        let accessors = json["accessors"] as? [[String: Any]] ?? []
        let views = json["bufferViews"] as? [[String: Any]] ?? []
        let accessor = accessors[index]
        XCTAssertEqual(intValue(accessor["componentType"]), 5126)
        XCTAssertEqual(accessor["type"] as? String, "VEC4")
        let view = views[try XCTUnwrap(intValue(accessor["bufferView"]))]
        let count = try XCTUnwrap(intValue(accessor["count"]))
        let start = (intValue(view["byteOffset"]) ?? 0) + (intValue(accessor["byteOffset"]) ?? 0)
        var rows: [[Float]] = []
        for i in 0..<count {
            let offset = start + i * 16
            var row: [Float] = []
            for component in 0..<4 {
                let byte = offset + component * 4
                let bits = UInt32(blob[byte])
                    | UInt32(blob[byte + 1]) << 8
                    | UInt32(blob[byte + 2]) << 16
                    | UInt32(blob[byte + 3]) << 24
                row.append(Float(bitPattern: bits))
            }
            rows.append(row)
        }
        return rows
    }

    private func intValue(_ any: Any?) -> Int? {
        if let value = any as? Int { return value }
        if let value = any as? NSNumber { return value.intValue }
        return nil
    }
}
