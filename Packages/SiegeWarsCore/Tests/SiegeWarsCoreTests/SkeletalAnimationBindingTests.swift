import XCTest
@testable import SiegeWarsCore

final class SkeletalAnimationBindingTests: XCTestCase {
    func testGLTFKitKeyPathsRetargetToUniqueCloneBones() {
        let rename = [
            "pelvis": "c7_pelvis",
            "upperarm_l": "c7_upperarm_l",
            "thigh_r": "c7_thigh_r"
        ]
        XCTAssertEqual(
            SkeletalAnimationBinding.retargetKeyPath("/pelvis.orientation", rename: rename),
            "/c7_pelvis.orientation"
        )
        XCTAssertEqual(
            SkeletalAnimationBinding.retargetKeyPath("/upperarm_l.position", rename: rename),
            "/c7_upperarm_l.position"
        )
        XCTAssertEqual(
            SkeletalAnimationBinding.retargetKeyPath("/missing.scale", rename: rename),
            "/missing.scale"
        )
        XCTAssertEqual(SkeletalAnimationBinding.boneName(inGLTFKitKeyPath: "/thigh_r.orientation"), "thigh_r")
        XCTAssertNil(SkeletalAnimationBinding.boneName(inGLTFKitKeyPath: "orientation"))
    }

    func testMaleAndFemaleAnimationBonesMatchEveryCharacterRig() throws {
        let models = repoRoot().appendingPathComponent("SiegeWarsOnline/Resources/Models3D/characters")
        let maleBones = try animationBones(in: models.appendingPathComponent("anims_male.glb"), clip: "Walk")
        let femaleBones = try animationBones(in: models.appendingPathComponent("anims_female.glb"), clip: "Walk")
        let idleMale = try animationBones(in: models.appendingPathComponent("anims_male.glb"), clip: "Idle")
        XCTAssertEqual(maleBones, idleMale)
        XCTAssertTrue(maleBones.contains("pelvis"))
        XCTAssertTrue(maleBones.contains("upperarm_l"))
        XCTAssertTrue(maleBones.contains("thigh_l"))
        XCTAssertGreaterThanOrEqual(maleBones.count, 50)

        let maleCharacters = [
            "villager_male", "villager_male_b", "woodcutter", "miner",
            "builder", "scout", "swordsman", "spearman", "archer"
        ]
        for name in maleCharacters {
            let joints = try characterJoints(in: models.appendingPathComponent("\(name).gltf"))
            XCTAssertTrue(maleBones.isSubset(of: joints), "\(name) is missing Walk bones \(maleBones.subtracting(joints))")
        }

        let femaleJoints = try characterJoints(in: models.appendingPathComponent("villager_female.gltf"))
        XCTAssertTrue(femaleBones.isSubset(of: femaleJoints), "villager_female is missing Walk bones \(femaleBones.subtracting(femaleJoints))")
        XCTAssertEqual(maleBones, femaleBones)
    }

    func testAnimationLibrariesExposeWalkIdleAndCarryClips() throws {
        let models = repoRoot().appendingPathComponent("SiegeWarsOnline/Resources/Models3D/characters")
        for file in ["anims_male.glb", "anims_female.glb"] {
            let names = try animationNames(in: models.appendingPathComponent(file))
            for clip in ["Idle", "Walk", "Carry", "CrouchIdle", "CrouchWalk", "CombatIdle", "ShieldIdle"] {
                XCTAssertTrue(names.contains(clip), "\(file) is missing \(clip)")
            }
        }
    }

    func testVillageHUDPinsTheMainMenuToTheLeadingEdge() throws {
        let source = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/UI/RootView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(source.contains(".overlay(alignment: .leading)"))
        XCTAssertTrue(source.contains("SideMenuRail()"))
        XCTAssertFalse(source.contains("HStack(alignment: .bottom, spacing: 6)"))
        XCTAssertTrue(source.contains("villageRailClearance"))
    }

    func testRendererRetargetsClonedSkeletalClipsAndKeepsSafetyRules() throws {
        let library = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/Render3D/Model3DLibrary.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(library.contains("uniquifyClonedRig"))
        XCTAssertTrue(library.contains("SkeletalAnimationBinding.retargetKeyPath"))
        XCTAssertTrue(library.contains("usesSceneTimeBase = false"))
        XCTAssertTrue(library.contains("player.play()"))
        XCTAssertFalse(library.contains("import GLTFKit2"))

        let loader = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/Render3D/GLTFModelLoader.m"),
            encoding: .utf8
        )
        XCTAssertTrue(loader.contains("#import <GLTFKit2/GLTFKit2.h>"))
        XCTAssertTrue(loader.contains("/"))

        for name in ["World3D.swift", "Castle3DScene.swift", "Battle3DScene.swift", "Scout3DScene.swift"] {
            let source = try String(
                contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/Render3D/\(name)"),
                encoding: .utf8
            )
            XCTAssertFalse(source.contains("SCNShaderModifier"))
            XCTAssertFalse(source.contains("hitTest("))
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

    private func animationNames(in url: URL) throws -> Set<String> {
        let json = try glbJSON(url)
        let animations = json["animations"] as? [[String: Any]] ?? []
        return Set(animations.compactMap { $0["name"] as? String })
    }

    private func animationBones(in url: URL, clip: String) throws -> Set<String> {
        let json = try glbJSON(url)
        let nodes = json["nodes"] as? [[String: Any]] ?? []
        let animations = json["animations"] as? [[String: Any]] ?? []
        guard let animation = animations.first(where: { ($0["name"] as? String) == clip }) else {
            XCTFail("missing clip \(clip) in \(url.lastPathComponent)")
            return []
        }
        var bones = Set<String>()
        for channel in animation["channels"] as? [[String: Any]] ?? [] {
            let target = channel["target"] as? [String: Any]
            guard let index = target?["node"] as? Int, nodes.indices.contains(index) else { continue }
            if let name = nodes[index]["name"] as? String {
                bones.insert(name)
            }
        }
        return bones
    }

    private func characterJoints(in url: URL) throws -> Set<String> {
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        let nodes = json["nodes"] as? [[String: Any]] ?? []
        let skins = json["skins"] as? [[String: Any]] ?? []
        let joints = skins.first?["joints"] as? [Int] ?? []
        return Set(joints.compactMap { index in
            guard nodes.indices.contains(index) else { return nil }
            return nodes[index]["name"] as? String
        })
    }

    private func glbJSON(_ url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        XCTAssertGreaterThan(data.count, 20, "GLB too small: \(url.lastPathComponent)")
        let magic = String(data: data.subdata(in: 0..<4), encoding: .ascii)
        XCTAssertEqual(magic, "glTF")
        var offset = 12
        while offset + 8 <= data.count {
            let chunkLength = UInt32(data[offset])
                | UInt32(data[offset + 1]) << 8
                | UInt32(data[offset + 2]) << 16
                | UInt32(data[offset + 3]) << 24
            let chunkType = String(data: data.subdata(in: (offset + 4)..<(offset + 8)), encoding: .ascii)
            offset += 8
            let end = offset + Int(chunkLength)
            guard end <= data.count else { break }
            if chunkType == "JSON" {
                let jsonData = data.subdata(in: offset..<end)
                return try JSONSerialization.jsonObject(with: jsonData) as? [String: Any] ?? [:]
            }
            offset = end
        }
        XCTFail("No JSON chunk in \(url.lastPathComponent)")
        return [:]
    }
}
