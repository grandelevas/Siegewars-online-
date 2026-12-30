import XCTest
@testable import SiegeWarsCore

final class MapPickingTests: XCTestCase {
    func testScreenCenterRayLooksAtCameraFocus() {
        let pose = Camera3DMath.startingPose(focusX: 150, focusZ: 150)
        let focusY = 1.4
        let ray = Camera3DMath.screenRay(
            viewX: 422,
            viewY: 196.5,
            viewWidth: 844,
            viewHeight: 393,
            pose: pose,
            focusY: focusY
        )
        XCTAssertNotNil(ray)
        let forward = Camera3DMath.cameraForward(pose: pose, focusY: focusY)
        XCTAssertEqual(ray?.direction.x ?? .nan, forward.x, accuracy: 1e-9)
        XCTAssertEqual(ray?.direction.y ?? .nan, forward.y, accuracy: 1e-9)
        XCTAssertEqual(ray?.direction.z ?? .nan, forward.z, accuracy: 1e-9)
        XCTAssertLessThan(ray?.direction.y ?? 0, 0)
    }

    func testScreenRayAndPickingStayFiniteForNaNInputs() {
        let pose = Camera3DMath.Pose(
            focusX: .nan,
            focusZ: .infinity,
            distance: .nan,
            yaw: .nan,
            pitchDegrees: .infinity
        )
        let ray = Camera3DMath.screenRay(
            viewX: .nan,
            viewY: .infinity,
            viewWidth: 0,
            viewHeight: .nan,
            pose: pose,
            focusY: .nan
        )
        XCTAssertNil(ray)

        let engine = GameEngine()
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        let field = Heightfield3D.Field(map: engine.state.map)
        let hit = MapPicking.pickVillage(
            viewX: .nan,
            viewY: .nan,
            viewWidth: 844,
            viewHeight: 393,
            pose: Camera3DMath.startingPose(focusX: 150, focusZ: 150),
            focusY: .nan,
            state: engine.state,
            field: field
        )
        if let hit {
            XCTAssertTrue(hit.world.x.isFinite && hit.world.y.isFinite && hit.world.z.isFinite)
            XCTAssertTrue(hit.distance.isFinite)
            XCTAssertTrue(engine.state.map.inBounds(hit.tile))
        }
    }

    func testCenterTapSelectsCastleWithoutSceneKitHitTesting() {
        let engine = GameEngine()
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        guard let castle = engine.state.buildings.first(where: { $0.kind == .castle }) else {
            return XCTFail("castle missing")
        }
        XCTAssertEqual(engine.state.building(at: castle.center)?.id, castle.id)

        let field = Heightfield3D.Field(map: engine.state.map)
        let focusX = Heightfield3D.worldX(gridX: Double(castle.center.x) + 0.5)
        let focusZ = Heightfield3D.worldZ(gridY: Double(castle.center.y) + 0.5)
        let focusY = Camera3DMath.safeLookAtY(
            field.height(gridX: Double(castle.center.x) + 0.5, gridY: Double(castle.center.y) + 0.5)
        )
        let pose = Camera3DMath.startingPose(focusX: focusX, focusZ: focusZ)
        let hit = MapPicking.pickVillage(
            viewX: 422,
            viewY: 196.5,
            viewWidth: 844,
            viewHeight: 393,
            pose: pose,
            focusY: focusY,
            state: engine.state,
            field: field
        )
        XCTAssertEqual(hit?.buildingID, castle.id)
        XCTAssertEqual(hit?.tile, castle.center)
        XCTAssertEqual(engine.state.building(at: hit?.tile ?? GridPoint(-1, -1))?.id, castle.id)
    }

    func testRoofRayHitsCastleVolumeBeforeTerrainBehindIt() {
        let engine = GameEngine()
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        guard let castle = engine.state.buildings.first(where: { $0.kind == .castle }) else {
            return XCTFail("castle missing")
        }
        let field = Heightfield3D.Field(map: engine.state.map)
        let volume = MapPicking.buildingVolume(
            origin: castle.origin,
            size: castle.footprint,
            kind: castle.kind,
            field: field
        )
        let origin = Camera3DMath.WorldPoint(
            x: (volume.min.x + volume.max.x) * 0.5,
            y: volume.max.y + 12,
            z: volume.max.z + 18
        )
        let target = Camera3DMath.WorldPoint(
            x: (volume.min.x + volume.max.x) * 0.5,
            y: volume.max.y - 0.4,
            z: (volume.min.z + volume.max.z) * 0.5
        )
        let direction = Camera3DMath.WorldPoint(
            x: target.x - origin.x,
            y: target.y - origin.y,
            z: target.z - origin.z
        )
        let ray = Camera3DMath.Ray(origin: origin, direction: direction)
        let hit = MapPicking.pickVillage(ray: ray, state: engine.state, field: field)
        XCTAssertEqual(hit?.buildingID, castle.id)
        XCTAssertEqual(engine.state.building(at: hit?.tile ?? GridPoint(-1, -1))?.kind, .castle)
    }

    func testTerrainTapAwayFromBuildingsReturnsWalkableTile() {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        let field = Heightfield3D.Field(map: engine.state.map)
        var plains: GridPoint?
        for y in 8..<20 {
            for x in 8..<20 {
                let point = GridPoint(x, y)
                if engine.state.map.terrain(at: point) == .plains, engine.state.building(at: point) == nil {
                    plains = point
                    break
                }
            }
            if plains != nil { break }
        }
        guard let tile = plains else {
            return XCTFail("expected a plains tile away from the castle")
        }
        let focusX = Heightfield3D.worldX(gridX: Double(tile.x) + 0.5)
        let focusZ = Heightfield3D.worldZ(gridY: Double(tile.y) + 0.5)
        let focusY = Camera3DMath.safeLookAtY(field.height(gridX: Double(tile.x) + 0.5, gridY: Double(tile.y) + 0.5))
        let hit = MapPicking.pickTerrain(
            viewX: 422,
            viewY: 196.5,
            viewWidth: 844,
            viewHeight: 393,
            pose: Camera3DMath.startingPose(focusX: focusX, focusZ: focusZ),
            focusY: focusY,
            map: engine.state.map,
            field: field
        )
        XCTAssertEqual(hit?.tile, tile)
        XCTAssertNil(hit?.buildingID)
    }

    func testRendererTapPathDoesNotUseSceneKitHitTesting() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let runtime = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Scene3DRuntime.swift"),
            encoding: .utf8
        )
        XCTAssertFalse(runtime.contains("hitTest("))
        XCTAssertFalse(runtime.contains("boundingBoxOnly"))
        XCTAssertTrue(runtime.contains("MapPicking.pickVillage"))
        XCTAssertTrue(runtime.contains("DispatchQueue.main.async"))
        let castle = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Castle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(castle.contains("Scene3DHit.village"))
        XCTAssertFalse(castle.contains("hitTest("))
        let battle = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Battle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(battle.contains("Scene3DHit.battle"))
        XCTAssertFalse(battle.contains("hitTest("))
    }
}
