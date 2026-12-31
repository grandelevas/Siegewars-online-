import XCTest
@testable import SiegeWarsCore

final class PopulationHousingTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func firstPlainsOrigin(engine: GameEngine, kind: BuildingKind) -> GridPoint {
        let mask = engine.state.carrierBlockedMask()
        let start = carrierStart(engine: engine, mask: mask)
        var best: GridPoint?
        var bestDistance = Int.max
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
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
        XCTFail("No valid origin for \(kind)")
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

    func finishConstruction(_ engine: GameEngine, kind: BuildingKind) {
        let origin = firstPlainsOrigin(engine: engine, kind: kind)
        XCTAssertNil(engine.placeBuilding(kind: kind, origin: origin, rotation: 0))
        guard let id = engine.state.buildings.first(where: { $0.kind == kind && !$0.isOperational })?.id,
              let index = engine.state.buildingIndex(id: id) else {
            XCTFail("\(kind) should be placed")
            return
        }
        engine.state.buildings[index].deliveredPlanks = engine.state.buildings[index].neededPlanks
        engine.state.buildings[index].deliveredStone = engine.state.buildings[index].neededStone
        Simulation.finishConstruction(&engine.state, index: index)
        XCTAssertTrue(engine.state.buildings.contains { $0.kind == kind && $0.isOperational }, "\(kind) should finish")
    }

    func testCompletingHouseImmediatelySpawnsVillagersUpToHousingCap() {
        let engine = makeEngine()
        XCTAssertEqual(engine.state.people.count, Catalog.startingCivilians)
        finishConstruction(engine, kind: .largeHouse)

        XCTAssertEqual(engine.state.civilianCap, 56)
        XCTAssertEqual(engine.state.people.count, 56)
        XCTAssertEqual(engine.state.soldiers.count, 0)
        XCTAssertTrue(engine.state.people.suffix(from: Catalog.startingCivilians).allSatisfy(\.isIdleCivilian))
        XCTAssertEqual(engine.state.freeCarrierCount, engine.state.people.count - engine.state.assignedWorkerCount)
    }

    func testLoadingSaveBelowHousingCapTopsUpMissingVillagers() throws {
        let engine = makeEngine()
        finishConstruction(engine, kind: .largeHouse)
        XCTAssertEqual(engine.state.people.count, 56)

        engine.state.people = Array(engine.state.people.prefix(10))
        XCTAssertEqual(engine.state.people.count, 10)
        XCTAssertEqual(engine.state.civilianCap, 56)

        let data = try engine.exportJSON()
        let restored = GameEngine()
        try restored.importJSON(data)

        XCTAssertEqual(restored.state.civilianCap, 56)
        XCTAssertEqual(restored.state.people.count, 56)
        XCTAssertEqual(restored.state.soldiers.count, engine.state.soldiers.count)
        XCTAssertGreaterThanOrEqual(restored.state.freeCarrierCount, 40)
        XCTAssertEqual(restored.state.assignedWorkerCount + restored.state.freeCarrierCount, 56)
    }

    func testHUDPeopleStatIsAssignedWorkersOverTotalPopulation() throws {
        let engine = makeEngine()
        finishConstruction(engine, kind: .woodcutter)
        finishConstruction(engine, kind: .largeHouse)
        engine.tick(realDelta: 1)

        XCTAssertEqual(engine.state.people.count, 56)
        XCTAssertEqual(engine.state.civilianCap, 56)
        XCTAssertEqual(
            engine.state.assignedWorkerCount + engine.state.freeCarrierCount,
            engine.state.people.count
        )

        let woodcutter = engine.state.buildings.first { $0.kind == .woodcutter && $0.isOperational }!
        XCTAssertEqual(woodcutter.workerIDs.count, 1)
        XCTAssertEqual(engine.state.assignedWorkerCount, 1)
        XCTAssertEqual(engine.state.freeCarrierCount, 55)

        for i in engine.state.people.indices {
            engine.state.people[i].profession = .woodcutter
            engine.state.people[i].buildingID = woodcutter.id
        }
        XCTAssertEqual(engine.state.assignedWorkerCount, 56)
        XCTAssertEqual(engine.state.freeCarrierCount, 0)
        XCTAssertEqual(engine.state.assignedWorkerCount, engine.state.people.count)

        let hud = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("SiegeWarsOnline/UI/RootView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(hud.contains("Ludzie \\(state.assignedWorkerCount)/\\(state.people.count)"))
        XCTAssertFalse(hud.contains("Ludzie \\(state.people.count)/\\(max(state.civilianCap, state.people.count))"))
    }

    func testSoldiersDoNotConsumeCivilianHousingSlots() {
        let engine = makeEngine()
        finishConstruction(engine, kind: .largeHouse)
        engine.state.soldiers = [Soldier(id: 1, kind: .swordsman)]
        engine.tick(realDelta: 1)
        XCTAssertEqual(engine.state.people.count, 56)
        XCTAssertEqual(engine.state.soldiers.count, 1)
        XCTAssertEqual(engine.state.civilianCap, 56)
    }
}
