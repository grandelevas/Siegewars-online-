import XCTest
@testable import SiegeWarsCore

final class MapAndCatalogTests: XCTestCase {
    func testFairResourceCountsAcrossSeeds() {
        let a = MapGenerator.generate(seed: 11)
        let b = MapGenerator.generate(seed: 99)
        XCTAssertEqual(a.resourceSignature().filter { MapGenerator.fairSignature()[$0.key] != nil }, MapGenerator.fairSignature())
        XCTAssertEqual(b.resourceSignature().filter { MapGenerator.fairSignature()[$0.key] != nil }, MapGenerator.fairSignature())
        XCTAssertGreaterThanOrEqual(a.count(of: .mountainTrail), MapGenerator.mountainTrailTiles)
        XCTAssertGreaterThanOrEqual(b.count(of: .mountainTrail), MapGenerator.mountainTrailTiles)
        XCTAssertEqual(a.count(of: .mountains) + a.count(of: .mountainTrail), MapGenerator.mountainTiles)
        XCTAssertEqual(b.count(of: .mountains) + b.count(of: .mountainTrail), MapGenerator.mountainTiles)
        XCTAssertNotEqual(a.terrain, b.terrain)
        XCTAssertEqual(a.size, 100)
        XCTAssertNotNil(MapGenerator.firstValidCastleOrigin(on: a, occupied: { _ in false }))
    }

    func testCatalogContainsFullGDDBuildingsAndGoods() {
        XCTAssertEqual(Good.allCases.count, 23)
        let required: [BuildingKind] = [
            .castle, .granary, .smallHouse, .mediumHouse, .largeHouse, .barracks,
            .forester, .woodcutter, .sawmill, .hunter, .quarry, .coalMine, .ironMine, .goldMine,
            .wheatFarm, .mill, .bakery, .waterworks, .pigFarm, .butcher, .fisher,
            .ironSmelter, .goldSmelter, .mint, .weaponsmith, .armorer, .bowyer, .donkeyFarm,
            .wall, .gate, .defenseTower
        ]
        XCTAssertEqual(Set(required), Set(BuildingKind.allCases))
        XCTAssertEqual(Catalog.definition(for: .castle).footprint, GridSize(6, 6))
        XCTAssertEqual(Catalog.definition(for: .smallHouse).footprint, GridSize(2, 2))
        XCTAssertEqual(Catalog.definition(for: .sawmill).footprint, GridSize(3, 3))
        XCTAssertEqual(Catalog.definition(for: .granary).footprint, GridSize(4, 4))
        XCTAssertEqual(Catalog.definition(for: .wall).footprint, GridSize(1, 1))
        XCTAssertEqual(Catalog.definition(for: .gate).footprint, GridSize(3, 1))
        XCTAssertEqual(Catalog.definition(for: .defenseTower).footprint, GridSize(2, 2))
        XCTAssertEqual(Catalog.definition(for: .castle).maxLevel, 5)
        XCTAssertEqual(Catalog.definition(for: .sawmill).maxLevel, 3)
        XCTAssertEqual(Catalog.definition(for: .sawmill).workersAtLevel1, 2)
        XCTAssertEqual(Catalog.definition(for: .armorer).workersAtLevel1, 1)
    }

    func testGateRotationSwapsFootprint() {
        let tiles = Placement.footprintTiles(kind: .gate, origin: GridPoint(10, 10), rotation: 1)
        XCTAssertEqual(Set(tiles), Set([GridPoint(10, 10), GridPoint(10, 11), GridPoint(10, 12)]))
    }

    func testRecipesMatchGDD() {
        XCTAssertEqual(Catalog.definition(for: .sawmill).recipes[0].outputs[.planks], 2)
        XCTAssertEqual(Catalog.definition(for: .butcher).recipes[0].outputs[.meat], 2)
        XCTAssertEqual(Catalog.definition(for: .mint).recipes[0].outputs[.coins], 10)
        XCTAssertEqual(Catalog.definition(for: .pigFarm).recipes[0].cycleSeconds, 600)
        XCTAssertEqual(Catalog.definition(for: .donkeyFarm).recipes[0].cycleSeconds, 900)
        XCTAssertEqual(Catalog.definition(for: .weaponsmith).recipes[0].inputs[.iron], 2)
        XCTAssertEqual(Catalog.unitEquipment(.swordsman)[.armor], 1)
        XCTAssertEqual(Catalog.unitCoinCost(.archer), 40)
    }
}
