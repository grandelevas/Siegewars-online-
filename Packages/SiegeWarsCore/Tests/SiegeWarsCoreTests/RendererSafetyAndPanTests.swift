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
}
