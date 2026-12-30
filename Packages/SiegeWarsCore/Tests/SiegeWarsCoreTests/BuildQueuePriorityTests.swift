import XCTest
@testable import SiegeWarsCore

final class BuildQueuePriorityTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func firstValidOrigin(engine: GameEngine, kind: BuildingKind, excluding: Set<GridPoint> = []) -> GridPoint {
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                if excluding.contains(origin) { continue }
                if Placement.validate(kind: kind, origin: origin, rotation: 0, state: engine.state) == nil {
                    return origin
                }
            }
        }
        XCTFail("No valid origin for \(kind)")
        return GridPoint(0, 0)
    }

    func testQueueOrdersByPriorityThenBuildOrder() {
        let engine = makeEngine()
        let house = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: house, rotation: 0))
        var occupied = Set(engine.state.buildings.flatMap(\.tiles))
        occupied.insert(house)
        let mill = firstValidOrigin(engine: engine, kind: .mill, excluding: occupied)
        XCTAssertNil(engine.placeBuilding(kind: .mill, origin: mill, rotation: 0))

        let houseID = engine.state.buildings.first { $0.kind == .smallHouse }!.id
        let millID = engine.state.buildings.first { $0.kind == .mill }!.id
        XCTAssertEqual(engine.buildQueue().map(\.id), [houseID, millID])

        XCTAssertTrue(engine.jumpBuildToFront(buildingID: millID))
        XCTAssertEqual(engine.buildQueue().map(\.id), [millID, houseID])
        XCTAssertGreaterThan(
            engine.state.building(id: millID)!.buildPriority,
            engine.state.building(id: houseID)!.buildPriority
        )

        XCTAssertTrue(engine.lowerBuildPriority(buildingID: millID))
        XCTAssertEqual(engine.buildQueue().first?.id, houseID)
        XCTAssertTrue(engine.raiseBuildPriority(buildingID: millID))
        XCTAssertEqual(engine.buildQueue().first?.id, millID)
    }

    func testHighPrioritySiteReceivesConstructionHaulsFirst() {
        let engine = makeEngine()
        let house = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: house, rotation: 0))
        let occupied = Set(engine.state.buildings.flatMap(\.tiles))
        let mill = firstValidOrigin(engine: engine, kind: .mill, excluding: occupied)
        XCTAssertNil(engine.placeBuilding(kind: .mill, origin: mill, rotation: 0))
        let millID = engine.state.buildings.first { $0.kind == .mill }!.id
        XCTAssertTrue(engine.setHighBuildPriority(buildingID: millID))

        engine.tick(realDelta: 1)
        let construction = engine.state.haulQueue.filter { $0.purpose == .construction }
            + engine.state.carrierTasks.compactMap { task -> HaulRequest? in
                guard task.purpose == .construction else { return nil }
                return HaulRequest(
                    id: task.requestID ?? 0,
                    good: task.good ?? .planks,
                    amount: task.amount,
                    fromBuildingID: task.fromBuildingID,
                    toBuildingID: task.toBuildingID,
                    purpose: .construction,
                    createdTick: 0
                )
            }
        XCTAssertFalse(construction.isEmpty)
        let assigned = engine.state.carrierTasks.filter { $0.purpose == .construction }
        XCTAssertFalse(assigned.isEmpty)
        XCTAssertTrue(assigned.contains { $0.toBuildingID == millID }, "carriers should start on the high-priority mill")
        let millHauls = assigned.filter { $0.toBuildingID == millID }.count
        let houseID = engine.state.buildings.first { $0.kind == .smallHouse }!.id
        let houseHauls = assigned.filter { $0.toBuildingID == houseID }.count
        XCTAssertGreaterThanOrEqual(millHauls, houseHauls)
    }

    func testBuildersAdvanceHighPrioritySiteBeforeLowerOnes() {
        let engine = makeEngine()
        let house = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: house, rotation: 0))
        let occupied = Set(engine.state.buildings.flatMap(\.tiles))
        let mill = firstValidOrigin(engine: engine, kind: .mill, excluding: occupied)
        XCTAssertNil(engine.placeBuilding(kind: .mill, origin: mill, rotation: 0))

        let houseID = engine.state.buildings.first { $0.kind == .smallHouse }!.id
        let millID = engine.state.buildings.first { $0.kind == .mill }!.id
        if let houseIndex = engine.state.buildingIndex(id: houseID) {
            engine.state.buildings[houseIndex].deliveredPlanks = engine.state.buildings[houseIndex].neededPlanks
            engine.state.buildings[houseIndex].deliveredStone = engine.state.buildings[houseIndex].neededStone
        }
        if let millIndex = engine.state.buildingIndex(id: millID) {
            engine.state.buildings[millIndex].deliveredPlanks = engine.state.buildings[millIndex].neededPlanks
            engine.state.buildings[millIndex].deliveredStone = engine.state.buildings[millIndex].neededStone
        }
        XCTAssertTrue(engine.jumpBuildToFront(buildingID: millID))
        for i in engine.state.people.indices.dropFirst(2) {
            engine.state.people[i].buildingID = engine.state.castle?.id
        }

        engine.tick(realDelta: 8)
        let millProgress = engine.state.building(id: millID)?.progress ?? 0
        let houseProgress = engine.state.building(id: houseID)?.progress ?? 0
        XCTAssertGreaterThan(millProgress, 0)
        XCTAssertEqual(houseProgress, 0, accuracy: 0.0001, "lower-priority house waits while the mill holds the builders")
        XCTAssertGreaterThan(millProgress, houseProgress)
    }

    func testBuiltCountSeparatesFinishedAndConstructing() {
        let engine = makeEngine()
        let origin = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: origin, rotation: 0))
        let counts = BuildQueue.builtCount(of: .smallHouse, in: engine.state)
        XCTAssertEqual(counts.built, 0)
        XCTAssertEqual(counts.constructing, 1)
        XCTAssertEqual(BuildQueue.builtCount(of: .castle, in: engine.state).built, 1)
    }

    func testOldSavesWithoutPriorityStillDecode() throws {
        let engine = makeEngine()
        let data = try engine.exportJSON()
        var json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        var buildings = json["buildings"] as! [[String: Any]]
        for i in buildings.indices {
            buildings[i].removeValue(forKey: "buildPriority")
        }
        json["buildings"] = buildings
        let stripped = try JSONSerialization.data(withJSONObject: json)
        let decoded = try Persistence.decode(stripped)
        XCTAssertEqual(decoded.castle?.buildPriority, 0)
    }
}
