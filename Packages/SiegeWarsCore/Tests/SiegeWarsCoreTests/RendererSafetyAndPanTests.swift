import XCTest
@testable import SiegeWarsCore

final class RendererSafetyAndPanTests: XCTestCase {
    func testTerrainAndWaterBuildersHaveNoCustomShaderModifiers() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for name in ["Terrain3DBuilder.swift", "Water3DBuilder.swift"] {
            let url = repo.appendingPathComponent("SiegeWarsOnline/Render3D/\(name)")
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "missing \(url.path)")
            let source = try String(contentsOf: url, encoding: .utf8)
            XCTAssertFalse(source.contains("shaderModifiers"), "\(name) still assigns shaderModifiers")
            XCTAssertFalse(source.contains("SCNShaderModifier"), "\(name) still references SCNShaderModifier")
        }
    }

    func testPanDeltaPullsWorldWithTheFingerAtZeroYaw() {
        let pose = Camera3DMath.Pose(focusX: 150, focusZ: 150, distance: 40, yaw: 0, pitchDegrees: 45)
        let right = Camera3DMath.panFocus(pose: pose, viewDX: 20, viewDY: 0, viewHeight: 800)
        XCTAssertLessThan(right.focusX, pose.focusX, "drag right must move the camera left so the world follows the finger")
        XCTAssertEqual(right.focusZ, pose.focusZ, accuracy: 1e-9)

        let left = Camera3DMath.panFocus(pose: pose, viewDX: -20, viewDY: 0, viewHeight: 800)
        XCTAssertGreaterThan(left.focusX, pose.focusX)

        let down = Camera3DMath.panFocus(pose: pose, viewDX: 0, viewDY: 20, viewHeight: 800)
        XCTAssertLessThan(down.focusZ, pose.focusZ, "drag down must move the camera forward so the world follows the finger")
        XCTAssertEqual(down.focusX, pose.focusX, accuracy: 1e-9)

        let up = Camera3DMath.panFocus(pose: pose, viewDX: 0, viewDY: -20, viewHeight: 800)
        XCTAssertGreaterThan(up.focusZ, pose.focusZ)
    }

    func testPanDeltaFollowsCameraYaw() {
        let yaw = Double.pi / 2
        let right = Camera3DMath.groundRight(yaw: yaw)
        XCTAssertEqual(right.x, 0, accuracy: 1e-9)
        XCTAssertEqual(right.z, -1, accuracy: 1e-9)
        let forward = Camera3DMath.groundForward(yaw: yaw)
        XCTAssertEqual(forward.x, -1, accuracy: 1e-9)
        XCTAssertEqual(forward.z, 0, accuracy: 1e-9)

        let pose = Camera3DMath.Pose(focusX: 150, focusZ: 150, distance: 40, yaw: yaw, pitchDegrees: 45)
        let draggedRight = Camera3DMath.panDelta(
            viewDX: 24,
            viewDY: 0,
            yaw: yaw,
            distance: pose.distance,
            viewHeight: 800
        )
        XCTAssertEqual(draggedRight.x, 0, accuracy: 1e-9)
        XCTAssertGreaterThan(draggedRight.z, 0, "camera must move opposite screen-right after a 90° yaw")

        let draggedDown = Camera3DMath.panDelta(
            viewDX: 0,
            viewDY: 24,
            yaw: yaw,
            distance: pose.distance,
            viewHeight: 800
        )
        XCTAssertLessThan(draggedDown.x, 0)
        XCTAssertEqual(draggedDown.z, 0, accuracy: 1e-9)

        let moved = Camera3DMath.panFocus(pose: pose, viewDX: 24, viewDY: 18, viewHeight: 800)
        XCTAssertTrue(moved.focusX.isFinite)
        XCTAssertTrue(moved.focusZ.isFinite)
    }

    func testPanAndClampStayFiniteForNaNAndHugeLandscapeDrags() {
        let pose = Camera3DMath.Pose(
            focusX: .nan,
            focusZ: .infinity,
            distance: .nan,
            yaw: .nan,
            pitchDegrees: .infinity
        )
        let panned = Camera3DMath.panFocus(
            pose: pose,
            viewDX: .nan,
            viewDY: .infinity,
            viewHeight: 0
        )
        XCTAssertTrue(panned.focusX.isFinite)
        XCTAssertTrue(panned.focusZ.isFinite)

        var walked = Camera3DMath.startingPose(focusX: 150, focusZ: 150)
        for step in 0..<240 {
            walked = Camera3DMath.panFocus(
                pose: walked,
                viewDX: Double((step % 7) - 3) * 18,
                viewDY: Double((step % 5) - 2) * 14,
                viewHeight: 393
            )
            walked = Camera3DMath.clamp(walked, mapSize: 100)
            XCTAssertTrue(Camera3DMath.poseIsFinite(walked))
            let lookY = Camera3DMath.safeLookAtY(step % 2 == 0 ? -12 : 48)
            XCTAssertTrue(lookY.isFinite)
            let position = Camera3DMath.cameraWorldPosition(pose: walked, focusY: lookY)
            XCTAssertTrue(position.x.isFinite && position.y.isFinite && position.z.isFinite)
            let euler = Camera3DMath.cameraEuler(pose: walked)
            XCTAssertTrue(euler.pitch.isFinite && euler.yaw.isFinite)
            XCTAssertLessThan(euler.pitch, 0, "camera must keep looking down while panning")
        }

        let inertia = Camera3DMath.clampInertia(x: .nan, y: 80_000)
        XCTAssertTrue(inertia.x.isFinite && inertia.y.isFinite)
        XCTAssertLessThanOrEqual(hypot(inertia.x, inertia.y), Camera3DMath.maxInertiaSpeed + 1e-6)
    }

    func testRuntimeAppliesCameraWithoutLookAt() throws {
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
        XCTAssertTrue(runtime.contains("cameraEuler"))
        XCTAssertTrue(runtime.contains("SCNTransaction"))
        XCTAssertFalse(runtime.contains("look(at:"))
        XCTAssertFalse(runtime.contains("hitTest("))
        XCTAssertTrue(runtime.contains("MapPicking.pickVillage"))
        let lighting = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Lighting3DRig.swift"),
            encoding: .utf8
        )
        XCTAssertFalse(lighting.contains("look(at:"))
        let fog = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Fog3DOverlay.swift"),
            encoding: .utf8
        )
        XCTAssertFalse(fog.contains("shaderModifiers"))
        XCTAssertFalse(fog.contains("SCNShaderModifier"))
    }
}
