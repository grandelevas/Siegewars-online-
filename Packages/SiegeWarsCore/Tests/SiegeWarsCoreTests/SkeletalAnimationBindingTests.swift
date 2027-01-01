import XCTest
@testable import SiegeWarsCore

final class SkeletalAnimationBindingTests: XCTestCase {
    func testGLTFKitKeyPathsParseToLocalBoneTracks() {
        XCTAssertEqual(
            SkeletalAnimationBinding.parseTrack(keyPath: "/pelvis.orientation"),
            SkeletalAnimationBinding.Track(boneName: "pelvis", property: "orientation")
        )
        XCTAssertEqual(
            SkeletalAnimationBinding.parseTrack(keyPath: "/upperarm_l.position"),
            SkeletalAnimationBinding.Track(boneName: "upperarm_l", property: "position")
        )
        XCTAssertEqual(
            SkeletalAnimationBinding.parseTrack(keyPath: "/thigh_r.scale"),
            SkeletalAnimationBinding.Track(boneName: "thigh_r", property: "scale")
        )
        XCTAssertEqual(
            SkeletalAnimationBinding.parseTrack(keyPath: "orientation", fallbackBoneName: "pelvis"),
            SkeletalAnimationBinding.Track(boneName: "pelvis", property: "orientation")
        )
        XCTAssertEqual(SkeletalAnimationBinding.sceneKitProperty(forGLTFChannel: "rotation"), "orientation")
        XCTAssertEqual(SkeletalAnimationBinding.sceneKitProperty(forGLTFChannel: "translation"), "position")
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
            XCTAssertTrue(
                SkeletalAnimationBinding.tracksBind(targets: maleBones, joints: joints),
                "\(name) is missing Walk bones \(maleBones.subtracting(joints))"
            )
            XCTAssertTrue(joints.contains("root"))
        }

