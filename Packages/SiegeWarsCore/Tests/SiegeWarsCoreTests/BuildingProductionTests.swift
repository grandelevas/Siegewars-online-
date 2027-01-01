import XCTest
@testable import SiegeWarsCore

final class BuildingProductionTests: XCTestCase {
    func testBakerySummaryShowsRecipeNeedsAndMissingStock() {
        var input = Inventory()
        input.add(.flour, 2)
        var output = Inventory()
        output.add(.bread, 1)
        let summary = BuildingProduction.summary(
            kind: .bakery,
            recipeIndex: 0,
            input: input,
            output: output
        )
        XCTAssertEqual(summary?.producesLine, "Produkuje: Chleb ×1")
        XCTAssertEqual(summary?.needsLine, "Potrzebuje: Mąka 1, Woda 1")
        XCTAssertEqual(summary?.stockLine, "Na stanie w budynku: Mąka: 2, Woda: 0 → Gotowe: Chleb: 1")
        XCTAssertTrue(summary?.pickerLine.contains("Produkuje: Chleb ×1") ?? false)
        XCTAssertTrue(summary?.pickerLine.contains("Wymaga: Mąka 1, Woda 1") ?? false)
    }

    func testWeaponsmithUsesSelectedRecipe() {
        let sword = BuildingProduction.summary(kind: .weaponsmith, recipeIndex: 0, input: Inventory(), output: Inventory())
        XCTAssertEqual(sword?.producesLine, "Produkuje: Miecz ×1")
        XCTAssertEqual(sword?.needsLine, "Potrzebuje: Węgiel 1, Żelazo 2")
        XCTAssertTrue(sword?.stockLine.contains("Żelazo: 0") ?? false)
        XCTAssertTrue(sword?.stockLine.contains("Węgiel: 0") ?? false)

        let spear = BuildingProduction.summary(kind: .weaponsmith, recipeIndex: 1, input: Inventory(), output: Inventory())
        XCTAssertEqual(spear?.producesLine, "Produkuje: Włócznia ×1")
        XCTAssertEqual(spear?.needsLine, "Potrzebuje: Deski 1, Węgiel 1, Żelazo 1")
    }

    func testGatherersExplainMapSources() {
        let wood = BuildingProduction.pickerLine(for: .woodcutter)
        XCTAssertTrue(wood?.contains("Kłody") ?? false)
        XCTAssertTrue(wood?.contains("lesie") ?? false)

        let fisher = BuildingProduction.summary(kind: .fisher, recipeIndex: 0, input: Inventory(), output: Inventory())
        XCTAssertEqual(fisher?.producesLine, "Produkuje: Ryby ×1")
        XCTAssertTrue(fisher?.needsLine.contains("brzegu") ?? false)

        XCTAssertNil(BuildingProduction.pickerLine(for: .smallHouse))
        XCTAssertNil(BuildingProduction.summary(kind: .castle, recipeIndex: 0, input: Inventory(), output: Inventory()))
    }

    func testMissingInputLineNamesTheWaitingGoods() {
        var bakery = Building(
            id: 9,
            kind: .bakery,
            origin: GridPoint(10, 10),
            rotation: 0,
            neededPlanks: 0,
            neededStone: 0,
            buildOrder: 1
        )
        bakery.inputBuffer.add(.flour, 1)
        XCTAssertEqual(BuildingProduction.missingInputLine(for: bakery), "Czeka na: Woda 0/1")
        bakery.inputBuffer.add(.water, 1)
        XCTAssertNil(BuildingProduction.missingInputLine(for: bakery))
    }

    func testBuildingInspectorStaysCompactUntilInfoIsOpened() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let menus = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/UI/Menus.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(menus.contains("showInfo"))
        XCTAssertTrue(menus.contains("compactBar"))
        XCTAssertTrue(menus.contains("infoDrawer"))
        XCTAssertTrue(menus.contains("frame(maxWidth: .infinity, maxHeight: 84"))
        XCTAssertTrue(menus.contains("title: \"Info\""))
        XCTAssertTrue(menus.contains("title: \"Wyburz\""))
        XCTAssertTrue(menus.contains("\"Wstrzymaj\""))
        XCTAssertTrue(menus.contains("padding(.trailing, minimapClearance)"))
        XCTAssertFalse(menus.contains("Wstrzymaj pracę"))
        let infoRange = try XCTUnwrap(menus.range(of: "private var infoDrawer"))
        let producesRange = try XCTUnwrap(menus.range(of: "production.producesLine"))
        XCTAssertGreaterThan(producesRange.lowerBound, infoRange.lowerBound)

        let hud = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/UI/RootView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(hud.contains("BuildingPanel(building: building, minimapClearance: villageMinimapClearance)"))
        XCTAssertTrue(hud.contains(".padding(.leading, villageRailClearance)"))
    }
}
