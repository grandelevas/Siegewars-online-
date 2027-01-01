import XCTest
@testable import SiegeWarsCore

final class CameraVisibilityTests: XCTestCase {
    func testStartingCameraRayLooksDownAndHitsCastleGround() {
        let map = MapGenerator.generate(seed: 21)
        let gridX = 50.5
        let gridY = 50.5
        let castleX = Heightfield3D.worldX(gridX: gridX)
        let castleZ = Heightfield3D.worldZ(gridY: gridY)
        let castleY = Heightfield3D.height(map: map, gridX: gridX, gridY: gridY)
        let pose = Camera3DMath.startingPose(focusX: castleX, focusZ: castleZ)

        let position = Camera3DMath.cameraWorldPosition(pose: pose, focusY: castleY)
        XCTAssertGreaterThan(position.y, castleY, "camera must sit above the castle ground")
        XCTAssertGreaterThan(position.y, 0)

        let forward = Camera3DMath.cameraForward(pose: pose, focusY: castleY)
        XCTAssertLessThan(forward.y, 0, "camera forward must tilt down toward the terrain, not up into the sky")

        let hit = Camera3DMath.groundHit(position: position, forward: forward, groundY: castleY)
        XCTAssertNotNil(hit)
        XCTAssertEqual(hit?.x ?? .nan, castleX, accuracy: 1e-6)
        XCTAssertEqual(hit?.z ?? .nan, castleZ, accuracy: 1e-6)
        XCTAssertEqual(hit?.y ?? .nan, castleY, accuracy: 1e-9)
    }

    func testFogStartsBeyondMaximumCameraDistance() {
        XCTAssertGreaterThan(
            Camera3DMath.fogStartDistance,
            Camera3DMath.maxDistance,
            "fog closer than max camera distance can paint the whole viewport sky-blue"
        )
        XCTAssertGreaterThan(Camera3DMath.fogEndDistance, Camera3DMath.fogStartDistance)
        XCTAssertGreaterThan(Camera3DMath.cameraZFar, Camera3DMath.fogEndDistance)
        XCTAssertEqual(Camera3DMath.cameraZNear, 0.8, accuracy: 1e-9)
        XCTAssertEqual(Camera3DMath.cameraZFar, 2200, accuracy: 1e-9)
        XCTAssertGreaterThan(Camera3DMath.defaultDistance, 70)
        XCTAssertGreaterThan(Camera3DMath.maxDistance, 300)
    }

    func testGroundPointInViewCoversCastleFocusAndRejectsFarTiles() {
        let pose = Camera3DMath.startingPose(focusX: 150, focusZ: 150)
        XCTAssertTrue(
            Camera3DMath.groundPointInView(
                worldX: 150,
                worldZ: 150,
                pose: pose,
                viewWidth: 844,
                viewHeight: 390,
                groundY: 2,
                paddingMeters: 8
            )
        )
        XCTAssertFalse(
            Camera3DMath.groundPointInView(
                worldX: 150,
                worldZ: 900,
                pose: pose,
                viewWidth: 844,
                viewHeight: 390,
                groundY: 2,
                paddingMeters: 8
            )
        )
    }

    func testTerrainTextureMemoryStaysUnderBudget() {
        XCTAssertEqual(Camera3DMath.terrainTextureSize, 2048)
        XCTAssertEqual(Camera3DMath.terrainTextureBytes, 2048 * 2048 * 4)
        XCTAssertLessThan(Camera3DMath.terrainTextureBytes, Camera3DMath.terrainTextureBudgetBytes)
        XCTAssertLessThan(Camera3DMath.terrainTextureBytes, 24 * 1024 * 1024)
    }

    func testPrecomputedHeightfieldMatchesLiveSamples() {
        let map = MapGenerator.generate(seed: 21)
        let field = Heightfield3D.Field(map: map)
        let live = Heightfield3D.sample(map: map, gridX: 50.4, gridY: 49.7)
        let cached = field.sample(gridX: 50.4, gridY: 49.7)
        XCTAssertEqual(cached.height, live.height, accuracy: 1e-9)
        XCTAssertEqual(cached.grass, live.grass, accuracy: 1e-9)
        XCTAssertEqual(cached.rock, live.rock, accuracy: 1e-9)
        XCTAssertEqual(
            field.cornerSample(x: 12, y: 18).height,
            Heightfield3D.cornerSample(map: map, x: 12, y: 18).height,
            accuracy: 1e-9
        )
    }

    func testRendererSourcesKeepSafeStartupBudget() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let terrain = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Terrain3DBuilder.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(terrain.contains("Heightfield3D.Field"))
        XCTAssertTrue(terrain.contains("Camera3DMath.terrainTextureSize"))
        XCTAssertTrue(terrain.contains("DispatchQueue.main.async"))
        XCTAssertFalse(terrain.contains("chunkTextureSize = 512"))
        XCTAssertTrue(terrain.contains("terrain_meadow"))
        XCTAssertTrue(terrain.contains("PathPaint"))
        XCTAssertTrue(terrain.contains("stampCapsule"))
        XCTAssertTrue(terrain.contains("pathOverlay-"))
        XCTAssertTrue(terrain.contains("writesToDepthBuffer = false"))
        XCTAssertTrue(terrain.contains("wrapS = .repeat"))
        XCTAssertTrue(terrain.contains("Punch overlay holes over water"))
        XCTAssertTrue(terrain.contains("sample.waterDepth"))
        XCTAssertFalse(terrain.contains("SCNPlane"))
        XCTAssertFalse(terrain.contains("SCNShaderModifier"))
        XCTAssertFalse(terrain.contains("node.name?.hasPrefix(\"terrainChunk-\")"))

        let water = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Water3DBuilder.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(water.contains("node.renderingOrder = 12"))
        XCTAssertTrue(water.contains("Heightfield3D.waterLevel") || water.contains("waterDepth"))
        XCTAssertFalse(water.contains("SCNShaderModifier"))

        let battle = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Battle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(battle.contains("Water3DBuilder.build"))
        XCTAssertTrue(battle.contains("Terrain3DBuilder.build"))

        let castleScene = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Castle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(castleScene.contains("terrainRoot.addChildNode(terrain)"))
        XCTAssertFalse(castleScene.contains("terrain.childNodes.forEach { terrainRoot.addChildNode($0) }"))

        let lighting = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Lighting3DRig.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(lighting.contains("Camera3DMath.fogStartDistance"))
        XCTAssertTrue(lighting.contains("Camera3DMath.cameraZNear"))
        XCTAssertTrue(lighting.contains("Camera3DMath.cameraZFar"))

        let runtime = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Scene3DRuntime.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(runtime.contains("camera3D"))
        XCTAssertTrue(runtime.contains("cameraEuler"))
        XCTAssertTrue(runtime.contains("SCNTransaction"))
        XCTAssertFalse(runtime.contains("look(at:"))
        XCTAssertFalse(lighting.contains("look(at:"))
    }
}