        let femaleJoints = try characterJoints(in: models.appendingPathComponent("villager_female.gltf"))
        XCTAssertTrue(SkeletalAnimationBinding.tracksBind(targets: femaleBones, joints: femaleJoints))
        XCTAssertEqual(maleBones, femaleBones)
    }

    func testWalkAndIdleClipsDriveUpperArmsAwayFromBindPose() throws {
        let models = repoRoot().appendingPathComponent("SiegeWarsOnline/Resources/Models3D/characters")
        let bind = try characterRestRotation(in: models.appendingPathComponent("villager_male.gltf"), bone: "upperarm_l")
        for clip in ["Idle", "Walk", "Carry"] {
            let animated = try firstRotation(in: models.appendingPathComponent("anims_male.glb"), clip: clip, bone: "upperarm_l")
            XCTAssertGreaterThan(
                quaternionAngleDegrees(bind, animated),
                40,
                "\(clip) must pull upperarm_l out of the bind-pose T-pose"
            )
        }
        let channels = try animationChannels(in: models.appendingPathComponent("anims_male.glb"), clip: "Walk")
        XCTAssertTrue(channels.contains(where: { $0.bone == "pelvis" && $0.path == "translation" }))
        XCTAssertTrue(channels.contains(where: { $0.bone == "upperarm_l" && $0.path == "rotation" }))
        XCTAssertTrue(channels.contains(where: { $0.bone == "thigh_l" && $0.path == "rotation" }))
        for channel in channels {
            XCTAssertNotNil(SkeletalAnimationBinding.sceneKitProperty(forGLTFChannel: channel.path))
        }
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

    func testHUDClockShowsASingleTimeAndVillageDay() throws {
        let hud = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/UI/RootView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(hud.contains("DayNightCycle.clockText(gameTime: state.gameTime)"))
        XCTAssertTrue(hud.contains("DayNightCycle.villageDayText(ageSeconds: state.villageAgeSeconds)"))
        XCTAssertFalse(hud.contains("DayNightCycle.villageAgeText(ageSeconds: state.villageAgeSeconds)"))
        XCTAssertEqual(DayNightCycle.villageDayText(ageSeconds: 63 * DayNightCycle.cycleSeconds), "Dzień 64")
        XCTAssertEqual(DayNightCycle.villageDayText(ageSeconds: 0), "Dzień 1")
        XCTAssertFalse(DayNightCycle.villageDayText(ageSeconds: 3600).contains(":"))
    }

    func testRendererBindsClonedBonesDirectlyAndKeepsSafetyRules() throws {
        let library = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/Render3D/Model3DLibrary.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(library.contains("bone.addAnimationPlayer(player, forKey: named)"))
        XCTAssertTrue(library.contains("copied.keyPath = parsed.property"))
        XCTAssertTrue(library.contains("SkeletalAnimationBinding.parseTrack"))
        XCTAssertTrue(library.contains("usesSceneTimeBase = false"))
        XCTAssertTrue(library.contains("player.play()"))
        XCTAssertTrue(library.contains("applyHumanArmFallback"))
        XCTAssertFalse(library.contains("uniquifyClonedRig"))
        XCTAssertFalse(library.contains("import GLTFKit2"))

        let world = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/Render3D/World3D.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(world.contains("cloneSkinned"))
        XCTAssertTrue(world.contains("SCNSkinner("))
        XCTAssertTrue(world.contains("clonedBone"))
        XCTAssertTrue(world.contains("skinnerBonesBelong"))
        XCTAssertTrue(world.contains("baseGeometryBindTransform"))
        XCTAssertTrue(world.contains("AnimalArmature"))

        let loader = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/Render3D/GLTFModelLoader.m"),
            encoding: .utf8
        )
        XCTAssertTrue(loader.contains("#import <GLTFKit2/GLTFKit2.h>"))

        let runtime = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/Render3D/Scene3DRuntime.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(runtime.contains("view.isPlaying = true"))

        for name in ["World3D.swift", "Castle3DScene.swift", "Battle3DScene.swift", "Scout3DScene.swift", "WallMesh3D.swift"] {
            let source = try String(
                contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/Render3D/\(name)"),
                encoding: .utf8
            )
            XCTAssertFalse(source.contains("SCNShaderModifier"))
            XCTAssertFalse(source.contains("hitTest("))
        }

        let project = try String(
            contentsOf: repoRoot().appendingPathComponent("project.yml"),
            encoding: .utf8
        )
        XCTAssertTrue(project.contains("MARKETING_VERSION: \"2.0.21\""))

        let village = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/Render3D/Castle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(village.contains("VillageLife.donkeyYawOffset"))
        XCTAssertTrue(village.contains("CarriedGood3D.attach"))
        XCTAssertTrue(village.contains("VillageLife.animationLOD"))
        XCTAssertTrue(village.contains("node.castsShadow = false"))
        XCTAssertTrue(village.contains("sleepBillboard()"))
        XCTAssertTrue(village.contains("BuildingMapStatus.showsSleepBadge"))
        XCTAssertFalse(village.contains("if night, building.phase == .active || building.isQueuedConstruction"))
        XCTAssertTrue(village.contains("missingResourceBillboard()"))
        XCTAssertFalse(village.contains("Brak surowca"))
        XCTAssertFalse(village.contains("hitTest("))

        let markers = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/Render3D/GroundMarkers3D.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(markers.contains("readsFromDepthBuffer = false"))
        XCTAssertTrue(markers.contains("writesToDepthBuffer = false"))
        XCTAssertTrue(markers.contains("renderingOrder = 100"))
        XCTAssertTrue(markers.contains("missingResourceBillboard"))
        XCTAssertTrue(markers.contains("sleepCloudBillboard"))
        XCTAssertTrue(markers.contains("sleepCloudImage"))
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
        Set(try animationChannels(in: url, clip: clip).map(\.bone))
    }

    private func animationChannels(in url: URL, clip: String) throws -> [(bone: String, path: String)] {
        let json = try glbJSON(url)
        let nodes = json["nodes"] as? [[String: Any]] ?? []
        let animations = json["animations"] as? [[String: Any]] ?? []
        guard let animation = animations.first(where: { ($0["name"] as? String) == clip }) else {
            XCTFail("missing clip \(clip) in \(url.lastPathComponent)")
            return []
        }
        var channels: [(bone: String, path: String)] = []
        for channel in animation["channels"] as? [[String: Any]] ?? [] {
            let target = channel["target"] as? [String: Any]
            guard let index = target?["node"] as? Int, nodes.indices.contains(index) else { continue }
            guard let name = nodes[index]["name"] as? String, let path = target?["path"] as? String else { continue }
            channels.append((name, path))
        }
        return channels
    }

    private func characterJoints(in url: URL) throws -> Set<String> {
        let json = try gltfJSON(url)
        let nodes = json["nodes"] as? [[String: Any]] ?? []
        let skins = json["skins"] as? [[String: Any]] ?? []
        let joints = skins.first?["joints"] as? [Int] ?? []
        return Set(joints.compactMap { index in
            guard nodes.indices.contains(index) else { return nil }
            return nodes[index]["name"] as? String
        })
    }

    private func characterRestRotation(in url: URL, bone: String) throws -> [Double] {
        let json = try gltfJSON(url)
        let nodes = json["nodes"] as? [[String: Any]] ?? []
        let node = try XCTUnwrap(nodes.first(where: { ($0["name"] as? String) == bone }))
        return doubleArray(node["rotation"]) ?? [0, 0, 0, 1]
    }

    private func firstRotation(in url: URL, clip: String, bone: String) throws -> [Double] {
        let payload = try glbPayload(url)
        let json = payload.json
        let nodes = json["nodes"] as? [[String: Any]] ?? []
        let animations = json["animations"] as? [[String: Any]] ?? []
        let animation = try XCTUnwrap(animations.first(where: { ($0["name"] as? String) == clip }))
        for channel in animation["channels"] as? [[String: Any]] ?? [] {
            let target = channel["target"] as? [String: Any]
            guard let index = target?["node"] as? Int, nodes.indices.contains(index) else { continue }
            guard (nodes[index]["name"] as? String) == bone, (target?["path"] as? String) == "rotation" else { continue }
            let samplerIndex = try XCTUnwrap(channel["sampler"] as? Int)
            let samplers = animation["samplers"] as? [[String: Any]] ?? []
            let output = try XCTUnwrap(samplers[samplerIndex]["output"] as? Int)
            let values = try readVec4Accessor(json: json, blob: payload.bin, index: output)
            return try XCTUnwrap(values.first)
        }
        XCTFail("missing \(clip) rotation for \(bone)")
        return [0, 0, 0, 1]
    }

    private func quaternionAngleDegrees(_ a: [Double], _ b: [Double]) -> Double {
        let dot = abs(zip(a, b).reduce(0) { $0 + $1.0 * $1.1 })
        let clamped = min(1, max(-1, dot))
        return 2 * acos(clamped) * 180 / .pi
    }

    private func gltfJSON(_ url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    private func glbJSON(_ url: URL) throws -> [String: Any] {
        try glbPayload(url).json
    }

    private func glbPayload(_ url: URL) throws -> (json: [String: Any], bin: Data) {
        let data = try Data(contentsOf: url)
        XCTAssertGreaterThan(data.count, 20, "GLB too small: \(url.lastPathComponent)")
        let magic = String(data: data.subdata(in: 0..<4), encoding: .ascii)
        XCTAssertEqual(magic, "glTF")
        var offset = 12
        var json: [String: Any] = [:]
        var bin = Data()
        while offset + 8 <= data.count {
            let chunkLength = UInt32(data[offset])
                | UInt32(data[offset + 1]) << 8
                | UInt32(data[offset + 2]) << 16
                | UInt32(data[offset + 3]) << 24
            let chunkType = data.subdata(in: (offset + 4)..<(offset + 8))
            offset += 8
            let end = offset + Int(chunkLength)
            guard end <= data.count else { break }
            let chunk = data.subdata(in: offset..<end)
            if chunkType == Data("JSON".utf8) {
                json = try JSONSerialization.jsonObject(with: chunk) as? [String: Any] ?? [:]
            } else if chunkType.starts(with: Data("BIN".utf8)) {
                bin = chunk
            }
            offset = end
        }
        XCTAssertFalse(json.isEmpty, "No JSON chunk in \(url.lastPathComponent)")
        return (json, bin)
    }

    private func readVec4Accessor(json: [String: Any], blob: Data, index: Int) throws -> [[Double]] {
        let accessors = json["accessors"] as? [[String: Any]] ?? []
        let views = json["bufferViews"] as? [[String: Any]] ?? []
        let accessor = accessors[index]
        let viewIndex = try XCTUnwrap(accessor["bufferView"] as? Int)
        let view = views[viewIndex]
        let count = try XCTUnwrap(intValue(accessor["count"]))
        let componentType = try XCTUnwrap(intValue(accessor["componentType"]))
        XCTAssertEqual(componentType, 5126)
        XCTAssertEqual(accessor["type"] as? String, "VEC4")
        let viewOffset = intValue(view["byteOffset"]) ?? 0
        let accessorOffset = intValue(accessor["byteOffset"]) ?? 0
        let start = viewOffset + accessorOffset
        var values: [[Double]] = []
        for i in 0..<count {
            let offset = start + i * 16
            var quat: [Double] = []
            for component in 0..<4 {
                let byte = offset + component * 4
                let bits = UInt32(blob[byte])
                    | UInt32(blob[byte + 1]) << 8
                    | UInt32(blob[byte + 2]) << 16
                    | UInt32(blob[byte + 3]) << 24
                quat.append(Double(Float(bitPattern: bits)))
            }
            values.append(quat)
        }
        return values
    }

    private func intValue(_ any: Any?) -> Int? {
        if let value = any as? Int { return value }
        if let value = any as? NSNumber { return value.intValue }
        return nil
    }

    private func doubleArray(_ any: Any?) -> [Double]? {
        if let values = any as? [Double] { return values }
        if let values = any as? [NSNumber] { return values.map(\.doubleValue) }
        if let values = any as? [Any] {
            let mapped = values.compactMap { item -> Double? in
                if let number = item as? NSNumber { return number.doubleValue }
                return item as? Double
            }
            return mapped.count == values.count ? mapped : nil
        }
        return nil
    }
}
