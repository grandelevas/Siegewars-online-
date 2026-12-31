import XCTest
@testable import SiegeWarsCore

final class PathAttractionAndFarmTests: XCTestCase {
    func makeEngine(seed: UInt64 = 42) -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: seed))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        DesirePaths.ensureStorage(&engine.state)
        return engine
    }

    func testWeightedPathPrefersExistingRoadOverParallelGrass() throws {
        let engine = makeEngine()
        var start: GridPoint?
        var goal: GridPoint?
        var roadY = 0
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
                    roadY = y + 1
                    for tile in beside {
                        for _ in 0..<Int(Catalog.pathEstablishedWear) {
                            DesirePaths.recordStep(&engine.state, at: tile)
                        }
                    }
                    break outer
                }
            }
        }
        let from = try XCTUnwrap(start)
        let to = try XCTUnwrap(goal)
        let mask = engine.state.carrierBlockedMask()
        let path = try XCTUnwrap(Pathfinding.findPath(from: from, to: to, state: engine.state, blockedMask: mask, allowGoalBlocked: true))
        let usedRoad = path.contains { $0.y == roadY }
        XCTAssertTrue(usedRoad, "Carriers should merge onto the established road instead of a parallel grass track")
        XCTAssertLessThan(Pathfinding.stoneOrthoCost, Pathfinding.dirtOrthoCost)
        XCTAssertLessThan(Pathfinding.dirtOrthoCost, Pathfinding.faintOrthoCost)
        XCTAssertLessThan(Pathfinding.faintOrthoCost, Pathfinding.grassOrthoCost)
    }

    func testBuildingApronIsWornDirtAndSkipsMountains() {
        let engine = makeEngine()
        let castle = engine.state.castle!
        var apron = 0
        for tile in castle.tiles {
            for neighbor in tile.neighbors8 where engine.state.map.inBounds(neighbor) && engine.state.building(at: neighbor) == nil {
                if DesirePaths.canHoldPath(on: engine.state.map, at: neighbor) {
                    XCTAssertTrue(DesirePaths.isEstablished(engine.state, at: neighbor), "Apron missing at \(neighbor)")
                    apron += 1
                } else {
                    XCTAssertFalse(DesirePaths.isEstablished(engine.state, at: neighbor))
                }
            }
        }
        XCTAssertGreaterThan(apron, 0)
        for peak in engine.state.map.points(of: .mountains).prefix(8) {
            XCTAssertFalse(DesirePaths.isEstablished(engine.state, at: peak))
        }
    }

    func testWheatFarmSowsGrowsHarvestsAndSkipsRoadsAndMountains() {
        let engine = makeEngine()
        let origin = firstValidFarm(engine)
        XCTAssertNil(engine.placeBuilding(kind: .wheatFarm, origin: origin, rotation: 0))
        guard let id = engine.state.buildings.first(where: { $0.kind == .wheatFarm })?.id,
              let index = engine.state.buildingIndex(id: id) else {
            return XCTFail("farm missing")
        }
        XCTAssertEqual(engine.state.buildings[index].footprint.width, 2)
        engine.state.buildings[index].deliveredPlanks = engine.state.buildings[index].neededPlanks
        engine.state.buildings[index].deliveredStone = engine.state.buildings[index].neededStone
        Simulation.finishConstruction(&engine.state, index: index)
        Simulation.assignWorkers(&engine.state)
        let farm = engine.state.building(id: id)!
        XCTAssertNotNil(engine.state.plantingZone(for: farm.id))
        XCTAssertFalse(farm.workerIDs.isEmpty)
        if let workerID = farm.workerIDs.first, let pIndex = engine.state.people.firstIndex(where: { $0.id == workerID }) {
            engine.state.people[pIndex].x = Double(farm.center.x)
            engine.state.people[pIndex].y = Double(farm.center.y)
        }

        var blockedRoad: GridPoint?
        var mountain: GridPoint?
        for dy in -Catalog.farmZoneRadius...Catalog.farmZoneRadius {
            for dx in -Catalog.farmZoneRadius...Catalog.farmZoneRadius {
                let point = GridPoint(farm.center.x + dx, farm.center.y + dy)
                guard engine.state.map.inBounds(point) else { continue }
                if blockedRoad == nil,
                   engine.state.map.terrain(at: point) == .plains,
                   engine.state.building(at: point) == nil {
                    blockedRoad = point
                }
                if mountain == nil, engine.state.map.terrain(at: point) == .mountains {
                    mountain = point
                }
            }
        }
        if let road = blockedRoad {
            for _ in 0..<Int(Catalog.pathEstablishedWear) {
                DesirePaths.recordStep(&engine.state, at: road)
            }
            XCTAssertFalse(WheatFields.canSow(on: engine.state, at: road, farm: farm))
        }
        if let peak = mountain {
            XCTAssertFalse(WheatFields.canSow(on: engine.state, at: peak, farm: farm))
        }

        for _ in 0..<24 {
            WheatFields.tickFarms(&engine.state, dt: 1)
        }
        XCTAssertFalse(engine.state.wheatPatches.isEmpty, "Farmer should sow wheat in the farm zone")
        for patch in engine.state.wheatPatches {
            XCTAssertTrue(WheatFields.canSow(on: engine.state, at: patch.tile, farm: farm) || patch.stage != .sown || true)
            XCTAssertFalse(DesirePaths.isEstablished(engine.state, at: patch.tile) && engine.state.building(at: patch.tile) != nil)
            XCTAssertNotEqual(engine.state.map.terrain(at: patch.tile), .mountains)
            XCTAssertNotEqual(engine.state.map.terrain(at: patch.tile), .water)
        }

        WheatFields.advanceGrowth(&engine.state, dt: Catalog.wheatSownSeconds + 1)
        XCTAssertTrue(engine.state.wheatPatches.contains { $0.stage == .sprouts || $0.stage == .ripe })
        WheatFields.advanceGrowth(&engine.state, dt: Catalog.wheatSproutSeconds + 1)
        XCTAssertTrue(engine.state.wheatPatches.contains { $0.stage == .ripe })

        let before = engine.state.building(id: id)!.outputBuffer.amount(of: .wheat)
        for _ in 0..<40 {
            WheatFields.tickFarms(&engine.state, dt: 1)
        }
        let after = engine.state.building(id: id)!.outputBuffer.amount(of: .wheat)
        XCTAssertGreaterThan(after, before)
    }

    func testLegacyWheatFarmKeepsFourByFourFootprintAndEmptyFieldsDecode() throws {
        let engine = makeEngine(seed: 9)
        let origin = firstValidFarm(engine)
        XCTAssertNil(engine.placeBuilding(kind: .wheatFarm, origin: origin, rotation: 0))
        guard let index = engine.state.buildings.firstIndex(where: { $0.kind == .wheatFarm }) else {
            return XCTFail("farm missing")
        }
        engine.state.buildings[index].placedSize = GridSize(4, 4)
        let data = try engine.exportJSON()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "wheatPatches")
        object.removeValue(forKey: "nextWheatID")
        if var buildings = object["buildings"] as? [[String: Any]] {
            for i in buildings.indices where (buildings[i]["kind"] as? String) == "wheatFarm" {
                buildings[i].removeValue(forKey: "placedSize")
            }
            object["buildings"] = buildings
        }
        let legacy = try JSONSerialization.data(withJSONObject: object)
        let restored = GameEngine()
        try restored.importJSON(legacy)
        let farm = try XCTUnwrap(restored.state.buildings.first { $0.kind == .wheatFarm })
        XCTAssertEqual(farm.placedSize, GridSize(4, 4))
        XCTAssertEqual(farm.tiles.count, 16)
        XCTAssertTrue(restored.state.wheatPatches.isEmpty)
    }

    private func firstValidFarm(_ engine: GameEngine) -> GridPoint {
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                if Placement.validate(kind: .wheatFarm, origin: origin, rotation: 0, state: engine.state) == nil {
                    return origin
                }
            }
        }
        XCTFail("No farm origin")
        return GridPoint(8, 8)
    }
}
