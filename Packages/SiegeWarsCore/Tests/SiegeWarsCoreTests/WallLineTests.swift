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

    func testConfirmRequiresEnoughStoneForTheWholeLine() {
        let engine = makeEngine()
        let start = firstValidWall(engine: engine)
        var end = start
        for delta in 1...4 {
            let candidate = GridPoint(start.x + delta, start.y)
            if WallLine.isValidWallTile(candidate, state: engine.state) {
                end = candidate
            }
        }
        let plan = WallLine.plan(from: start, to: end, state: engine.state)
        XCTAssertGreaterThan(plan.neededStone, 0)
        XCTAssertTrue(plan.canConfirm(in: engine.state))

        engine.state.castleStorage = Inventory([.stone: plan.neededStone - 1])
        let short = WallLine.plan(from: start, to: end, state: engine.state)
        XCTAssertTrue(short.isValid)
        XCTAssertFalse(short.hasEnoughStone(in: engine.state))
        XCTAssertFalse(short.canConfirm(in: engine.state))
        XCTAssertEqual(engine.placeWallLine(from: start, to: end), .insufficientResources)
        XCTAssertNil(engine.state.building(at: start))
    }

    func testWallLinkOrientsStraightRunsAndMarksCornersJunctionsAndStructures() {
        var occupancy: [GridPoint: BuildingKind] = [:]
        for x in 4...8 {
            occupancy[GridPoint(x, 6)] = .wall
        }
        occupancy[GridPoint(8, 7)] = .wall
        occupancy[GridPoint(8, 8)] = .wall
        occupancy[GridPoint(3, 6)] = .gate
        occupancy[GridPoint(8, 5)] = .defenseTower

        func neighbors(_ x: Int, _ y: Int) -> WallLink.Neighbors {
            WallLink.neighbors(at: GridPoint(x, y)) { occupancy[$0] }
        }

        let straight = neighbors(6, 6)
        XCTAssertEqual(straight.primaryAxis, .eastWest)
        XCTAssertEqual(straight.quarterTurns, 0)
        XCTAssertEqual(straight.yawRadians, 0)
        XCTAssertFalse(straight.needsPillar)
        XCTAssertTrue(straight.runsEastWest)
        XCTAssertFalse(straight.runsNorthSouth)

        let corner = neighbors(8, 6)
        XCTAssertTrue(corner.isCorner)
        XCTAssertTrue(corner.needsPillar)
        XCTAssertTrue(corner.runsEastWest)
        XCTAssertTrue(corner.runsNorthSouth)

        occupancy[GridPoint(8, 6)] = .wall
        occupancy[GridPoint(7, 6)] = .wall
        occupancy[GridPoint(9, 6)] = .wall
        occupancy[GridPoint(8, 7)] = .wall
        let junction = neighbors(8, 6)
        XCTAssertTrue(junction.isJunction)
        XCTAssertTrue(junction.needsPillar)

        let gateJoin = neighbors(4, 6)
        XCTAssertEqual(gateJoin.west, .gate)
        XCTAssertTrue(gateJoin.touchesStructure)
        XCTAssertTrue(gateJoin.needsPillar)

        occupancy[GridPoint(10, 10)] = .wall
        occupancy[GridPoint(10, 11)] = .wall
        occupancy[GridPoint(10, 12)] = .wall
        let vertical = neighbors(10, 11)
        XCTAssertEqual(vertical.primaryAxis, .northSouth)
        XCTAssertEqual(vertical.quarterTurns, 1)
        XCTAssertEqual(vertical.yawRadians, Float.pi / 2, accuracy: 0.0001)
        XCTAssertFalse(vertical.needsPillar)

        let isolated = WallLink.neighbors(at: GridPoint(20, 20)) { _ in nil }
        XCTAssertTrue(isolated.isIsolated)
        XCTAssertTrue(isolated.needsPillar)
        XCTAssertEqual(isolated.primaryAxis, .eastWest)

        occupancy[GridPoint(14, 14)] = .defenseTower
        occupancy[GridPoint(15, 14)] = .defenseTower
        occupancy[GridPoint(14, 15)] = .defenseTower
        occupancy[GridPoint(15, 15)] = .defenseTower
        occupancy[GridPoint(16, 14)] = .wall
        occupancy[GridPoint(13, 15)] = .wall
        occupancy[GridPoint(15, 13)] = .wall
        occupancy[GridPoint(14, 16)] = .gate
        let faces = WallLink.towerFaceConnections(origin: GridPoint(14, 14), size: GridSize(2, 2)) { occupancy[$0] }
        XCTAssertEqual(faces.east, .wall)
        XCTAssertEqual(faces.west, .wall)
        XCTAssertEqual(faces.north, .wall)
        XCTAssertEqual(faces.south, .wall)
        XCTAssertEqual(WallLink.neighbors(at: GridPoint(16, 14)) { occupancy[$0] }.west, .defenseTower)
        XCTAssertEqual(WallLink.neighbors(at: GridPoint(13, 15)) { occupancy[$0] }.east, .defenseTower)
    }

    func testPlacedWallLineStoresNeighborAwareRotations() {
        let engine = makeEngine()
        var start: GridPoint?
        var end: GridPoint?
        outer: for y in 0..<86 {
            for x in 0..<90 {
                let candidate = GridPoint(x, y)
                let next = GridPoint(x, y + 3)
                if WallLine.isValidWallTile(candidate, state: engine.state),
                   WallLine.isValidWallTile(GridPoint(x, y + 1), state: engine.state),
                   WallLine.isValidWallTile(GridPoint(x, y + 2), state: engine.state),
                   WallLine.isValidWallTile(next, state: engine.state) {
                    start = candidate
                    end = next
                    break outer
                }
            }
        }
        guard let start, let end else {
            XCTFail("No vertical wall run")
            return
        }
        XCTAssertNil(engine.placeWallLine(from: start, to: end))
        let walls = engine.state.buildings.filter {
            $0.kind == .wall && $0.origin.x == start.x && $0.origin.y >= start.y && $0.origin.y <= end.y
        }
        XCTAssertEqual(walls.count, 4)
        for wall in walls {
            XCTAssertEqual(wall.rotation, 1, "vertical wall at \(wall.origin) should face north-south")
        }
    }

    func testThirtySegmentWallLinePlansAndPlacesInMilliseconds() {
        let engine = makeEngine()
        var start: GridPoint?
        var end: GridPoint?
        outer: for y in 8..<90 {
            for x in 4..<68 {
                let candidate = GridPoint(x, y)
                let finish = GridPoint(x + 29, y)
                let run = WallLine.tiles(from: candidate, to: finish)
                if run.count == 30, run.allSatisfy({ WallLine.isValidWallTile($0, state: engine.state) }) {
                    start = candidate
                    end = finish
                    break outer
                }
            }
        }
        guard let start, let end else {
            XCTFail("No 30-tile plains run for a wall line")
            return
        }

        engine.state.castleStorage = Inventory([.stone: 200])
        let occupied = engine.state.occupiedTiles()
        let planStarted = Date()
        var lastPlan = WallLine.plan(from: start, to: end, state: engine.state, occupied: occupied)
        for _ in 0..<40 {
            lastPlan = WallLine.plan(from: start, to: end, state: engine.state, occupied: occupied)
        }
        let planElapsed = Date().timeIntervalSince(planStarted)
        XCTAssertEqual(lastPlan.segmentCount, 30)
        XCTAssertLessThan(planElapsed, 0.050, "40 cached 30-segment wall plans took \(planElapsed)s")

        let placeStarted = Date()
        XCTAssertNil(engine.placeWallLine(from: start, to: end))
        let placeElapsed = Date().timeIntervalSince(placeStarted)
        XCTAssertEqual(engine.state.buildings.filter { $0.kind == .wall }.count, 30)
        XCTAssertLessThan(placeElapsed, 0.050, "placing a 30-segment wall line took \(placeElapsed)s")
    }

    func testWallPlacementHUDAndMeshesStayCompactAndContinuous() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let hud = try String(contentsOf: root.appendingPathComponent("SiegeWarsOnline/UI/RootView.swift"), encoding: .utf8)
        XCTAssertTrue(hud.contains("wallLineStatusPill"))
        XCTAssertTrue(hud.contains("villageMinimapClearance"))
        XCTAssertTrue(hud.contains("fixedSize(horizontal: true, vertical: false)"))
        XCTAssertTrue(hud.contains("MedievalTileButton(title: confirmTitle, systemImage: \"checkmark\", tint: MedievalTheme.moss, enabled: session.placementPreviewIsValid, compact: true)"))
        XCTAssertTrue(hud.contains("MedievalTileButton(title: \"Anuluj\", systemImage: \"xmark\", tint: MedievalTheme.crimson, compact: true)"))

        let village = try String(contentsOf: root.appendingPathComponent("SiegeWarsOnline/Render3D/Castle3DScene.swift"), encoding: .utf8)
        XCTAssertTrue(village.contains("WallMesh3D.makeWallNode"))
        XCTAssertTrue(village.contains("WallLink.neighbors"))
        XCTAssertTrue(village.contains("wallGhostPool"))
        XCTAssertTrue(village.contains("wallGhostValidGeometry"))
        XCTAssertTrue(village.contains("refreshWallLineGhost"))
        XCTAssertFalse(village.contains("addWallLineGhost"))
        XCTAssertFalse(village.contains("SCNShaderModifier"))
        XCTAssertFalse(village.contains("import GLTFKit2"))

        let session = try String(contentsOf: root.appendingPathComponent("SiegeWarsOnline/Game/GameSession.swift"), encoding: .utf8)
        XCTAssertTrue(session.contains("if wallLineEnd == point { return }"))
        XCTAssertTrue(session.contains("cachedWallLinePlan"))
        XCTAssertTrue(session.contains("occupied: wallOccupancy()"))

        let mesh = try String(contentsOf: root.appendingPathComponent("SiegeWarsOnline/Render3D/WallMesh3D.swift"), encoding: .utf8)
        XCTAssertTrue(mesh.contains("spanMeters = tileMeters * 1.08"))
        XCTAssertTrue(mesh.contains("needsPillar"))
        XCTAssertTrue(mesh.contains("pillarGeometry"))
        XCTAssertTrue(mesh.contains("makeTowerConnectors"))
        XCTAssertTrue(mesh.contains("towerJoinMeters"))
        XCTAssertTrue(village.contains("WallLink.towerFaceConnections"))
        XCTAssertTrue(village.contains("makeTowerConnectors"))
        XCTAssertFalse(mesh.contains("SCNShaderModifier"))
        XCTAssertFalse(mesh.contains("import GLTFKit2"))
    }
}
