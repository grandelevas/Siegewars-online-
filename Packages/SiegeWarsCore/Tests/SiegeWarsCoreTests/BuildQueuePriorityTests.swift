import XCTest
@testable import SiegeWarsCore

final class BuildQueuePriorityTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func firstValidOrigin(engine: GameEngine, kind: BuildingKind, excluding: Set<GridPoint> = []) -> GridPoint {
        reachableOrigin(engine: engine, kind: kind, excluding: excluding)
    }

    func reachableOrigin(engine: GameEngine, kind: BuildingKind, excluding: Set<GridPoint> = []) -> GridPoint {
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
        XCTAssertEqual(Set(engine.buildQueue().map(\.buildPriority)).count, engine.buildQueue().count)
    }

    func testMoveUpAndMoveDownShiftExactlyOneSlotWithThreeSites() {
        let engine = makeEngine()
        let kinds: [BuildingKind] = [.smallHouse, .mill, .woodcutter]
        var occupied: Set<GridPoint> = []
        for kind in kinds {
            let origin = firstValidOrigin(engine: engine, kind: kind, excluding: occupied)
            XCTAssertNil(engine.placeBuilding(kind: kind, origin: origin, rotation: 0))
            occupied.formUnion(engine.state.buildings.flatMap(\.tiles))
        }

        let start = engine.buildQueue().map(\.id)
        XCTAssertEqual(start.count, 3)
        let first = start[0]
        let second = start[1]
        let third = start[2]
        let buildingCount = engine.state.buildings.count

        XCTAssertTrue(engine.moveBuildUp(buildingID: third))
        XCTAssertEqual(engine.buildQueue().map(\.id), [first, third, second])
        XCTAssertEqual(engine.state.buildings.count, buildingCount)

        XCTAssertTrue(engine.moveBuildUp(buildingID: third))
        XCTAssertEqual(engine.buildQueue().map(\.id), [third, first, second])

        XCTAssertTrue(engine.moveBuildDown(buildingID: third))
        XCTAssertEqual(engine.buildQueue().map(\.id), [first, third, second])

        XCTAssertTrue(engine.moveBuildDown(buildingID: first))
        XCTAssertEqual(engine.buildQueue().map(\.id), [third, first, second])

        XCTAssertFalse(engine.moveBuildUp(buildingID: third))
        XCTAssertFalse(engine.moveBuildDown(buildingID: second))
        XCTAssertEqual(engine.buildQueue().map(\.id), [third, first, second])

        XCTAssertTrue(engine.jumpBuildToFront(buildingID: second))
        XCTAssertEqual(engine.buildQueue().map(\.id).first, second)
        XCTAssertEqual(engine.buildQueue().map(\.id), [second, third, first])
        XCTAssertEqual(Set(engine.buildQueue().map(\.id)), Set(start))
        XCTAssertEqual(engine.state.buildings.count, buildingCount)
        XCTAssertEqual(Set(engine.buildQueue().map(\.buildPriority)).count, 3)
        XCTAssertEqual(engine.buildQueue().map(\.buildPriority), [3, 2, 1])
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

    func testRepeatedQueueChangesPreserveBuildingsMaterialsAndProgress() {
        let engine = makeEngine()
        let kinds: [BuildingKind] = [.smallHouse, .mill, .woodcutter]
        var occupied: Set<GridPoint> = []
        for kind in kinds {
            let origin = firstValidOrigin(engine: engine, kind: kind, excluding: occupied)
            XCTAssertNil(engine.placeBuilding(kind: kind, origin: origin, rotation: 0))
            occupied.formUnion(engine.state.buildings.flatMap(\.tiles))
        }

        let queued = engine.buildQueue()
        XCTAssertEqual(queued.count, kinds.count)
        for (offset, building) in queued.enumerated() {
            guard let index = engine.state.buildingIndex(id: building.id) else {
                XCTFail("queued building \(building.id) missing")
                continue
            }
            engine.state.buildings[index].deliveredPlanks = min(2 + offset, engine.state.buildings[index].neededPlanks)
            engine.state.buildings[index].deliveredStone = min(1 + offset, engine.state.buildings[index].neededStone)
            engine.state.buildings[index].progress = 0.15 * Double(offset + 1)
        }

        let snapshot = constructionSnapshot(engine)
        XCTAssertEqual(snapshot.count, engine.state.buildings.count)

        for _ in 0..<8 {
            let ids = engine.buildQueue().map(\.id)
            XCTAssertTrue(engine.raiseBuildPriority(buildingID: ids.last!))
            XCTAssertTrue(engine.lowerBuildPriority(buildingID: ids.first!))
            XCTAssertTrue(engine.jumpBuildToFront(buildingID: ids[1]))
            XCTAssertTrue(engine.setHighBuildPriority(buildingID: ids.last!))
            XCTAssertTrue(engine.setBuildPriority(buildingID: ids.first!, priority: 3))
            assertConstructionPreserved(engine, snapshot: snapshot)
        }

        XCTAssertEqual(Set(engine.buildQueue().map(\.id)), Set(snapshot.filter { $0.phase == .constructing || $0.phase == .upgrading }.map(\.id)))
        XCTAssertEqual(engine.state.buildings.map(\.id).sorted(), snapshot.map(\.id).sorted())
    }

    func testQueueMutationsNeverCancelConstruction() {
        let engine = makeEngine()
        let house = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: house, rotation: 0))
        let occupied = Set(engine.state.buildings.flatMap(\.tiles))
        let mill = firstValidOrigin(engine: engine, kind: .mill, excluding: occupied)
        XCTAssertNil(engine.placeBuilding(kind: .mill, origin: mill, rotation: 0))

        let houseID = engine.state.buildings.first { $0.kind == .smallHouse }!.id
        let millID = engine.state.buildings.first { $0.kind == .mill }!.id
        if let index = engine.state.buildingIndex(id: millID) {
            engine.state.buildings[index].deliveredPlanks = 3
            engine.state.buildings[index].deliveredStone = 2
            engine.state.buildings[index].progress = 0.42
        }

        let beforeCount = engine.state.buildings.count
        let storageBefore = engine.state.castleStorage.amount(of: .planks) + engine.state.castleStorage.amount(of: .stone)

        XCTAssertTrue(engine.raiseBuildPriority(buildingID: millID))
        XCTAssertTrue(engine.lowerBuildPriority(buildingID: millID))
        XCTAssertTrue(engine.jumpBuildToFront(buildingID: millID))
        XCTAssertTrue(engine.setHighBuildPriority(buildingID: houseID))
        XCTAssertTrue(engine.setBuildPriority(buildingID: millID, priority: 9))

        XCTAssertEqual(engine.state.buildings.count, beforeCount)
        XCTAssertNotNil(engine.state.building(id: houseID))
        XCTAssertNotNil(engine.state.building(id: millID))
        XCTAssertEqual(engine.state.building(id: millID)?.phase, .constructing)
        XCTAssertEqual(engine.state.building(id: millID)?.deliveredPlanks, 3)
        XCTAssertEqual(engine.state.building(id: millID)?.deliveredStone, 2)
        XCTAssertEqual(engine.state.building(id: millID)?.progress ?? -1, 0.42, accuracy: 0.0001)
        XCTAssertEqual(
            engine.state.castleStorage.amount(of: .planks) + engine.state.castleStorage.amount(of: .stone),
            storageBefore,
            "priority changes must not refund materials the way cancelConstruction does"
        )
        XCTAssertTrue(engine.buildQueue().contains { $0.id == millID })
        XCTAssertTrue(engine.buildQueue().contains { $0.id == houseID })
    }

    func testMovingHouseToFrontDeliversMaterialsAndStartsConstructionFirst() {
        let engine = makeEngine()
        let mill = firstValidOrigin(engine: engine, kind: .mill)
        XCTAssertNil(engine.placeBuilding(kind: .mill, origin: mill, rotation: 0))
        let occupied = Set(engine.state.buildings.flatMap(\.tiles))
        let house = firstValidOrigin(engine: engine, kind: .smallHouse, excluding: occupied)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: house, rotation: 0))

        let millID = engine.state.buildings.first { $0.kind == .mill }!.id
        let houseID = engine.state.buildings.first { $0.kind == .smallHouse }!.id
        XCTAssertEqual(engine.buildQueue().map(\.id), [millID, houseID])
        XCTAssertTrue(engine.jumpBuildToFront(buildingID: houseID))
        XCTAssertEqual(engine.buildQueue().map(\.id), [houseID, millID])

        var houseReceivedFirst = false
        for _ in 0..<400 {
            engine.tick(realDelta: 1)
            let houseBuilding = engine.state.building(id: houseID)!
            let millBuilding = engine.state.building(id: millID)!
            let houseDelivered = houseBuilding.deliveredPlanks + houseBuilding.deliveredStone
            let millDelivered = millBuilding.deliveredPlanks + millBuilding.deliveredStone
            if houseDelivered > 0 {
                houseReceivedFirst = true
                XCTAssertEqual(millDelivered, 0, "mill must wait while the #1 house still needs materials that are in stock")
                break
            }
            XCTAssertEqual(millDelivered, 0, "lower-priority mill should not receive materials before the #1 house")
        }
        XCTAssertTrue(houseReceivedFirst, "house at #1 should receive materials")

        var houseStarted = false
        for _ in 0..<900 {
            engine.tick(realDelta: 1)
            let houseBuilding = engine.state.building(id: houseID)!
            let millBuilding = engine.state.building(id: millID)!
            if houseBuilding.progress > 0 || houseBuilding.phase == .active {
                houseStarted = true
                XCTAssertEqual(millBuilding.progress, 0, accuracy: 0.0001)
                XCTAssertEqual(millBuilding.phase, .constructing)
                break
            }
            if !houseBuilding.materialsReady {
                XCTAssertEqual(
                    millBuilding.deliveredPlanks + millBuilding.deliveredStone,
                    0,
                    "materials keep flowing to the #1 house until it is ready to build"
                )
            }
        }
        XCTAssertTrue(houseStarted, "builders should start the #1 house after materials arrive")
        XCTAssertGreaterThan(
            (engine.state.building(id: houseID)?.deliveredPlanks ?? 0) + (engine.state.building(id: houseID)?.deliveredStone ?? 0),
            0
        )
    }

    func testFirstQueuedSiteStillWinsWhenPrioritiesWereNeverEdited() {
        let engine = makeEngine()
        let house = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: house, rotation: 0))
        let occupied = Set(engine.state.buildings.flatMap(\.tiles))
        let mill = firstValidOrigin(engine: engine, kind: .mill, excluding: occupied)
        XCTAssertNil(engine.placeBuilding(kind: .mill, origin: mill, rotation: 0))
        let houseID = engine.state.buildings.first { $0.kind == .smallHouse }!.id
        let millID = engine.state.buildings.first { $0.kind == .mill }!.id
        XCTAssertEqual(engine.buildQueue().first?.id, houseID)

        var houseGotMaterials = false
        for _ in 0..<400 {
            engine.tick(realDelta: 1)
            let houseDelivered = (engine.state.building(id: houseID)?.deliveredPlanks ?? 0)
                + (engine.state.building(id: houseID)?.deliveredStone ?? 0)
            let millDelivered = (engine.state.building(id: millID)?.deliveredPlanks ?? 0)
                + (engine.state.building(id: millID)?.deliveredStone ?? 0)
            if houseDelivered > 0 {
                houseGotMaterials = true
                XCTAssertEqual(millDelivered, 0)
                break
            }
            XCTAssertEqual(millDelivered, 0)
        }
        XCTAssertTrue(houseGotMaterials)
    }

    func testMissingStockForTopSiteDoesNotBlockAvailableMaterialsOrWarehouseFlow() {
        let engine = makeEngine()
        let house = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: house, rotation: 0))
        let houseID = engine.state.buildings.first { $0.kind == .smallHouse }!.id
        engine.state.castleStorage = Inventory([.planks: 40, .bread: 20, .meat: 10, .fish: 10])
        XCTAssertEqual(engine.state.castleStorage.amount(of: .stone), 0)

        var deliveredPlanks = false
        for _ in 0..<400 {
            engine.tick(realDelta: 1)
            if (engine.state.building(id: houseID)?.deliveredPlanks ?? 0) > 0 {
                deliveredPlanks = true
                break
            }
        }
        XCTAssertTrue(deliveredPlanks, "available planks should still reach the #1 house when stone is missing")
        XCTAssertEqual(engine.state.building(id: houseID)?.deliveredStone, 0)
        XCTAssertFalse(engine.state.carrierTasks.contains { $0.purpose == .construction && $0.good == .stone })
        XCTAssertFalse(engine.state.haulQueue.contains { $0.purpose == .construction && $0.good == .stone })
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

    private struct ConstructionRecord: Equatable {
        var id: Int
        var phase: BuildingPhase
        var deliveredPlanks: Int
        var deliveredStone: Int
        var progress: Double
        var origin: GridPoint
    }

    private func constructionSnapshot(_ engine: GameEngine) -> [ConstructionRecord] {
        engine.state.buildings
            .map {
                ConstructionRecord(
                    id: $0.id,
                    phase: $0.phase,
                    deliveredPlanks: $0.deliveredPlanks,
                    deliveredStone: $0.deliveredStone,
                    progress: $0.progress,
                    origin: $0.origin
                )
            }
            .sorted { $0.id < $1.id }
    }

    private func assertConstructionPreserved(_ engine: GameEngine, snapshot: [ConstructionRecord]) {
        XCTAssertEqual(engine.state.buildings.count, snapshot.count)
        XCTAssertEqual(engine.state.buildings.map(\.id).sorted(), snapshot.map(\.id))
        for record in snapshot {
            guard let building = engine.state.building(id: record.id) else {
                XCTFail("building \(record.id) disappeared after a queue change")
                continue
            }
            XCTAssertEqual(building.phase, record.phase)
            XCTAssertEqual(building.deliveredPlanks, record.deliveredPlanks)
            XCTAssertEqual(building.deliveredStone, record.deliveredStone)
            XCTAssertEqual(building.progress, record.progress, accuracy: 0.0001)
            XCTAssertEqual(building.origin, record.origin)
        }
    }
}
