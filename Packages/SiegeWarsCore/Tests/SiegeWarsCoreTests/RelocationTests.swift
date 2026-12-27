import XCTest
@testable import SiegeWarsCore

final class RelocationTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func firstValidOrigin(
        engine: GameEngine,
        kind: BuildingKind,
        rotation: Int = 0,
        excluding: GridPoint? = nil
    ) -> GridPoint {
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                if origin == excluding { continue }
                if Placement.validate(kind: kind, origin: origin, rotation: rotation, state: engine.state) == nil {
                    let mask = engine.state.carrierBlockedMask()
                    let castle = carrierStart(engine: engine, mask: mask)
                    let size = Catalog.definition(for: kind).footprint.rotated(rotation)
                    let center = GridPoint(origin.x + size.width / 2, origin.y + size.height / 2)
                    if Pathfinding.findPath(from: castle, to: center, map: engine.state.map, blockedMask: mask, allowGoalBlocked: true) != nil {
                        return origin
                    }
                }
            }
        }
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

    func firstValidMoveOrigin(engine: GameEngine, building: Building, excludingCurrent: Bool = true) -> GridPoint {
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                if excludingCurrent && origin == building.origin { continue }
                if Relocation.validate(building: building, origin: origin, rotation: building.rotation, state: engine.state) == nil {
                    return origin
                }
            }
        }
        XCTFail("No valid move origin for \(building.kind)")
        return building.origin
    }

    func testMoveCastlePreservesStateAndTutorial() {
        let engine = makeEngine()
        XCTAssertEqual(engine.state.tutorial.step, .completed)
        XCTAssertTrue(engine.state.tutorial.dismissed)
        guard let castle = engine.state.castle else {
            return XCTFail("Castle missing")
        }
        engine.state.buildings[0].level = 3
        engine.state.buildings[0].hp = 777
        engine.state.buildings[0].maxHP = 900
        engine.state.buildings[0].progress = 0.42
        let peopleCount = engine.state.people.count
        let storage = engine.state.castleStorage
        let treasury = engine.state.treasury
        let destination = GridPoint(48, 47)

        XCTAssertNil(engine.moveBuilding(id: castle.id, to: destination))

        let moved = engine.state.castle
        XCTAssertEqual(moved?.origin, destination)
        XCTAssertEqual(moved?.kind, .castle)
        XCTAssertEqual(moved?.level, 3)
        XCTAssertEqual(moved?.hp, 777)
        XCTAssertEqual(moved?.maxHP, 900)
        XCTAssertEqual(moved?.progress, 0.42)
        XCTAssertEqual(engine.state.people.count, peopleCount)
        XCTAssertEqual(engine.state.castleStorage, storage)
        XCTAssertEqual(engine.state.treasury, treasury)
        XCTAssertEqual(engine.state.tutorial.step, .completed)
        XCTAssertTrue(engine.state.tutorial.dismissed)
        XCTAssertTrue(engine.state.mapLocked)
        XCTAssertEqual(engine.state.phase, .playing)

        let woodcutter = firstValidOrigin(engine: engine, kind: .woodcutter)
        XCTAssertNil(engine.placeBuilding(kind: .woodcutter, origin: woodcutter, rotation: 0))
        XCTAssertEqual(engine.state.tutorial.step, .completed)
    }

    func testMoveRegularBuildingIsFreeAndKeepsConstruction() {
        let engine = makeEngine()
        let origin = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: origin, rotation: 0))
        guard let house = engine.state.buildings.first(where: { $0.kind == .smallHouse }) else {
            return XCTFail("House missing")
        }
        if let index = engine.state.buildingIndex(id: house.id) {
            engine.state.buildings[index].deliveredPlanks = 4
            engine.state.buildings[index].progress = 0.25
            engine.state.buildings[index].phase = .constructing
        }
        let planks = engine.state.castleStorage.amount(of: .planks)
        let stone = engine.state.castleStorage.amount(of: .stone)
        let destination = firstValidMoveOrigin(engine: engine, building: engine.state.building(id: house.id)!)

        XCTAssertNil(engine.moveBuilding(id: house.id, to: destination))

        let moved = engine.state.building(id: house.id)
        XCTAssertEqual(moved?.origin, destination)
        XCTAssertEqual(moved?.kind, .smallHouse)
        XCTAssertEqual(moved?.phase, .constructing)
        XCTAssertEqual(moved?.deliveredPlanks, 4)
        XCTAssertEqual(moved?.progress, 0.25)
        XCTAssertEqual(engine.state.castleStorage.amount(of: .planks), planks)
        XCTAssertEqual(engine.state.castleStorage.amount(of: .stone), stone)
    }

    func testMoveDefensiveWall() {
        let engine = makeEngine()
        let origin = firstValidOrigin(engine: engine, kind: .wall)
        XCTAssertNil(engine.placeBuilding(kind: .wall, origin: origin, rotation: 0))
        guard var wall = engine.state.buildings.first(where: { $0.kind == .wall }) else {
            return XCTFail("Wall missing")
        }
        if let index = engine.state.buildingIndex(id: wall.id) {
            engine.state.buildings[index].phase = .active
            engine.state.buildings[index].level = 2
            engine.state.buildings[index].hp = 55
            engine.state.buildings[index].maxHP = 80
            wall = engine.state.buildings[index]
        }
        let destination = firstValidMoveOrigin(engine: engine, building: wall)
        let stone = engine.state.castleStorage.amount(of: .stone)

        XCTAssertNil(engine.moveBuilding(id: wall.id, to: destination))

        let moved = engine.state.building(id: wall.id)
        XCTAssertEqual(moved?.origin, destination)
        XCTAssertEqual(moved?.kind, .wall)
        XCTAssertEqual(moved?.level, 2)
        XCTAssertEqual(moved?.hp, 55)
        XCTAssertEqual(moved?.maxHP, 80)
        XCTAssertEqual(engine.state.castleStorage.amount(of: .stone), stone)
        XCTAssertNil(engine.state.building(at: origin))
        XCTAssertEqual(engine.state.building(at: destination)?.id, wall.id)
    }

    func testMoveOntoPartiallyOverlappingOwnTiles() {
        let engine = makeEngine()
        guard let castle = engine.state.castle else {
            return XCTFail("Castle missing")
        }
        let destination = GridPoint(castle.origin.x + 1, castle.origin.y)
        XCTAssertNil(Relocation.validate(building: castle, origin: destination, rotation: 0, state: engine.state))
        XCTAssertNil(engine.moveBuilding(id: castle.id, to: destination))
        XCTAssertEqual(engine.state.castle?.origin, destination)

        let houseOrigin = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: houseOrigin, rotation: 0))
        guard let house = engine.state.buildings.first(where: { $0.kind == .smallHouse }) else {
            return XCTFail("House missing")
        }
        let shifted = GridPoint(house.origin.x + 1, house.origin.y)
        if Relocation.validate(building: house, origin: shifted, rotation: 0, state: engine.state) == nil {
            XCTAssertNil(engine.moveBuilding(id: house.id, to: shifted))
            XCTAssertEqual(engine.state.building(id: house.id)?.origin, shifted)
        }
    }

    func testRejectInvalidAndOccupiedTiles() {
        let engine = makeEngine()
        guard let castle = engine.state.castle else {
            return XCTFail("Castle missing")
        }
        XCTAssertEqual(engine.moveBuilding(id: castle.id, to: GridPoint(-1, 47)), .outOfBounds)

        var blocked: GridPoint?
        for y in 0..<90 where blocked == nil {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                if Relocation.validate(building: castle, origin: origin, rotation: 0, state: engine.state) == .invalidTerrain {
                    blocked = origin
                    break
                }
            }
        }
        XCTAssertNotNil(blocked)
        XCTAssertEqual(engine.moveBuilding(id: castle.id, to: blocked!), .invalidTerrain)
        XCTAssertEqual(engine.state.castle?.origin, GridPoint(47, 47))

        let houseOrigin = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: houseOrigin, rotation: 0))
        XCTAssertEqual(engine.moveBuilding(id: castle.id, to: houseOrigin), .occupied)
        XCTAssertEqual(engine.moveBuilding(id: 9999, to: GridPoint(40, 40)), .unknownBuilding)
    }

    func testMoveBlockedOnlyDuringActiveBattle() {
        let engine = makeEngine()
        guard let castle = engine.state.castle else {
            return XCTFail("Castle missing")
        }
        XCTAssertTrue(engine.canEditVillageLayout())
        engine.state.phase = .battling
        XCTAssertFalse(engine.canEditVillageLayout())
        XCTAssertEqual(engine.moveBuilding(id: castle.id, to: GridPoint(48, 47)), .combatActive)
        XCTAssertEqual(engine.state.castle?.origin, GridPoint(47, 47))
        XCTAssertEqual(engine.layoutEditBlockReason(), "Nie można przesuwać budynków podczas ataku wroga.")

        engine.state.phase = .playing
        XCTAssertTrue(engine.canEditVillageLayout())
        XCTAssertNil(engine.moveBuilding(id: castle.id, to: GridPoint(48, 47)))
        XCTAssertEqual(engine.state.castle?.origin, GridPoint(48, 47))
    }

    func testTutorialDisabledStartsFreePlayAndAllowsImmediateCastleMove() {
        XCTAssertFalse(Catalog.tutorialEnabled)
        let engine = GameEngine(state: .newGame(seed: 11))
        XCTAssertEqual(engine.state.tutorial.step, .completed)
        XCTAssertTrue(engine.state.tutorial.dismissed)
        XCTAssertFalse(engine.canEditVillageLayout())
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        XCTAssertEqual(engine.state.tutorial.step, .completed)
        XCTAssertTrue(engine.state.tutorial.dismissed)
        XCTAssertTrue(engine.canEditVillageLayout())
        XCTAssertTrue(TutorialStep.placeCastle.polishBody.contains("Układ"))
        XCTAssertTrue(TutorialStep.buildWoodcutter.polishBody.contains("Układ"))
        guard let castle = engine.state.castle else {
            return XCTFail("Castle missing")
        }
        XCTAssertNil(engine.moveBuilding(id: castle.id, to: GridPoint(46, 48)))
        XCTAssertEqual(engine.state.tutorial.step, .completed)
        XCTAssertTrue(engine.state.tutorial.dismissed)
        engine.tick(realDelta: 1)
        XCTAssertEqual(engine.state.tutorial.step, .completed)
        XCTAssertEqual(engine.state.castle?.origin, GridPoint(46, 48))
    }
}
