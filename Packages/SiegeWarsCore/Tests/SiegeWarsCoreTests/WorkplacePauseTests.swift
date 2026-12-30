import XCTest
@testable import SiegeWarsCore

final class WorkplacePauseTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func firstValidOrigin(engine: GameEngine, kind: BuildingKind, excluding: Set<GridPoint> = []) -> GridPoint {
        let mask = engine.state.carrierBlockedMask()
        let start = carrierStart(engine: engine, mask: mask)
        var best: GridPoint?
        var bestDistance = Int.max
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                if excluding.contains(origin) { continue }
                guard Placement.validate(kind: kind, origin: origin, rotation: 0, state: engine.state) == nil else { continue }
                guard let access = accessTile(kind: kind, origin: origin, engine: engine, mask: mask) else { continue }
                guard Pathfinding.findPath(from: start, to: access, map: engine.state.map, blockedMask: mask, allowGoalBlocked: true) != nil else { continue }
                let distance = start.manhattan(to: origin)
                if distance < bestDistance {
                    bestDistance = distance
                    best = origin
                }
            }
        }
        if let best { return best }
        XCTFail("No reachable origin for \(kind)")
        return GridPoint(0, 0)
    }

    func carrierStart(engine: GameEngine, mask: [Bool]) -> GridPoint {
        let castle = engine.state.castle?.center ?? GridPoint(50, 50)
        if engine.state.map.inBounds(castle), !mask[engine.state.map.index(castle)] {
            return castle
        }
        for radius in 1...12 {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    let point = GridPoint(castle.x + dx, castle.y + dy)
                    if engine.state.map.inBounds(point), !mask[engine.state.map.index(point)] {
                        return point
                    }
                }
            }
        }
        return castle
    }

    func accessTile(kind: BuildingKind, origin: GridPoint, engine: GameEngine, mask: [Bool]) -> GridPoint? {
        let size = Catalog.definition(for: kind).footprint
        for dy in 0..<size.height {
            for dx in 0..<size.width {
                let tile = GridPoint(origin.x + dx, origin.y + dy)
                for neighbor in tile.neighbors4 where engine.state.map.inBounds(neighbor) && !mask[engine.state.map.index(neighbor)] {
                    return neighbor
                }
            }
        }
        return nil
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
    }

    func growVillage(to count: Int, engine: GameEngine) {
        while engine.state.people.count < count {
            Simulation.spawnPerson(&engine.state)
        }
        XCTAssertEqual(engine.state.people.count, count)
    }

    func occupyAllVillagers(_ engine: GameEngine, buildingID: Int, profession: Profession) {
        for i in engine.state.people.indices {
            engine.state.people[i].profession = profession
            engine.state.people[i].buildingID = buildingID
        }
        if let index = engine.state.buildingIndex(id: buildingID) {
            engine.state.buildings[index].workerIDs = engine.state.people.map(\.id)
        }
        XCTAssertTrue(engine.state.idleCivilians.isEmpty)
        XCTAssertTrue(VillageLaborStatus.showsNoFreeCarriersWarning(in: engine.state))
    }

    func testPausingWorkplaceFreesCarriersSoFrontHouseGetsMaterialsAndBuilds() {
        let engine = makeEngine()
        let millOrigin = firstValidOrigin(engine: engine, kind: .mill)
        XCTAssertNil(engine.placeBuilding(kind: .mill, origin: millOrigin, rotation: 0))
        let millID = engine.state.buildings.first { $0.kind == .mill }!.id
        finishImmediately(engine, buildingID: millID)

        growVillage(to: 10, engine: engine)
        occupyAllVillagers(engine, buildingID: millID, profession: .miller)

        let occupied = Set(engine.state.buildings.flatMap(\.tiles))
        let houseOrigin = firstValidOrigin(engine: engine, kind: .smallHouse, excluding: occupied)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: houseOrigin, rotation: 0))
        let houseID = engine.state.buildings.first { $0.kind == .smallHouse }!.id
        XCTAssertEqual(engine.buildQueue().first?.id, houseID)

        for _ in 0..<40 {
            engine.tick(realDelta: 1)
        }
        XCTAssertEqual(engine.state.building(id: houseID)?.deliveredPlanks, 0)
        XCTAssertEqual(engine.state.building(id: houseID)?.deliveredStone, 0)
        XCTAssertEqual(engine.state.building(id: houseID)?.progress ?? -1, 0, accuracy: 0.0001)
        XCTAssertEqual(BuildingMapStatus.constructionWait(for: engine.state.building(id: houseID)!, in: engine.state), .missingCarriers)
        XCTAssertEqual(BuildingMapStatus.constructionCaption(for: engine.state.building(id: houseID)!, in: engine.state), "Brak tragarzy")

        XCTAssertTrue(engine.pauseWorkplace(buildingID: millID))
        XCTAssertTrue(engine.state.building(id: millID)?.isPaused == true)
        XCTAssertTrue(engine.state.building(id: millID)?.workerIDs.isEmpty == true)
        XCTAssertEqual(engine.state.idleCivilians.count, 10)
        XCTAssertFalse(VillageLaborStatus.showsNoFreeCarriersWarning(in: engine.state))
        XCTAssertEqual(BuildingMapStatus.stall(for: engine.state.building(id: millID)!, in: engine.state), .paused)

        var houseGotMaterials = false
        var houseStarted = false
        for _ in 0..<900 {
            engine.tick(realDelta: 1)
            let house = engine.state.building(id: houseID)!
            if house.deliveredPlanks + house.deliveredStone > 0 {
                houseGotMaterials = true
            }
            if house.progress > 0 || house.phase == .active {
                houseStarted = true
                break
            }
        }
        XCTAssertTrue(houseGotMaterials, "freed workers should haul materials to the #1 house")
        XCTAssertTrue(houseStarted, "freed workers should start building the #1 house")
        XCTAssertTrue(engine.state.building(id: millID)?.isPaused == true)
        XCTAssertTrue(engine.state.building(id: millID)?.workerIDs.isEmpty == true)
    }

    func testResumeReturnsWorkersAndProduction() {
        let engine = makeEngine()
        let millOrigin = firstValidOrigin(engine: engine, kind: .mill)
        XCTAssertNil(engine.placeBuilding(kind: .mill, origin: millOrigin, rotation: 0))
        let millID = engine.state.buildings.first { $0.kind == .mill }!.id
        finishImmediately(engine, buildingID: millID)
        if let index = engine.state.buildingIndex(id: millID) {
            engine.state.buildings[index].inputBuffer.add(.wheat, 8)
        }

        engine.tick(realDelta: 1)
        XCTAssertFalse(engine.state.building(id: millID)?.workerIDs.isEmpty ?? true)
        let progressBeforePause = engine.state.building(id: millID)?.productionProgress ?? 0
        engine.tick(realDelta: 8)
        XCTAssertGreaterThan(engine.state.building(id: millID)?.productionProgress ?? 0, progressBeforePause)

        XCTAssertTrue(engine.pauseWorkplace(buildingID: millID))
        XCTAssertTrue(engine.state.building(id: millID)?.workerIDs.isEmpty == true)
        let pausedProgress = engine.state.building(id: millID)?.productionProgress ?? -1
        let flourBefore = (engine.state.building(id: millID)?.outputBuffer.amount(of: .flour) ?? 0)
            + engine.state.castleStorage.amount(of: .flour)
        engine.tick(realDelta: 12)
        XCTAssertEqual(engine.state.building(id: millID)?.productionProgress ?? -2, pausedProgress, accuracy: 0.0001)
        XCTAssertEqual(
            (engine.state.building(id: millID)?.outputBuffer.amount(of: .flour) ?? 0) + engine.state.castleStorage.amount(of: .flour),
            flourBefore
        )
        XCTAssertTrue(engine.state.building(id: millID)?.workerIDs.isEmpty == true)

        XCTAssertTrue(engine.resumeWorkplace(buildingID: millID))
        XCTAssertFalse(engine.state.building(id: millID)?.isPaused ?? true)
        engine.tick(realDelta: 1)
        XCTAssertFalse(engine.state.building(id: millID)?.workerIDs.isEmpty ?? true)
        let resumedProgress = engine.state.building(id: millID)?.productionProgress ?? 0
        engine.tick(realDelta: 10)
        let flourAfter = (engine.state.building(id: millID)?.outputBuffer.amount(of: .flour) ?? 0)
            + engine.state.castleStorage.amount(of: .flour)
        XCTAssertTrue(
            (engine.state.building(id: millID)?.productionProgress ?? 0) > resumedProgress || flourAfter > flourBefore,
            "resumed mill should produce again"
        )
    }

    func testOldSavesWithoutPausedFlagDefaultToRunning() throws {
        let engine = makeEngine()
        let millOrigin = firstValidOrigin(engine: engine, kind: .mill)
        XCTAssertNil(engine.placeBuilding(kind: .mill, origin: millOrigin, rotation: 0))
        let data = try engine.exportJSON()
        var json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        var buildings = json["buildings"] as! [[String: Any]]
        for i in buildings.indices {
            buildings[i].removeValue(forKey: "isPaused")
        }
        json["buildings"] = buildings
        let stripped = try JSONSerialization.data(withJSONObject: json)
        let decoded = try Persistence.decode(stripped)
        XCTAssertTrue(decoded.buildings.allSatisfy { $0.isPaused == false })
        XCTAssertEqual(decoded.buildings.first { $0.kind == .mill }?.isPaused, false)
    }

    func testPausedFlagSurvivesSaveRoundTrip() throws {
        let engine = makeEngine()
        let millOrigin = firstValidOrigin(engine: engine, kind: .mill)
        XCTAssertNil(engine.placeBuilding(kind: .mill, origin: millOrigin, rotation: 0))
        let millID = engine.state.buildings.first { $0.kind == .mill }!.id
        finishImmediately(engine, buildingID: millID)
        XCTAssertTrue(engine.pauseWorkplace(buildingID: millID))
        let restored = GameEngine()
        try restored.importJSON(try engine.exportJSON())
        XCTAssertEqual(restored.state.building(id: millID)?.isPaused, true)
        XCTAssertTrue(restored.state.building(id: millID)?.workerIDs.isEmpty == true)
    }
}
