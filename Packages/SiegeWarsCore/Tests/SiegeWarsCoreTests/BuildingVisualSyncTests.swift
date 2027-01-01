import XCTest
@testable import SiegeWarsCore

final class BuildingVisualSyncTests: XCTestCase {
    func testPlaceholderSignatureChangesWhenRequiredModelFinishesLoading() {
        let missing = BuildingVisualSync.nodeSignature(
            id: 7,
            kind: .smallHouse,
            phase: .active,
            rotation: 0,
            level: 1,
            origin: GridPoint(12, 18),
            loadedModelKeys: []
        )
        let loaded = BuildingVisualSync.nodeSignature(
            id: 7,
            kind: .smallHouse,
            phase: .active,
            rotation: 0,
            level: 1,
            origin: GridPoint(12, 18),
            loadedModelKeys: ["buildings/smallHouse"]
        )
        XCTAssertNotEqual(missing, loaded, "async GLTF arrival must dirty the building node")
        XCTAssertTrue(
            BuildingVisualSync.shouldRebuildNode(
                existingSignature: missing,
                newSignature: loaded,
                nodePresent: true
            )
        )
        XCTAssertTrue(
            BuildingVisualSync.mustRefreshPlaceholder(
                showingFallback: true,
                requiredKeys: BuildingVisualSync.requiredStaticModelKeys(kind: .smallHouse, phase: .active),
                loadedModelKeys: ["buildings/smallHouse"]
            )
        )
    }

    func testUnrelatedTickKeepsLoadedBuildingClean() {
        let signature = BuildingVisualSync.nodeSignature(
            id: 3,
            kind: .castle,
            phase: .active,
            rotation: 0,
            level: 4,
            origin: GridPoint(47, 47),
            loadedModelKeys: ["buildings/castle"]
        )
        XCTAssertFalse(
            BuildingVisualSync.shouldRebuildNode(
                existingSignature: signature,
                newSignature: signature,
                nodePresent: true
            ),
            "simulation ticks must not tear down a building that already has its real model"
        )
        XCTAssertFalse(
            BuildingVisualSync.mustRefreshPlaceholder(
                showingFallback: false,
                requiredKeys: ["buildings/castle"],
                loadedModelKeys: ["buildings/castle"]
            )
        )
    }

    func testUpgradeLevelAndWallLinksStillDirtyTheNode() {
        let level1 = BuildingVisualSync.nodeSignature(
            id: 1,
            kind: .castle,
            phase: .active,
            rotation: 0,
            level: 1,
            origin: GridPoint(47, 47),
            loadedModelKeys: ["buildings/castle"]
        )
        let level5 = BuildingVisualSync.nodeSignature(
            id: 1,
            kind: .castle,
            phase: .active,
            rotation: 0,
            level: 5,
            origin: GridPoint(47, 47),
            loadedModelKeys: ["buildings/castle"]
        )
        XCTAssertNotEqual(level1, level5)

        let isolatedWall = BuildingVisualSync.nodeSignature(
            id: 9,
            kind: .wall,
            phase: .active,
            rotation: 0,
            level: 1,
            origin: GridPoint(10, 10),
            wallNeighborToken: "-,-,-,-",
            loadedModelKeys: ["buildings/wall"]
        )
        let linkedWall = BuildingVisualSync.nodeSignature(
            id: 9,
            kind: .wall,
            phase: .active,
            rotation: 0,
            level: 1,
            origin: GridPoint(10, 10),
            wallNeighborToken: "wall,wall,-,-",
            loadedModelKeys: ["buildings/wall"]
        )
        XCTAssertNotEqual(isolatedWall, linkedWall)
    }

    func testConstructionAndTowerWaitOnTheirOwnTemplates() {
        XCTAssertEqual(
            BuildingVisualSync.requiredStaticModelKeys(kind: .wheatFarm, phase: .constructing),
            ["buildings/construction"]
        )
        XCTAssertEqual(
            BuildingVisualSync.requiredStaticModelKeys(kind: .defenseTower, phase: .active),
            ["buildings/defenseTower", "buildings/wall"]
        )
        XCTAssertTrue(
            BuildingVisualSync.mustRefreshPlaceholder(
                showingFallback: true,
                requiredKeys: ["buildings/defenseTower", "buildings/wall"],
                loadedModelKeys: ["buildings/defenseTower", "buildings/wall"]
            )
        )
        XCTAssertFalse(
            BuildingVisualSync.mustRefreshPlaceholder(
                showingFallback: true,
                requiredKeys: ["buildings/defenseTower", "buildings/wall"],
                loadedModelKeys: ["buildings/defenseTower"]
            ),
            "tower connectors still need the wall template before the fallback can retire"
        )
    }

    func testCastle3DSceneKeepsDirtyOnlyRebuildsAndModelRefresh() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Castle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(source.contains("BuildingVisualSync.nodeSignature"))
        XCTAssertTrue(source.contains("BuildingVisualSync.shouldRebuildNode"))
        XCTAssertTrue(source.contains("BuildingVisualSync.mustRefreshPlaceholder"))
        XCTAssertTrue(source.contains("library.hasStaticAsset"))
        XCTAssertTrue(source.contains("buildingNodes"))
        XCTAssertFalse(
            source.contains("buildingRoot.childNodes.forEach { $0.removeFromParentNode() }"),
            "village ticks must not tear down every building node"
        )
    }

    func testCompactCloseTilesAreIconOnly() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let theme = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/UI/MedievalTheme.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(theme.contains("var iconOnly: Bool = false"))
        XCTAssertTrue(theme.contains("if !iconOnly"))

        for relative in ["SiegeWarsOnline/UI/Menus.swift", "SiegeWarsOnline/UI/RootView.swift"] {
            let source = try String(contentsOf: repo.appendingPathComponent(relative), encoding: .utf8)
            XCTAssertFalse(
                source.contains("MedievalTileButton(title: \"×\", systemImage: \"xmark\""),
                "\(relative) still captions a compact close tile with a second ×"
            )
        }
    }
}
