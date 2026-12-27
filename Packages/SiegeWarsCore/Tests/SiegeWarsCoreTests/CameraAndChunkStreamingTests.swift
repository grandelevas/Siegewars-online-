import XCTest
@testable import SiegeWarsCore

final class CameraAndChunkStreamingTests: XCTestCase {
    func testClampCentersWhenViewportIsLargerThanMap() {
        let clamped = CameraMath.clampCameraPosition(
            x: 12_000,
            y: -9_000,
            cameraScale: 24,
            viewWidth: 393,
            viewHeight: 852,
            mapSize: 100,
            tileWidth: 80,
            tileHeight: 40
        )
        let bounds = CameraMath.mapIsoBounds(mapSize: 100, tileWidth: 80, tileHeight: 40)
        XCTAssertEqual(clamped.x, bounds.midX, accuracy: 1e-9)
        XCTAssertEqual(clamped.y, bounds.midY, accuracy: 1e-9)
        XCTAssertTrue(clamped.x.isFinite)
        XCTAssertTrue(clamped.y.isFinite)
    }

    func testClampNeverProducesNaNOrInvertedBounds() {
        let samples: [(Double, Double, Double, Double, Double)] = [
            (.nan, .nan, .nan, .nan, .nan),
            (.infinity, -.infinity, 0, 393, 852),
            (0, 0, -1, 0, 0),
            (50, -50, 2.6, 393, 852),
            (0, -2000, 0.15, 393, 852)
        ]
        for (x, y, scale, width, height) in samples {
            let clamped = CameraMath.clampCameraPosition(
                x: x,
                y: y,
                cameraScale: scale,
                viewWidth: width,
                viewHeight: height,
                mapSize: 100,
                tileWidth: 80,
                tileHeight: 40
            )
            XCTAssertTrue(clamped.x.isFinite, "x was \(clamped.x)")
            XCTAssertTrue(clamped.y.isFinite, "y was \(clamped.y)")
        }

        let zoomed = CameraMath.zoomScale(current: 0.5, pinchScale: 0, min: 0.15, max: 2.6)
        XCTAssertEqual(zoomed, 0.5, accuracy: 1e-9)
        XCTAssertTrue(CameraMath.zoomScale(current: .nan, pinchScale: .nan, min: 0.15, max: 2.6).isFinite)
        XCTAssertEqual(CameraMath.zoomScale(current: 0.5, pinchScale: 100, min: 0.15, max: 2.6), 0.15, accuracy: 1e-9)
        XCTAssertEqual(CameraMath.zoomScale(current: 0.5, pinchScale: 0.05, min: 0.15, max: 2.6), 2.6, accuracy: 1e-9)
    }

    func testClampKeepsCameraInsidePaddedMapWhenZoomedIn() {
        let bounds = CameraMath.mapIsoBounds(mapSize: 100, tileWidth: 80, tileHeight: 40)
        let clamped = CameraMath.clampCameraPosition(
            x: bounds.maxX + 5_000,
            y: bounds.minY - 5_000,
            cameraScale: 0.5,
            viewWidth: 393,
            viewHeight: 852,
            mapSize: 100,
            tileWidth: 80,
            tileHeight: 40
        )
        XCTAssertLessThanOrEqual(clamped.x, bounds.maxX + 393 * 0.08 * 0.5 + 1e-6)
        XCTAssertGreaterThanOrEqual(clamped.y, bounds.minY - 852 * 0.08 * 0.5 - 1e-6)
        XCTAssertGreaterThanOrEqual(clamped.x, bounds.minX)
        XCTAssertLessThanOrEqual(clamped.y, bounds.maxY)
    }

    func testPanDeltaUsesCapturedScaleAndFlipsUIKitY() {
        let delta = CameraMath.cameraDelta(fromViewTranslation: 10, ty: 20, cameraScale: 0.5)
        XCTAssertEqual(delta.x, -5, accuracy: 1e-9)
        XCTAssertEqual(delta.y, 10, accuracy: 1e-9)
        let safe = CameraMath.cameraDelta(fromViewTranslation: .nan, ty: .infinity, cameraScale: .nan)
        XCTAssertTrue(safe.x.isFinite)
        XCTAssertTrue(safe.y.isFinite)
    }

    func testHighResStreamingBudgetStaysCappedAtMaxZoomOut() {
        XCTAssertEqual(TerrainChunks.chunkCount(mapSize: 100), 13)
        XCTAssertEqual(TerrainChunks.totalChunkCount(mapSize: 100), 169)
        XCTAssertFalse(TerrainChunks.shouldBakeHighResDetail(cameraScale: 2.6))
        XCTAssertFalse(TerrainChunks.shouldBakeHighResDetail(cameraScale: 0.86))
        XCTAssertTrue(TerrainChunks.shouldBakeHighResDetail(cameraScale: 0.50))
        XCTAssertTrue(TerrainChunks.shouldBakeHighResDetail(cameraScale: 0.85))

        let visible = TerrainChunks.visibleChunkKeys(
            cameraX: 0,
            cameraY: -2000,
            viewWidth: 393,
            viewHeight: 852,
            cameraScale: 2.6,
            mapSize: 100,
            tileWidth: 80,
            tileHeight: 40
        )
        XCTAssertGreaterThan(visible.count, TerrainChunks.maxResidentHighResChunks)

        let budget = TerrainChunks.highResResidentBudget(
            cameraScale: 2.6,
            visibleCount: visible.count
        )
        XCTAssertEqual(budget, 0)

        let zoomedInVisible = TerrainChunks.visibleChunkKeys(
            cameraX: 0,
            cameraY: -2000,
            viewWidth: 393,
            viewHeight: 852,
            cameraScale: 0.5,
            mapSize: 100,
            tileWidth: 80,
            tileHeight: 40
        )
        let lru = TerrainChunks.lruResidentKeys(
            visible: visible,
            previousLRU: [],
            cap: TerrainChunks.maxResidentHighResChunks
        )
        XCTAssertLessThanOrEqual(lru.count, TerrainChunks.maxResidentHighResChunks)
        XCTAssertEqual(lru.count, TerrainChunks.maxResidentHighResChunks)

        var resident = TerrainChunks.lruResidentKeys(
            visible: zoomedInVisible,
            previousLRU: lru,
            cap: TerrainChunks.maxResidentHighResChunks
        )
        XCTAssertLessThanOrEqual(resident.count, TerrainChunks.maxResidentHighResChunks)
        resident = TerrainChunks.lruResidentKeys(
            visible: visible,
            previousLRU: resident,
            cap: TerrainChunks.maxResidentHighResChunks
        )
        XCTAssertLessThanOrEqual(resident.count, TerrainChunks.maxResidentHighResChunks)
        XCTAssertLessThanOrEqual(
            TerrainChunks.highResResidentBudget(cameraScale: 0.5, visibleCount: 200),
            TerrainChunks.maxResidentHighResChunks
        )
        XCTAssertTrue(TerrainChunks.dimensionsAreMetalSafe)
        XCTAssertEqual(TerrainChunks.maxUploadsPerFrame, 2)
    }
}
