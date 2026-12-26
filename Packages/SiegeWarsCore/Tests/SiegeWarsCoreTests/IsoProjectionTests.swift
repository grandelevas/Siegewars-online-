import XCTest
@testable import SiegeWarsCore

final class IsoProjectionTests: XCTestCase {
    func testGridToIsoAndBackRoundTrip() {
        let samples: [(Double, Double)] = [
            (0, 0), (0.5, 0.5), (3, 7), (12.25, 4.75), (99, 99), (50, 12)
        ]
        for (x, y) in samples {
            let iso = IsoProjection.gridToIso(x: x, y: y)
            let grid = IsoProjection.isoToGrid(x: iso.x, y: iso.y)
            XCTAssertEqual(grid.x, x, accuracy: 1e-9)
            XCTAssertEqual(grid.y, y, accuracy: 1e-9)
        }
    }

    func testTileCenterMapsBackToSameTile() {
        for y in [0, 1, 8, 33, 99] {
            for x in [0, 2, 17, 50, 99] {
                let iso = IsoProjection.tileCenterIso(x: x, y: y)
                let tile = IsoProjection.tile(containingIsoX: iso.x, y: iso.y)
                XCTAssertEqual(tile.x, x)
                XCTAssertEqual(tile.y, y)
            }
        }
    }

    func testIsometricDiamondAxes() {
        let origin = IsoProjection.gridToIso(x: 0, y: 0)
        let east = IsoProjection.gridToIso(x: 1, y: 0)
        let south = IsoProjection.gridToIso(x: 0, y: 1)
        XCTAssertEqual(east.x - origin.x, 24, accuracy: 1e-9)
        XCTAssertEqual(east.y - origin.y, -12, accuracy: 1e-9)
        XCTAssertEqual(south.x - origin.x, -24, accuracy: 1e-9)
        XCTAssertEqual(south.y - origin.y, -12, accuracy: 1e-9)
    }

    func testFootprintCenterSitsOnDiamondMiddle() {
        let iso = IsoProjection.footprintCenterIso(originX: 10, originY: 20, width: 6, height: 6)
        let expected = IsoProjection.gridToIso(x: 13, y: 23)
        XCTAssertEqual(iso.x, expected.x, accuracy: 1e-9)
        XCTAssertEqual(iso.y, expected.y, accuracy: 1e-9)
        XCTAssertEqual(IsoProjection.footprintDiamondWidth(width: 6, height: 6), 288, accuracy: 1e-9)
    }

    func testDepthIncreasesTowardCamera() {
        XCTAssertGreaterThan(IsoProjection.depth(x: 5, y: 5), IsoProjection.depth(x: 4, y: 5))
        XCTAssertGreaterThan(IsoProjection.depth(x: 4, y: 6), IsoProjection.depth(x: 4, y: 5))
    }

    func testBattleTileSizeRoundTrip() {
        let iso = IsoProjection.gridToIso(x: 7.5, y: 3.5, tileWidth: 40, tileHeight: 20)
        let grid = IsoProjection.isoToGrid(x: iso.x, y: iso.y, tileWidth: 40, tileHeight: 20)
        XCTAssertEqual(grid.x, 7.5, accuracy: 1e-9)
        XCTAssertEqual(grid.y, 3.5, accuracy: 1e-9)
        let tile = IsoProjection.tile(containingIsoX: iso.x, y: iso.y, tileWidth: 40, tileHeight: 20)
        XCTAssertEqual(tile.x, 7)
        XCTAssertEqual(tile.y, 3)
    }
}
