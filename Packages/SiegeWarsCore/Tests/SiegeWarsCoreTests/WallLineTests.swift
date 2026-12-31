import XCTest
@testable import SiegeWarsCore

final class WallLineTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func firstValidWall(engine: GameEngine, excluding: Set<GridPoint> = []) -> GridPoint {
        for y in 0..<90 {
            for x in 0..<90 {
                let tile = GridPoint(x, y)
                if excluding.contains(tile) { continue }
                if WallLine.isValidWallTile(tile, state: engine.state) {
                    return tile
                }
            }
        }
        XCTFail("No valid wall tile")
        return GridPoint(0, 0)
    }

    func testStraightHorizontalAndVerticalRunsIncludeEveryTile() {
        let horizontal = WallLine.tiles(from: GridPoint(4, 7), to: GridPoint(9, 7))
        XCTAssertEqual(horizontal, (4...9).map { GridPoint($0, 7) })

        let vertical = WallLine.tiles(from: GridPoint(3, 8), to: GridPoint(3, 4))
        XCTAssertEqual(vertical, [8, 7, 6, 5, 4].map { GridPoint(3, $0) })

        let single = WallLine.tiles(from: GridPoint(2, 2), to: GridPoint(2, 2))
        XCTAssertEqual(single, [GridPoint(2, 2)])
    }

    func testDiagonalEndsSnapToCornerAlignedLShape() {
        let tiles = WallLine.tiles(from: GridPoint(2, 2), to: GridPoint(6, 5))
        XCTAssertEqual(tiles.first, GridPoint(2, 2))
        XCTAssertEqual(tiles.last, GridPoint(6, 5))
        XCTAssertEqual(tiles.count, 4 + 3 + 1)
        XCTAssertTrue(tiles.contains(GridPoint(6, 2)) || tiles.contains(GridPoint(2, 5)))
        for index in 1..<tiles.count {
            let previous = tiles[index - 1]
            let current = tiles[index]
            XCTAssertEqual(previous.manhattan(to: current), 1)
        }
        let unique = Set(tiles)
        XCTAssertEqual(unique.count, tiles.count)
        let xs = Set(tiles.map(\.x))
        let ys = Set(tiles.map(\.y))
        XCTAssertTrue(xs.count == 1 || ys.count == 1 || (xs.count > 1 && ys.count > 1 && tiles.contains { $0.x == 2 || $0.y == 2 }))
    }

    func testBlockedTilesStayInPreviewAndAreSkippedWhenCountingMaterials() {
        let engine = makeEngine()
        let start = firstValidWall(engine: engine)
        var end = start
        for delta in 1...8 {
            let candidate = GridPoint(start.x + delta, start.y)
            if engine.state.map.inBounds(candidate), engine.state.map.terrain(at: candidate) == .plains {
                end = candidate
            } else {
                break
            }
        }
        XCTAssertNotEqual(start, end)

        let open = WallLine.plan(from: start, to: end, state: engine.state)
        XCTAssertEqual(open.tiles, WallLine.tiles(from: start, to: end))
        XCTAssertEqual(open.validTiles.count, open.tiles.count)
        XCTAssertTrue(open.blockedTiles.isEmpty)
        XCTAssertEqual(open.neededStone, open.segmentCount * Catalog.definition(for: .wall).stoneCost)
        XCTAssertEqual(open.neededPlanks, open.segmentCount * Catalog.definition(for: .wall).planksCost)

        let blocked = open.tiles[open.tiles.count / 2]
        XCTAssertNil(engine.placeBuilding(kind: .wall, origin: blocked, rotation: 0))
        let afterBlock = WallLine.plan(from: start, to: end, state: engine.state)
        XCTAssertTrue(afterBlock.blockedTiles.contains(blocked))
        XCTAssertFalse(afterBlock.validTiles.contains(blocked))
        XCTAssertEqual(afterBlock.segmentCount, open.segmentCount - 1)
        XCTAssertEqual(afterBlock.neededStone, afterBlock.segmentCount * 2)
        XCTAssertEqual(afterBlock.neededPlanks, 0)
    }

    func testMaterialTotalsScaleWithValidSegmentCount() {
        XCTAssertEqual(WallLine.materials(forSegmentCount: 0).stone, 0)
        XCTAssertEqual(WallLine.materials(forSegmentCount: 1).stone, 2)
        XCTAssertEqual(WallLine.materials(forSegmentCount: 7).stone, 14)
        XCTAssertEqual(WallLine.materials(forSegmentCount: 7).planks, 0)

        let engine = makeEngine()
        let start = firstValidWall(engine: engine)
        var end = start
        for delta in 1...5 {
            let candidate = GridPoint(start.x, start.y + delta)
            if WallLine.isValidWallTile(candidate, state: engine.state) {
                end = candidate
            }
        }
        let plan = WallLine.plan(from: start, to: end, state: engine.state)
        XCTAssertGreaterThan(plan.segmentCount, 1)
        XCTAssertEqual(plan.neededStone, plan.segmentCount * 2)
        XCTAssertNil(engine.placeWallLine(from: start, to: end))
        let walls = engine.state.buildings.filter { $0.kind == .wall && plan.validTiles.contains($0.origin) }
        XCTAssertEqual(walls.count, plan.segmentCount)
        XCTAssertEqual(walls.reduce(0) { $0 + $1.neededStone }, plan.neededStone)
    }

    func testConfirmQueuesOnlyValidSegmentsAlongTheLine() {
        let engine = makeEngine()
        let start = firstValidWall(engine: engine)
        let mid = GridPoint(start.x + 1, start.y)
        let end = GridPoint(start.x + 2, start.y)
        guard WallLine.isValidWallTile(mid, state: engine.state),
              WallLine.isValidWallTile(end, state: engine.state) else {
            return
        }
        XCTAssertNil(engine.placeBuilding(kind: .wall, origin: mid, rotation: 0))
        XCTAssertNil(engine.placeWallLine(from: start, to: end))
        XCTAssertNotNil(engine.state.building(at: start))
        XCTAssertNotNil(engine.state.building(at: end))
        XCTAssertEqual(engine.state.buildings.filter { $0.kind == .wall }.count, 3)
    }
}
