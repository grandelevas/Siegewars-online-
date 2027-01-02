import XCTest
@testable import SiegeWarsCore

final class LayoutEditStatusTests: XCTestCase {
    func testSelectedBuildingNameIsJustThePolishCatalogName() {
        XCTAssertEqual(LayoutEditStatus.selectedBuildingName(.wheatFarm), "Farma pszenicy")
        XCTAssertEqual(LayoutEditStatus.selectedBuildingName(.sawmill), "Tartak")
        XCTAssertEqual(LayoutEditStatus.selectedBuildingName(.smallHouse), "Mały dom")
        XCTAssertEqual(LayoutEditStatus.selectedBuildingName(.weaponsmith), "Kuźnia broni")
        XCTAssertEqual(LayoutEditStatus.selectedBuildingName(.defenseTower), "Wieża obronna")
        XCTAssertEqual(LayoutEditStatus.selectedBuildingName(.castle), "Zamek")
        XCTAssertEqual(LayoutEditStatus.selectedBuildingName(.wall), "Mur")
        XCTAssertNil(LayoutEditStatus.selectedBuildingName(nil))
    }

    func testLayoutHUDShowsOnlyTheSelectedBuildingName() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let hud = try String(
            contentsOf: root.appendingPathComponent("SiegeWarsOnline/UI/RootView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(hud.contains("selectedBuildingStatusPill"))
        XCTAssertTrue(hud.contains("LayoutEditStatus.selectedBuildingName"))
        XCTAssertTrue(hud.contains("villageRailClearance"))
        XCTAssertTrue(hud.contains("villageMinimapClearance"))
        XCTAssertTrue(hud.contains("LayoutEditBar()"))
        XCTAssertFalse(hud.contains("Przesuń:"))
        XCTAssertTrue(hud.contains("Złap zamek, budynek albo mur palcem i przesuń. Pusty teren przesuwa kamerę."))

        let loading = try String(
            contentsOf: root.appendingPathComponent("SiegeWarsOnline/UI/LoadingScreenView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(loading.contains("v2.0.22"))
    }
}
