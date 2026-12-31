import XCTest
@testable import SiegeWarsCore

final class CastleUpgradeAndForesterTests: XCTestCase {
    func makeEngine(seed: UInt64 = 42) -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: seed))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func firstValidOrigin(engine: GameEngine, kind: BuildingKind) -> GridPoint {
        let mask = engine.state.carrierBlockedMask()
        let start = carrierStart(engine: engine, mask: mask)
        var best: GridPoint?
        var bestDistance = Int.max
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                guard Placement.validate(kind: kind, origin: origin, rotation: 0, state: engine.state) == nil else { continue }
                let size = Catalog.definition(for: kind).footprint
                let center = GridPoint(origin.x + size.width / 2, origin.y + size.height / 2)
                guard Pathfinding.findPath(from: start, to: center, map: engine.state.map, blockedMask: mask, allowGoalBlocked: true) != nil else { continue }
                let distance = start.manhattan(to: origin)
                if distance < bestDistance {
                    bestDistance = distance
                    best = origin
                }
            }
        }
        if let best { return best }
        XCTFail("No origin for \(kind)")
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

    func finish(_ engine: GameEngine, kind: BuildingKind) -> Building {
        let origin = firstValidOrigin(engine: engine, kind: kind)
        XCTAssertNil(engine.placeBuilding(kind: kind, origin: origin, rotation: 0))
        guard let id = engine.state.buildings.first(where: { $0.kind == kind && !$0.isOperational })?.id,
              let index = engine.state.buildingIndex(id: id) else {
            XCTFail("\(kind) should be placed")
            return engine.state.buildings[0]
        }
        engine.state.buildings[index].deliveredPlanks = engine.state.buildings[index].neededPlanks
        engine.state.buildings[index].deliveredStone = engine.state.buildings[index].neededStone
        Simulation.finishConstruction(&engine.state, index: index)
        return engine.state.building(id: id)!
    }

    func testCastleLevelsGrantHousingHPGarrisonAndProduction() {
        XCTAssertEqual(Catalog.housing(for: .castle, level: 1), 6)
        XCTAssertEqual(Catalog.housing(for: .castle, level: 5), 28)
        XCTAssertGreaterThan(Catalog.battleHP(for: .castle, level: 5), Catalog.battleHP(for: .castle, level: 1))
        XCTAssertEqual(Catalog.castleGarrisonCount(level: 1), 2)
        XCTAssertEqual(Catalog.castleGarrisonCount(level: 5), 8)
        XCTAssertEqual(Catalog.castleProductionMultiplier(level: 1), 1.0, accuracy: 1e-9)
        XCTAssertEqual(Catalog.castleProductionMultiplier(level: 5), 1.20, accuracy: 1e-9)
        XCTAssertEqual(Catalog.defenderSlots(for: .castle, level: 3), 8)

        let engine = makeEngine()
        XCTAssertEqual(engine.state.civilianCap, 6)
        XCTAssertEqual(engine.state.castleGarrisonCount, 2)
        XCTAssertEqual(engine.state.castleProductionMultiplier, 1.0, accuracy: 1e-9)

        if let index = engine.state.buildings.firstIndex(where: { $0.kind == .castle }) {
            engine.state.buildings[index].level = 4
            engine.state.buildings[index].maxHP = Catalog.battleHP(for: .castle, level: 4)
            engine.state.buildings[index].hp = engine.state.buildings[index].maxHP
        }
        XCTAssertEqual(engine.state.civilianCap, 20)
        XCTAssertEqual(engine.state.castleGarrisonCount, 6)
        XCTAssertEqual(engine.state.castleProductionMultiplier, 1.15, accuracy: 1e-9)
    }

    func testUpgradePreviewShowsExactNextLevelDeltasAndCost() {
        let castle = Catalog.upgradePreview(for: .castle, fromLevel: 1)
        XCTAssertNotNil(castle)
        XCTAssertEqual(castle?.nextLevel, 2)
        XCTAssertEqual(castle?.planks, 400)
        XCTAssertEqual(castle?.stone, 300)
        XCTAssertEqual(castle?.seconds, 2 * 60 * 60)
        XCTAssertTrue(castle?.lines.contains(where: { $0.contains("+300 HP") }) ?? false)
        XCTAssertTrue(castle?.lines.contains(where: { $0.contains("+4 miejsca dla ludzi") }) ?? false)
        XCTAssertTrue(castle?.lines.contains(where: { $0.contains("załoga zamku") }) ?? false)
        XCTAssertTrue(castle?.costLine.contains("400 desek") ?? false)

        let house = Catalog.upgradePreview(for: .smallHouse, fromLevel: 1)
        XCTAssertEqual(house?.nextLevel, 2)
        XCTAssertTrue(house?.lines.contains(where: { $0.contains("+4 miejsca dla ludzi") }) ?? false)
        XCTAssertTrue(house?.lines.contains(where: { $0.contains("+HP") || $0.contains("HP") }) ?? false)

        let mill = Catalog.upgradePreview(for: .sawmill, fromLevel: 2)
        XCTAssertEqual(mill?.nextLevel, 3)
        XCTAssertTrue(mill?.lines.contains(where: { $0.contains("pracownik") }) ?? false)
        XCTAssertTrue(mill?.lines.contains(where: { $0.contains("wydajność") }) ?? false)

        XCTAssertNil(Catalog.upgradePreview(for: .sawmill, fromLevel: 3))
        XCTAssertNil(Catalog.upgradePreview(for: .castle, fromLevel: 5))
    }

    func testForesterNeverPlantsOnVillageRoads() {
        let engine = makeEngine(seed: 42)
        let lodge = finish(engine, kind: .forester)
        DesirePaths.ensureStorage(&engine.state)
        var roads = Set<GridPoint>()
        for y in 8..<90 where roads.count < 8 {
            for x in 8..<90 where roads.count < 8 {
                let point = GridPoint(x, y)
                if engine.state.map.terrain(at: point) == .plains
                    && engine.state.building(at: point) == nil
                    && DesirePaths.canHoldPath(on: engine.state.map, at: point) {
                    for _ in 0..<Int(Catalog.pathEstablishedWear) {
                        DesirePaths.recordStep(&engine.state, at: point)
                    }
                    roads.insert(point)
                }
            }
        }
        XCTAssertFalse(roads.isEmpty)

        var zone: GridPoint?
        for y in 8..<90 where zone == nil {
            for x in 8..<90 {
                let point = GridPoint(x, y)
                if engine.state.map.terrain(at: point) == .plains && engine.state.building(at: point) == nil {
                    zone = point
                    break
                }
            }
        }
        XCTAssertNotNil(zone)
        XCTAssertTrue(engine.setPlantingZone(buildingID: lodge.id, center: zone!))

        let plantedBefore = Set(engine.state.map.treeEntities.filter(\.planted).map(\.tile))
        engine.skipOffline(hours: 0.4)
        let planted = engine.state.map.treeEntities.filter(\.planted)
        XCTAssertFalse(planted.isEmpty)
        for tree in planted {
            XCTAssertFalse(
                VillagePaths.isRoad(tree.tile, state: engine.state),
                "Forester planted a sapling on road tile \(tree.tile)"
            )
        }
        XCTAssertTrue(plantedBefore.isSubset(of: Set(planted.map(\.tile))) || planted.count >= plantedBefore.count)

        for _ in 0..<12 {
            Simulation.plantTree(&engine.state, near: lodge)
        }
        for tree in engine.state.map.treeEntities where tree.planted {
            XCTAssertFalse(roads.contains(tree.tile), "Road \(tree.tile) must stay clear of saplings")
        }
    }

    func testUnitInspectionAlwaysNamesTheSelectedRole() {
        let scout = FieldUnit(id: 1, kind: .scout, x: 10, y: 10)
        let scoutInfo = UnitInspectionBuilder.fieldUnit(scout, hiddenInForest: false)
        XCTAssertEqual(scoutInfo.roleName, "Zwiadowca")
        XCTAssertTrue(scoutInfo.canIssueMove)

        var hunter = Person(id: 7, x: 12, y: 12)
        hunter.profession = .hunter
        hunter.buildingID = 3
        var state = GameState.newGame(seed: 3)
        state.people = [hunter]
        let hunterInfo = UnitInspectionBuilder.person(hunter, state: state)
        XCTAssertEqual(hunterInfo.roleName, "Myśliwy")

        let carrier = Person(id: 8, x: 4, y: 4)
        let carrierInfo = UnitInspectionBuilder.person(carrier, state: state)
        XCTAssertEqual(carrierInfo.roleName, "Tragarz")

        let swordsman = Soldier(id: 2, kind: .swordsman)
        XCTAssertEqual(UnitInspectionBuilder.soldier(swordsman).roleName, "Miecznik")
        let archer = Soldier(id: 3, kind: .archer)
        XCTAssertEqual(UnitInspectionBuilder.soldier(archer).roleName, "Łucznik")
    }

    func testMultiRecipeButtonsUsePolishOutputNames() {
        let smith = Catalog.definition(for: .weaponsmith).recipes
        XCTAssertEqual(smith.map(Catalog.recipeButtonTitle), ["Miecz", "Włócznia"])
        let bowyer = Catalog.definition(for: .bowyer).recipes
        XCTAssertEqual(bowyer.map(Catalog.recipeButtonTitle), ["Łuk", "Strzały"])
        let armorer = Catalog.definition(for: .armorer).recipes
        XCTAssertEqual(armorer.map(Catalog.recipeButtonTitle), ["Tarcza", "Zbroja", "Lekka zbroja"])
    }
}
