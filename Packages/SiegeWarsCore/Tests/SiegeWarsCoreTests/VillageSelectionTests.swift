import XCTest
@testable import SiegeWarsCore

final class VillageSelectionTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func firstValidOrigin(engine: GameEngine, kind: BuildingKind) -> GridPoint {
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                if Placement.validate(kind: kind, origin: origin, rotation: 0, state: engine.state) == nil {
                    return origin
                }
            }
        }
        XCTFail("No origin for \(kind)")
        return GridPoint(0, 0)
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

    func testNightTapOnBuildingWithRestingWorkersSelectsTheBuilding() {
        let engine = makeEngine()
        let origin = firstValidOrigin(engine: engine, kind: .woodcutter)
        XCTAssertNil(engine.placeBuilding(kind: .woodcutter, origin: origin, rotation: 0))
        let woodcutterID = engine.state.buildings.first { $0.kind == .woodcutter }!.id
        finishImmediately(engine, buildingID: woodcutterID)
        engine.tick(realDelta: 2)

        engine.state.gameTime = DayNightCycle.daySeconds + 20
        engine.tick(realDelta: 1)
        XCTAssertTrue(VillageLife.civiliansAreSleeping(at: engine.state.gameTime))

        guard let woodcutter = engine.state.building(id: woodcutterID) else {
            return XCTFail("woodcutter missing")
        }
        let workers = engine.state.people.filter { $0.buildingID == woodcutter.id }
        XCTAssertFalse(workers.isEmpty)
        for worker in workers {
            XCTAssertEqual(Int(worker.x.rounded()), woodcutter.center.x)
            XCTAssertEqual(Int(worker.y.rounded()), woodcutter.center.y)
            XCTAssertTrue(VillageSelection.isIndoor(worker, state: engine.state))
        }

        for tile in woodcutter.tiles {
            XCTAssertEqual(
                VillageSelection.resolve(tile: tile, state: engine.state),
                .building(woodcutter.id),
                "night tap on \(tile) must select the building, not a resting worker"
            )
        }

        let field = Heightfield3D.Field(map: engine.state.map)
        let focusX = Heightfield3D.worldX(gridX: Double(woodcutter.center.x) + 0.5)
        let focusZ = Heightfield3D.worldZ(gridY: Double(woodcutter.center.y) + 0.5)
        let focusY = Camera3DMath.safeLookAtY(
            field.height(gridX: Double(woodcutter.center.x) + 0.5, gridY: Double(woodcutter.center.y) + 0.5)
        )
        let hit = MapPicking.pickVillage(
            viewX: 422,
            viewY: 196.5,
            viewWidth: 844,
            viewHeight: 393,
            pose: Camera3DMath.startingPose(focusX: focusX, focusZ: focusZ),
            focusY: focusY,
            state: engine.state,
            field: field
        )
        XCTAssertEqual(hit?.buildingID, woodcutter.id)
        XCTAssertNil(hit?.hunterID)
        XCTAssertEqual(
            VillageSelection.resolve(tile: hit?.tile ?? woodcutter.center, state: engine.state),
            .building(woodcutter.id)
        )
    }

    func testDayTapOnOccupiedBuildingStillSelectsTheBuilding() {
        let engine = makeEngine()
        let origin = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: origin, rotation: 0))
        let houseID = engine.state.buildings.first { $0.kind == .smallHouse }!.id
        finishImmediately(engine, buildingID: houseID)
        engine.tick(realDelta: 1)
        guard let house = engine.state.building(id: houseID) else {
            return XCTFail("house missing")
        }
        XCTAssertEqual(VillageSelection.resolve(tile: house.center, state: engine.state), .building(house.id))
    }
}
