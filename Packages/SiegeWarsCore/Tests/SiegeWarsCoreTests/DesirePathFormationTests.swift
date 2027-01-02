import XCTest
@testable import SiegeWarsCore

final class DesirePathFormationTests: XCTestCase {
    func makeEngine(seed: UInt64 = 42) -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: seed))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        DesirePaths.ensureStorage(&engine.state)
        return engine
    }

    func firstPlains(engine: GameEngine, awayFromCastle: Int = 10) -> GridPoint {
        let castle = engine.state.castle!.center
        for y in 4..<96 {
            for x in 4..<96 {
                let point = GridPoint(x, y)
                if engine.state.map.terrain(at: point) == .plains
                    && engine.state.building(at: point) == nil
                    && castle.manhattan(to: point) >= awayFromCastle
                    && DesirePaths.canHoldPath(on: engine.state.map, at: point)
                    && !DesirePaths.maintainedApronMask(engine.state)[engine.state.map.index(point)] {
                    return point
                }
            }
        }
        XCTFail("No plains tile")
        return GridPoint(10, 10)
    }

    func testMeadowBecomesVisibleDirtAfterAFewWorkerRoundTrips() {
        let engine = makeEngine()
        let tile = firstPlains(engine: engine)
        XCTAssertEqual(Catalog.pathFaintWear, 2)
        XCTAssertEqual(Catalog.pathEstablishedWear, 6)

        DesirePaths.recordStep(&engine.state, at: tile)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .none)

        DesirePaths.recordStep(&engine.state, at: tile)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .faint)
        XCTAssertNotEqual(DesirePaths.visualSignature(engine.state), DesirePaths.visualSignature({
            var empty = engine.state
            empty.pathGrade = Array(repeating: 0, count: empty.pathGrade.count)
            return empty
        }()))

        for _ in 0..<4 {
            DesirePaths.recordStep(&engine.state, at: tile)
        }
        XCTAssertEqual(DesirePaths.wear(on: engine.state, at: tile), 6)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .dirt)
        XCTAssertEqual(DesirePaths.speedMultiplier(on: engine.state, at: tile), 1.10, accuracy: 0.0001)
    }

    func testNewlyFormedDirtInvalidatesPathCostsAndAttractsTheNextSearch() throws {
        let engine = makeEngine()
        var start: GridPoint?
        var goal: GridPoint?
        var road: [GridPoint] = []
        outer: for y in 8..<90 {
            for x in 8..<80 {
                let run = (0..<9).map { GridPoint(x + $0, y) }
                let beside = (0..<9).map { GridPoint(x + $0, y + 1) }
                let usable = (run + beside).allSatisfy {
                    engine.state.map.inBounds($0)
                        && engine.state.map.terrain(at: $0) == .plains
                        && engine.state.building(at: $0) == nil
                        && DesirePaths.canHoldPath(on: engine.state.map, at: $0)
                }
                if usable {
                    start = run[0]
                    goal = run[8]
                    road = beside
                    break outer
                }
            }
        }
        let from = try XCTUnwrap(start)
        let to = try XCTUnwrap(goal)
        let beforeGeneration = engine.state.pathCostGeneration
        let beforeCosts = Pathfinding.stepCosts(for: engine.state)

        for tile in road {
            for _ in 0..<Int(Catalog.pathEstablishedWear) {
                DesirePaths.recordStep(&engine.state, at: tile)
            }
            XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .dirt)
        }
        XCTAssertGreaterThan(engine.state.pathCostGeneration, beforeGeneration)
        let afterCosts = Pathfinding.stepCosts(for: engine.state)
        XCTAssertNotEqual(beforeCosts, afterCosts)
        XCTAssertEqual(afterCosts[engine.state.map.index(road[3])], Pathfinding.dirtOrthoCost)

        let mask = engine.state.carrierBlockedMask()
        let path = try XCTUnwrap(
            Pathfinding.findPath(from: from, to: to, state: engine.state, blockedMask: mask, allowGoalBlocked: true)
        )
        XCTAssertTrue(path.contains { road.contains($0) }, "A* should prefer the newly formed dirt trail")
    }

    func testWorkerRouteCacheKeyIncludesPathCostGeneration() throws {
        let village = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Sources/SiegeWarsCore/VillageLife.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(village.contains("pathCostGeneration"))

        let builders = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Sources/SiegeWarsCore/Simulation.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(builders.contains("state.pathCostGeneration"))
        XCTAssertTrue(builders.contains("recordWorkerTravel"))

        let castle = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("SiegeWarsOnline/Render3D/Castle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(castle.contains("DesirePaths.visualSignature"))
        XCTAssertTrue(castle.contains("lastPathBakeAt) >= 0.45"))
        XCTAssertTrue(castle.contains("Terrain3DBuilder.refreshPaths"))
    }

    func testLiveWorkerTrafficWearsAMeadowRouteWithoutWaitingForSanitize() {
        let engine = makeEngine()
        var origin: GridPoint?
        for y in 8..<80 where origin == nil {
            for x in 8..<80 {
                let candidate = GridPoint(x, y)
                if Placement.validate(kind: .woodcutter, origin: candidate, rotation: 0, state: engine.state) == nil {
                    origin = candidate
                    break
                }
            }
        }
        let lodgeOrigin = try! XCTUnwrap(origin)
        XCTAssertNil(engine.placeBuilding(kind: .woodcutter, origin: lodgeOrigin, rotation: 0))
        guard let id = engine.state.buildings.first(where: { $0.kind == .woodcutter })?.id,
              let index = engine.state.buildingIndex(id: id) else {
            return XCTFail("woodcutter missing")
        }
        engine.state.buildings[index].deliveredPlanks = engine.state.buildings[index].neededPlanks
        engine.state.buildings[index].deliveredStone = engine.state.buildings[index].neededStone
        Simulation.finishConstruction(&engine.state, index: index)
        Simulation.assignWorkers(&engine.state)
        let lodge = try! XCTUnwrap(engine.state.building(id: id))
        XCTAssertFalse(lodge.workerIDs.isEmpty)

        engine.state.gameTime = 60 * 60
        XCTAssertEqual(DayNightCycle.phase(at: engine.state.gameTime), .day)
        for _ in 0..<600 {
            engine.tick(realDelta: 1.0)
        }

        let apron = DesirePaths.maintainedApronMask(engine.state)
        var wornOffApron = 0
        var dirtOffApron = 0
        for y in 0..<engine.state.map.size {
            for x in 0..<engine.state.map.size {
                let point = GridPoint(x, y)
                let tileIndex = engine.state.map.index(point)
                guard !apron[tileIndex] else { continue }
                if DesirePaths.wear(on: engine.state, at: point) > 0 {
                    wornOffApron += 1
                }
                if DesirePaths.surface(on: engine.state, at: point) == .dirt {
                    dirtOffApron += 1
                }
            }
        }
        var maxWear: UInt8 = 0
        for y in 0..<engine.state.map.size {
            for x in 0..<engine.state.map.size {
                let point = GridPoint(x, y)
                guard !apron[engine.state.map.index(point)] else { continue }
                maxWear = max(maxWear, DesirePaths.wear(on: engine.state, at: point))
            }
        }
        XCTAssertGreaterThan(wornOffApron, 0, "Woodcutter traffic should stamp meadow tiles away from the apron")
        XCTAssertGreaterThanOrEqual(maxWear, Catalog.pathEstablishedWear)
        XCTAssertGreaterThan(dirtOffApron, 0, "Repeated worker traffic should establish a dirt path off the apron")
    }

    func testUnusedFormedPathStillDecaysBackToGrass() {
        let engine = makeEngine()
        let tile = firstPlains(engine: engine)
        for _ in 0..<Int(Catalog.pathEstablishedWear) {
            DesirePaths.recordStep(&engine.state, at: tile)
        }
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .dirt)

        var remaining = Catalog.pathDirtIdleGraceSeconds + Catalog.pathDecayIntervalSeconds * 20
        while remaining > 0.0001 {
            let step = min(Catalog.pathDecayIntervalSeconds, remaining)
            DesirePaths.decayUnused(&engine.state, elapsed: step)
            remaining -= step
        }
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .none)
        XCTAssertEqual(DesirePaths.wear(on: engine.state, at: tile), 0)
    }

    func testSteepSlopesStillRejectTrafficAfterFasterFormation() {
        let engine = makeEngine()
        for peak in engine.state.map.points(of: .mountains).prefix(8) {
            DesirePaths.recordStep(&engine.state, at: peak, amount: 40)
            XCTAssertEqual(DesirePaths.wear(on: engine.state, at: peak), 0)
            XCTAssertEqual(DesirePaths.surface(on: engine.state, at: peak), .none)
        }
    }
}
