import XCTest
@testable import SiegeWarsCore

final class CastleStockTests: XCTestCase {
    func testEveryWarehouseGoodAppearsInExactlyOneCastleTab() {
        let grouped = CastleStockTab.stockGoods
        XCTAssertEqual(Set(grouped), Set(Good.warehouseGoods))
        XCTAssertEqual(grouped.count, Set(grouped).count)
        XCTAssertEqual(CastleStockTab.materials.polishName, "Surowce")
        XCTAssertEqual(CastleStockTab.food.polishName, "Żywność")
        XCTAssertEqual(CastleStockTab.transport.polishName, "Transport")
        XCTAssertEqual(CastleStockTab.military.polishName, "Wojsko")
        XCTAssertEqual(CastleStockTab.statistics.polishName, "Statystyki")
        XCTAssertTrue(CastleStockTab.materials.goods.contains(.logs))
        XCTAssertTrue(CastleStockTab.materials.goods.contains(.planks))
        XCTAssertTrue(CastleStockTab.food.goods.contains(.wheat))
        XCTAssertTrue(CastleStockTab.food.goods.contains(.bread))
        XCTAssertTrue(CastleStockTab.military.goods.contains(.sword))
        XCTAssertTrue(CastleStockTab.military.goods.contains(.arrows))
        XCTAssertFalse(CastleStockTab.materials.goods.contains(.wheat))
        XCTAssertFalse(CastleStockTab.food.goods.contains(.logs))
        XCTAssertTrue(CastleStockTab.transport.goods.isEmpty)
        XCTAssertTrue(CastleStockTab.statistics.goods.isEmpty)
    }

    func testBuildMenuPutsWeaponWorkshopsOnTheMilitaryTab() throws {
        let menus = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/UI/Menus.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(menus.contains("(\"Przetwórstwo\", [.sawmill, .mill, .bakery, .butcher, .ironSmelter, .goldSmelter, .mint])"))
        XCTAssertTrue(menus.contains("(\"Wojsko\", [.barracks, .weaponsmith, .armorer, .bowyer])"))
        XCTAssertFalse(menus.contains(".mint, .weaponsmith, .armorer, .bowyer"))
        XCTAssertTrue(menus.contains("castleTabStrip"))
        XCTAssertTrue(menus.contains("CastleStockTab.materials.goods"))
        XCTAssertTrue(menus.contains("CastleStockTab.food.goods"))
        XCTAssertTrue(menus.contains("CastleStockTab.military.goods"))
        XCTAssertFalse(BuildingKind.weaponsmith.isMilitary)
        XCTAssertFalse(BuildingKind.armorer.isMilitary)
        XCTAssertFalse(BuildingKind.bowyer.isMilitary)
    }

    private func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
