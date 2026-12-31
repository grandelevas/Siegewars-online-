import XCTest
@testable import SiegeWarsCore

final class PerformanceRegressionTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        DesirePaths.ensureStorage(&engine.state)
        return engine
    }

    func firstPlains(engine: GameEngine) -> GridPoint {
        let castle = engine.state.castle!.center
        for y in 4..<96 {
            for x in 4..<96 {
                let point = GridPoint(x, y)
                if engine.state.map.terrain(at: point) == .plains
                    && engine.state.building(at: point) == nil
                    && castle.manhattan(to: point) >= 8
                    && DesirePaths.canHoldPath(on: engine.state.map, at: point) {
                    return point
                }
            }
        }
        XCTFail("No plains tile")
        return GridPoint(10, 10)
    }

    func testVisualSignatureIgnoresWearUntilThePathGradeChanges() {
        let engine = makeEngine()
        let tile = firstPlains(engine: engine)
        let before = DesirePaths.visualSignature(engine.state)
        DesirePaths.recordStep(&engine.state, at: tile)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .none)
        XCTAssertEqual(DesirePaths.visualSignature(engine.state), before)

        for _ in 0..<Int(Catalog.pathFaintWear) {
            DesirePaths.recordStep(&engine.state, at: tile)
        }
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .faint)
        XCTAssertNotEqual(DesirePaths.visualSignature(engine.state), before)
    }

    func testCachedStepCostsStayStableUntilAPathGradeChanges() {
        let engine = makeEngine()
        let first = Pathfinding.stepCosts(for: engine.state)
        let second = Pathfinding.stepCosts(for: engine.state)
        XCTAssertEqual(first, second)

        let tile = firstPlains(engine: engine)
        for _ in 0..<Int(Catalog.pathEstablishedWear) {
            DesirePaths.recordStep(&engine.state, at: tile)
        }
        let after = Pathfinding.stepCosts(for: engine.state)
        XCTAssertEqual(after[engine.state.map.index(tile)], Pathfinding.dirtOrthoCost)
        XCTAssertNotEqual(first, after)
    }

    func testRendererSourcesAvoidPerTickFullMapAndBadgeRebuilds() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let terrain = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Terrain3DBuilder.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(terrain.contains("bakeQueue.async"))
        XCTAssertTrue(terrain.contains("PathPaint.make(map: map, buildings: buildings, state: state)"))
        XCTAssertTrue(terrain.contains("applyOverlay"))
        XCTAssertFalse(terrain.contains("apply(texture:"))

        let castle = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Castle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(castle.contains("refreshWheat"))
        XCTAssertTrue(castle.contains("wheatSoilGeometry"))
        XCTAssertTrue(castle.contains("wheatSownStalk"))
        XCTAssertFalse(castle.contains("wheatPatches.map { \"\\($0.id):\\($0.stage.rawValue)\" }"))

        let markers = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/GroundMarkers3D.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(markers.contains("sleepCloudCache"))
        XCTAssertTrue(markers.contains("missingResourceCache"))

        let paths = try String(
            contentsOf: repo.appendingPathComponent("Packages/SiegeWarsCore/Sources/SiegeWarsCore/DesirePaths.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(paths.contains("Hashes stored grades only"))
        XCTAssertTrue(paths.contains("for i in grades.indices where grades[i] != 0"))

        let finding = try String(
            contentsOf: repo.appendingPathComponent("Packages/SiegeWarsCore/Sources/SiegeWarsCore/Pathfinding.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(finding.contains("neighborDX"))
        XCTAssertTrue(finding.contains("cachedCosts"))
        XCTAssertFalse(finding.contains("for neighbor in point.neighbors8"))
    }
}
