import XCTest
@testable import SiegeWarsCore

final class Heightfield3DTests: XCTestCase {
    func testManifestIncludesEveryBuildingKind() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let manifestURL = repo.appendingPathComponent("SiegeWarsOnline/Resources/Models3D/manifest.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: manifestURL.path), "missing \(manifestURL.path)")
        let data = try Data(contentsOf: manifestURL)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let assets = json?["assets"] as? [String: Any]
        XCTAssertNotNil(assets)
        for kind in BuildingKind.allCases {
            let key = "buildings/\(kind.rawValue)"
            XCTAssertNotNil(assets?[key], "manifest missing \(key)")
            let entry = assets?[key] as? [String: Any]
            XCTAssertEqual(entry?["file"] as? String, "buildings/\(kind.rawValue).gltf")
        }
        XCTAssertNotNil(assets?["buildings/construction"])
        XCTAssertEqual(BuildingKind.allCases.count, 31)
    }

    func testGeneratedHeightfieldKeepsWaterBelowZeroAndPassesBelowPeaks() {
        let map = MapGenerator.generate(seed: 21)
        var waterHeights: [Double] = []
        var peakHeights: [Double] = []
        var trailHeights: [Double] = []
        var plainsHeights: [Double] = []
        for y in 0..<map.size {
            for x in 0..<map.size {
                let point = GridPoint(x, y)
                let sample = Heightfield3D.tileSample(map: map, point: point)
                XCTAssertTrue(sample.height.isFinite)
                switch map.terrain(at: point) {
                case .water:
                    waterHeights.append(sample.height)
                case .mountains:
                    peakHeights.append(sample.height)
                case .mountainTrail:
                    trailHeights.append(sample.height)
                case .plains:
                    plainsHeights.append(sample.height)
                default:
                    break
                }
            }
        }
        XCTAssertFalse(waterHeights.isEmpty)
        XCTAssertFalse(peakHeights.isEmpty)
        XCTAssertFalse(trailHeights.isEmpty)
        XCTAssertTrue(waterHeights.allSatisfy { $0 < Heightfield3D.waterLevel })
        XCTAssertGreaterThan(peakHeights.min() ?? 0, (trailHeights.max() ?? 0) + 2)
        XCTAssertTrue(trailHeights.allSatisfy { $0 > 2 && $0 < 8 })
        XCTAssertTrue(plainsHeights.allSatisfy { $0 > 0.0 && $0 < 2.5 })
        let mid = Heightfield3D.sample(map: map, gridX: 50.4, gridY: 49.7)
        XCTAssertTrue(mid.height.isFinite)
        XCTAssertEqual(Heightfield3D.chunkCount(mapSize: 100), 7)
        XCTAssertEqual(Heightfield3D.metersPerTile, 3)
    }

    func testWorldMappingRoundTripsAndClampsTiles() {
        XCTAssertEqual(Heightfield3D.worldX(gridX: 10), 30, accuracy: 1e-9)
        XCTAssertEqual(Heightfield3D.gridY(worldZ: 12), 4, accuracy: 1e-9)
        let tile = Heightfield3D.tile(containingWorldX: -4, z: 999, mapSize: 100)
        XCTAssertEqual(tile, GridPoint(0, 99))
        XCTAssertEqual(Heightfield3D.worldSize(mapSize: 100), 300, accuracy: 1e-9)
    }

    func testCamera3DBoundsStayFiniteAndClamped() {
        let pose = Camera3DMath.Pose(
            focusX: .nan,
            focusZ: .infinity,
            distance: -4,
            yaw: .nan,
            pitchDegrees: 120
        )
        let clamped = Camera3DMath.clamp(pose, mapSize: 100)
        XCTAssertTrue(clamped.focusX.isFinite)
        XCTAssertTrue(clamped.focusZ.isFinite)
        XCTAssertEqual(clamped.distance, Camera3DMath.minDistance, accuracy: 1e-9)
        XCTAssertEqual(clamped.pitchDegrees, Camera3DMath.maxPitchDegrees, accuracy: 1e-9)
        XCTAssertEqual(Camera3DMath.zoomDistance(current: 40, pinchScale: 0), 40, accuracy: 1e-9)
        XCTAssertEqual(Camera3DMath.zoomDistance(current: 40, pinchScale: 100), Camera3DMath.minDistance, accuracy: 1e-9)
        XCTAssertEqual(Camera3DMath.fieldOfViewDegrees, 35, accuracy: 1e-9)
        XCTAssertEqual(Camera3DMath.defaultPitchDegrees, 45, accuracy: 1e-9)
        XCTAssertEqual(Camera3DMath.defaultDistance, 28, accuracy: 1e-9)

        let far = Camera3DMath.clampFocus(x: 9_000, z: -400, mapSize: 100)
        XCTAssertLessThanOrEqual(far.x, 308)
        XCTAssertGreaterThanOrEqual(far.z, -8)

        let panned = Camera3DMath.panFocus(
            pose: Camera3DMath.Pose(focusX: 150, focusZ: 150, distance: 40, yaw: 0, pitchDegrees: 45),
            viewDX: 20,
            viewDY: -10,
            viewHeight: 800
        )
        XCTAssertTrue(panned.focusX.isFinite)
        XCTAssertTrue(panned.focusZ.isFinite)
    }
}
