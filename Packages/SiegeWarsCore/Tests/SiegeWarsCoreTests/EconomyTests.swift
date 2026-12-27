import XCTest
@testable import SiegeWarsCore

final class EconomyTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func firstPlainsOrigin(engine: GameEngine, kind: BuildingKind, rotation: Int = 0) -> GridPoint {
        let mask = engine.state.carrierBlockedMask()
        let castle = carrierStart(engine: engine, mask: mask)
        var best: GridPoint?
        var bestDistance = Int.max
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                guard Placement.validate(kind: kind, origin: origin, rotation: rotation, state: engine.state) == nil else { continue }
                let size = Catalog.definition(for: kind).footprint.rotated(rotation)
                let center = GridPoint(origin.x + size.width / 2, origin.y + size.height / 2)
                guard Pathfinding.findPath(from: castle, to: center, map: engine.state.map, blockedMask: mask, allowGoalBlocked: true) != nil else { continue }
                let distance = castle.manhattan(to: origin)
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

    func finishConstruction(_ engine: GameEngine, kind: BuildingKind) {
        let origin = firstPlainsOrigin(engine: engine, kind: kind)
        XCTAssertNil(engine.placeBuilding(kind: kind, origin: origin, rotation: 0))
        engine.skipOffline(hours: 2)
        XCTAssertTrue(engine.state.buildings.contains { $0.kind == kind && $0.isOperational }, "\(kind) should finish")
    }

    func testCastleLocksMapAndGrantsStarters() {
        let engine = GameEngine(state: .newGame(seed: 7))
        engine.rerollMap()
        let origin = MapGenerator.firstValidCastleOrigin(on: engine.state.map, occupied: { _ in false })!
        XCTAssertNil(engine.placeCastle(at: origin))
        XCTAssertTrue(engine.state.mapLocked)
        XCTAssertEqual(engine.state.people.count, Catalog.startingCivilians)
        XCTAssertGreaterThan(engine.state.castleStorage.amount(of: .planks), 0)
        engine.rerollMap()
        XCTAssertTrue(engine.state.mapLocked)
    }

    func testConstructionCancelRefundsDeliveredMaterials() {
        let engine = makeEngine()
        let origin = firstPlainsOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: origin, rotation: 0))
        engine.tick(realDelta: 30)
        let building = engine.state.buildings.first { $0.kind == .smallHouse }!
        let delivered = building.deliveredPlanks + building.deliveredStone
        let before = engine.state.castleStorage.amount(of: .planks) + engine.state.castleStorage.amount(of: .stone)
        engine.cancelConstruction(buildingID: building.id)
        let after = engine.state.castleStorage.amount(of: .planks) + engine.state.castleStorage.amount(of: .stone)
        XCTAssertEqual(after, before + delivered)
        XCTAssertFalse(engine.state.buildings.contains { $0.kind == .smallHouse })
    }

    func testWoodAndStoneEconomyProducesGoods() {
        let engine = makeEngine()
        finishConstruction(engine, kind: .woodcutter)
        finishConstruction(engine, kind: .sawmill)
        finishConstruction(engine, kind: .quarry)
        engine.skipOffline(hours: 1)
        let logs = engine.state.castleStorage.amount(of: .logs)
            + engine.state.buildings.reduce(0) { $0 + $1.outputBuffer.amount(of: .logs) + $1.inputBuffer.amount(of: .logs) }
        let planks = engine.state.castleStorage.amount(of: .planks)
        let stone = engine.state.castleStorage.amount(of: .stone)
            + engine.state.buildings.reduce(0) { $0 + $1.outputBuffer.amount(of: .stone) }
        XCTAssertGreaterThan(logs + planks, 0)
        XCTAssertGreaterThan(stone, 0)
    }

    func testWarehouseHasNoStorageCap() {
        let engine = makeEngine()
        finishConstruction(engine, kind: .woodcutter)
        engine.state.castleStorage = Inventory([.planks: 5000])
        let beforeLogs = engine.state.castleStorage.amount(of: .logs)
            + engine.state.buildings.reduce(0) { $0 + $1.outputBuffer.amount(of: .logs) }
        engine.skipOffline(hours: 0.2)
        let afterLogs = engine.state.castleStorage.amount(of: .logs)
            + engine.state.buildings.reduce(0) { $0 + $1.outputBuffer.amount(of: .logs) }
        XCTAssertGreaterThan(engine.state.castleStorage.total, 1000)
        XCTAssertGreaterThanOrEqual(afterLogs, beforeLogs)
        XCTAssertGreaterThan(engine.state.castleStorage.amount(of: .planks), 1000)
    }

    func testHouseGrowsPopulationWhenFed() {
        let engine = makeEngine()
        let before = engine.state.people.count
        finishConstruction(engine, kind: .smallHouse)
        engine.skipOffline(hours: 0.2)
        XCTAssertGreaterThan(engine.state.people.count, before)
        XCTAssertEqual(engine.state.civilianCap, 10)
        XCTAssertLessThanOrEqual(engine.state.people.count, engine.state.civilianCap)
    }

    func testHungerLowersEfficiencyWithoutKilling() {
        let engine = makeEngine()
        engine.state.castleStorage = Inventory([.planks: 10, .stone: 10])
        engine.skipOffline(hours: 5)
        XCTAssertEqual(engine.state.people.count, Catalog.startingCivilians)
        XCTAssertGreaterThan(engine.state.people[0].missedMeals, 0)
        XCTAssertEqual(Catalog.hungerEfficiency(missedMeals: 1), 0.75)
        XCTAssertEqual(Catalog.hungerEfficiency(missedMeals: 4), 0.25)
    }

    func testExperienceLevels() {
        XCTAssertEqual(Catalog.experienceLevel(workSeconds: 0), 1)
        XCTAssertEqual(Catalog.experienceLevel(workSeconds: 7 * 24 * 3600), 2)
        XCTAssertEqual(Catalog.experienceSpeedMultiplier(level: 5), 1.4)
    }

    func testPersistenceRoundTrip() throws {
        let engine = makeEngine()
        finishConstruction(engine, kind: .woodcutter)
        let data = try engine.exportJSON()
        let restored = GameEngine()
        try restored.importJSON(data)
        XCTAssertEqual(restored.state.buildings.count, engine.state.buildings.count)
        XCTAssertEqual(restored.state.castleStorage, engine.state.castleStorage)
        XCTAssertEqual(restored.state.map.seed, engine.state.map.seed)
    }

    func testDemolitionRefundsHalf() {
        let engine = makeEngine()
        finishConstruction(engine, kind: .smallHouse)
        let house = engine.state.buildings.first { $0.kind == .smallHouse }!
        let planksBefore = engine.state.castleStorage.amount(of: .planks)
        XCTAssertTrue(engine.demolish(buildingID: house.id))
        engine.skipOffline(hours: 1)
        XCTAssertFalse(engine.state.buildings.contains { $0.id == house.id })
        XCTAssertGreaterThanOrEqual(engine.state.castleStorage.amount(of: .planks), planksBefore + house.investedPlanks / 2)
    }
}
