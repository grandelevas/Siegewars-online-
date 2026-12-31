import XCTest
@testable import SiegeWarsCore

final class PathDecayTests: XCTestCase {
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

    func establish(_ engine: GameEngine, at point: GridPoint) {
        for _ in 0..<Int(Catalog.pathEstablishedWear) {
            DesirePaths.recordStep(&engine.state, at: point)
        }
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: point), .dirt)
    }

    func decay(_ engine: GameEngine, seconds: Double) {
        var remaining = seconds
        while remaining > 0.0001 {
            let step = min(Catalog.pathDecayIntervalSeconds, remaining)
            DesirePaths.decayUnused(&engine.state, elapsed: step)
            remaining -= step
        }
    }

    func finishImmediately(_ engine: GameEngine, buildingID: Int) {
        guard let index = engine.state.buildingIndex(id: buildingID) else {
            XCTFail("missing building \(buildingID)")
            return
        }
        engine.state.buildings[index].deliveredPlanks = engine.state.buildings[index].neededPlanks
        engine.state.buildings[index].deliveredStone = engine.state.buildings[index].neededStone
        engine.state.buildings[index].phase = .active
        engine.state.buildings[index].progress = 1
        engine.state.buildings[index].neededPlanks = 0
        engine.state.buildings[index].neededStone = 0
        DesirePaths.seedBuildingApron(&engine.state, building: engine.state.buildings[index])
    }

    func firstValidHouse(_ engine: GameEngine) -> GridPoint {
        for y in 8..<80 {
            for x in 8..<80 {
                let origin = GridPoint(x, y)
                if Placement.validate(kind: .smallHouse, origin: origin, rotation: 0, state: engine.state) == nil {
                    return origin
                }
            }
        }
        XCTFail("No house origin")
        return GridPoint(20, 20)
    }

    func apronTile(engine: GameEngine, building: Building) -> GridPoint? {
        let mask = DesirePaths.maintainedApronMask(engine.state)
        for tile in building.tiles {
            for neighbor in tile.neighbors8 where engine.state.map.inBounds(neighbor) {
                if mask[engine.state.map.index(neighbor)],
                   engine.state.building(at: neighbor) == nil,
                   engine.state.castle?.tiles.contains(neighbor) != true {
                    let castleApron = engine.state.castle.map { castle in
                        castle.tiles.contains { $0.neighbors8.contains(neighbor) || $0 == neighbor }
                    } ?? false
                    if !castleApron {
                        return neighbor
                    }
                }
            }
        }
        return nil
    }

    func testUnusedDirtPathDecaysThroughFaintUntilGrassReturns() {
        let engine = makeEngine()
        let tile = firstPlains(engine: engine)
        establish(engine, at: tile)

        decay(engine, seconds: Catalog.pathDirtIdleGraceSeconds - Catalog.pathDecayIntervalSeconds)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .dirt)

        decay(engine, seconds: Catalog.pathDecayIntervalSeconds)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .faint)

        decay(engine, seconds: Catalog.pathDecayIntervalSeconds * 20)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .none)
        XCTAssertEqual(DesirePaths.wear(on: engine.state, at: tile), 0)
        XCTAssertFalse(DesirePaths.isEstablished(engine.state, at: tile))
    }

    func testCobbleDecayIsSlowerThanDirtThenGrassReturns() {
        let engine = makeEngine()
        let tile = firstPlains(engine: engine)
        establish(engine, at: tile)
        engine.state.castleStorage.add(.stone, 4)
        var state = engine.state
        XCTAssertEqual(DesirePaths.upgrade(&state, at: tile)?.surface, .stone)
        engine.state = state

        decay(engine, seconds: Catalog.pathDirtIdleGraceSeconds + Catalog.pathDecayIntervalSeconds * 30)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .stone, "cobble must outlast unused dirt")

        let alreadyIdle = Catalog.pathDirtIdleGraceSeconds + Catalog.pathDecayIntervalSeconds * 30
        decay(engine, seconds: Catalog.pathStoneToDirtSeconds - alreadyIdle)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .dirt)

        decay(engine, seconds: Catalog.pathDecayIntervalSeconds * 30)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .none)
    }

    func testWalkingRefreshesAPathAndPreventsDecay() {
        let engine = makeEngine()
        let tile = firstPlains(engine: engine)
        establish(engine, at: tile)

        decay(engine, seconds: Catalog.pathDirtIdleGraceSeconds + Catalog.pathDecayIntervalSeconds)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .faint)
        for _ in 0..<Int(Catalog.pathEstablishedWear) {
            DesirePaths.recordStep(&engine.state, at: tile)
        }
        XCTAssertEqual(engine.state.pathIdle[engine.state.map.index(tile)], 0)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .dirt)

        decay(engine, seconds: Catalog.pathDirtIdleGraceSeconds - Catalog.pathDecayIntervalSeconds)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .dirt)
        XCTAssertGreaterThanOrEqual(DesirePaths.wear(on: engine.state, at: tile), Catalog.pathEstablishedWear)
    }

    func testBuildingApronStaysWhileBuildingSitsThenDecaysAfterMoveOrRemoval() {
        let engine = makeEngine()
        let origin = firstValidHouse(engine)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: origin, rotation: 0))
        let houseID = engine.state.buildings.first { $0.kind == .smallHouse }!.id
        finishImmediately(engine, buildingID: houseID)
        guard let house = engine.state.building(id: houseID),
              let apron = apronTile(engine: engine, building: house) else {
            return XCTFail("expected a house apron tile away from the castle")
        }
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: apron), .dirt)

        decay(engine, seconds: Catalog.pathDirtIdleGraceSeconds + Catalog.pathDecayIntervalSeconds * 40)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: apron), .dirt, "apron stays while the building sits there")

        var destination = origin
        for y in 8..<80 where destination == origin {
            for x in 8..<80 {
                let candidate = GridPoint(x, y)
                if candidate != origin,
                   Relocation.validate(building: house, origin: candidate, rotation: 0, state: engine.state) == nil {
                    destination = candidate
                    break
                }
            }
        }
        XCTAssertNotEqual(destination, origin)
        XCTAssertNil(engine.moveBuilding(id: houseID, to: destination, rotation: 0))
        XCTAssertFalse(DesirePaths.maintainedApronMask(engine.state)[engine.state.map.index(apron)])

        decay(engine, seconds: Catalog.pathDirtIdleGraceSeconds + Catalog.pathDecayIntervalSeconds * 40)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: apron), .none)

        guard let moved = engine.state.building(id: houseID),
              let newApron = apronTile(engine: engine, building: moved) else {
            return XCTFail("expected apron at the new house site")
        }
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: newApron), .dirt)
        XCTAssertTrue(engine.demolish(buildingID: houseID))
        if let index = engine.state.buildingIndex(id: houseID) {
            engine.state.buildings[index].progress = 1
            Simulation.finishDemolition(&engine.state, index: index)
        }
        XCTAssertNil(engine.state.building(id: houseID))
        decay(engine, seconds: Catalog.pathDirtIdleGraceSeconds + Catalog.pathDecayIntervalSeconds * 40)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: newApron), .none)
    }

    func testLegacySaveDefaultsIdleTimersWithoutDroppingPaths() throws {
        let engine = makeEngine(seed: 11)
        let tile = firstPlains(engine: engine)
        establish(engine, at: tile)
        let exported = try engine.exportJSON()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: exported) as? [String: Any])
        object.removeValue(forKey: "pathIdle")
        object.removeValue(forKey: "pathDecayElapsed")
        let legacy = try JSONSerialization.data(withJSONObject: object)

        let restored = GameEngine()
        try restored.importJSON(legacy)
        XCTAssertEqual(restored.state.pathIdle.count, restored.state.map.size * restored.state.map.size)
        XCTAssertEqual(DesirePaths.surface(on: restored.state, at: tile), .dirt)
        XCTAssertEqual(restored.state.pathIdle[restored.state.map.index(tile)], 0)
    }
}
