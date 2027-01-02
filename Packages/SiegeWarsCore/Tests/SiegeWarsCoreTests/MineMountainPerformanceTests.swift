import XCTest
@testable import SiegeWarsCore

final class MineMountainPerformanceTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        engine.state.castleStorage = Inventory([
            .planks: 800,
            .stone: 800,
            .bread: 80,
            .meat: 40,
            .fish: 40
        ])
        return engine
    }

    func firstMineOrigin(engine: GameEngine, kind: BuildingKind, excluding: Set<GridPoint> = []) -> GridPoint {
        for y in 2..<92 {
            for x in 2..<92 {
                let origin = GridPoint(x, y)
                let tiles = Placement.footprintTiles(kind: kind, origin: origin, rotation: 0)
                if tiles.contains(where: { excluding.contains($0) }) { continue }
                if Placement.validate(kind: kind, origin: origin, rotation: 0, state: engine.state) == nil {
                    return origin
                }
            }
        }
        XCTFail("No valid origin for \(kind)")
        return GridPoint(8, 8)
    }

    func testValidMountainMinesKeepAWalkableCarrierAccessTile() {
        let engine = makeEngine()
        for kind in [BuildingKind.quarry, .coalMine, .ironMine, .goldMine] {
            let origin = firstMineOrigin(engine: engine, kind: kind)
            let tiles = Placement.footprintTiles(kind: kind, origin: origin, rotation: 0)
            XCTAssertTrue(
                Placement.hasCarrierAccess(tiles: tiles, occupied: engine.state.occupiedTiles(), map: engine.state.map),
                "\(kind.polishName) must keep a plains access tile for carriers"
            )
            XCTAssertNil(engine.placeBuilding(kind: kind, origin: origin, rotation: 0))
        }
    }

    func testConstructingMinesNearMountainsDoNotRerunFailedAStarEveryTick() {
        Pathfinding.resetSearchStats()
        let engine = makeEngine()
        var occupied = Set(engine.state.buildings.flatMap(\.tiles))
        var mineIDs: [Int] = []
        for kind in [BuildingKind.coalMine, .ironMine, .goldMine, .quarry] {
            let origin = firstMineOrigin(engine: engine, kind: kind, excluding: occupied)
            XCTAssertNil(engine.placeBuilding(kind: kind, origin: origin, rotation: 0))
            let mine = engine.state.buildings.last { $0.kind == kind }!
            mineIDs.append(mine.id)
            occupied.formUnion(mine.tiles)
        }

        isolateMinesFromCastle(engine, mineIDs: mineIDs)

        for _ in 0..<8 {
            engine.tick(realDelta: 1.0 / 30.0)
        }
        let searchesAfterWarmup = Pathfinding.completedSearchCount
        var samples: [Double] = []
        for _ in 0..<36 {
            let started = Date()
            engine.tick(realDelta: 1.0 / 30.0)
            samples.append(Date().timeIntervalSince(started))
        }
        let laterSearches = Pathfinding.completedSearchCount - searchesAfterWarmup
        let average = samples.reduce(0, +) / Double(samples.count)
        let peak = samples.max() ?? 1

        XCTAssertLessThan(
            laterSearches,
            24,
            "unreachable mine hauls retried A* \(laterSearches) times after warmup"
        )
        XCTAssertLessThan(average, 0.045, "mine village tick average \(average)s exceeded the budget")
        XCTAssertLessThan(peak, 0.150, "mine village peak tick \(peak)s stalled the loop")
    }

    func testActiveMinersNearMountainsKeepTickingWithoutPathThrash() {
        Pathfinding.resetSearchStats()
        let engine = makeEngine()
        var occupied = Set(engine.state.buildings.flatMap(\.tiles))
        for kind in [BuildingKind.coalMine, .ironMine, .quarry] {
            let origin = firstMineOrigin(engine: engine, kind: kind, excluding: occupied)
            XCTAssertNil(engine.placeBuilding(kind: kind, origin: origin, rotation: 0))
            let index = engine.state.buildings.count - 1
            engine.state.buildings[index].deliveredPlanks = engine.state.buildings[index].neededPlanks
            engine.state.buildings[index].deliveredStone = engine.state.buildings[index].neededStone
            engine.state.buildings[index].phase = .active
            engine.state.buildings[index].progress = 1
            engine.state.buildings[index].neededPlanks = 0
            engine.state.buildings[index].neededStone = 0
            occupied.formUnion(engine.state.buildings[index].tiles)
        }
        engine.tick(realDelta: 1)
        Pathfinding.resetSearchStats()
        for _ in 0..<30 {
            engine.tick(realDelta: 1.0 / 30.0)
        }
        XCTAssertLessThan(
            Pathfinding.completedSearchCount,
            40,
            "active mountain miners started \(Pathfinding.completedSearchCount) A* searches in 30 ticks"
        )
    }

    func testMinePlacementAndGhostSourcesStayTileGatedAndCached() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let session = try String(
            contentsOf: root.appendingPathComponent("SiegeWarsOnline/Game/GameSession.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(session.contains("if previewOrigin == origin { return }"))
        XCTAssertTrue(session.contains("placementOccupancy"))
        XCTAssertTrue(session.contains("cachedPreviewKey"))

        let village = try String(
            contentsOf: root.appendingPathComponent("SiegeWarsOnline/Render3D/Castle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(village.contains("if lastBuildingDragTile == tile"))
        XCTAssertTrue(village.contains("refreshBuildingGhost"))
        XCTAssertTrue(village.contains("refreshDepositHighlights"))
        XCTAssertTrue(village.contains("cachedGhostNode"))
        XCTAssertFalse(village.contains("private func addGhost("))

        let visual = try String(
            contentsOf: root.appendingPathComponent("Packages/SiegeWarsCore/Sources/SiegeWarsCore/BuildingVisualSync.swift"),
            encoding: .utf8
        )
        XCTAssertFalse(visual.contains("progress"))
        XCTAssertFalse(visual.contains("deliveredPlanks"))
    }

    private func isolateMinesFromCastle(_ engine: GameEngine, mineIDs: [Int]) {
        let mines = engine.state.buildings.filter { mineIDs.contains($0.id) }
        guard let minX = mines.flatMap(\.tiles).map(\.x).min() else { return }
        let wallX = max(2, minX - 2)
        for y in 0..<100 {
            let point = GridPoint(wallX, y)
            guard engine.state.map.terrain(at: point) == .plains else { continue }
            if engine.state.building(at: point) != nil { continue }
            if mines.contains(where: { $0.tiles.contains(where: { $0.manhattan(to: point) <= 1 }) }) { continue }
            let id = engine.state.allocateBuildingID()
            engine.state.buildings.append(
                Building(
                    id: id,
                    kind: .wall,
                    origin: point,
                    rotation: 0,
                    phase: .active,
                    progress: 1,
                    neededPlanks: 0,
                    neededStone: 0,
                    buildOrder: id
                )
            )
        }
    }
}
