import XCTest
@testable import SiegeWarsCore

final class FoundationalPerformanceTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        DesirePaths.ensureStorage(&engine.state)
        return engine
    }

    func testBuildingLookupUsesFootprintWithoutAllocatingTiles() {
        let engine = makeEngine()
        let castle = try! XCTUnwrap(engine.state.castle)
        XCTAssertTrue(castle.occupies(castle.origin))
        XCTAssertTrue(castle.occupies(castle.center))
        XCTAssertEqual(engine.state.building(at: castle.center)?.id, castle.id)
        XCTAssertNil(engine.state.building(at: GridPoint(1, 1)))
        XCTAssertEqual(engine.state.occupiedTiles().count, castle.tiles.count)
    }

    func testPathCostGenerationInvalidatesCachedStepCosts() {
        let engine = makeEngine()
        let first = Pathfinding.stepCosts(for: engine.state)
        let generation = engine.state.pathCostGeneration
        let second = Pathfinding.stepCosts(for: engine.state)
        XCTAssertEqual(first, second)
        XCTAssertEqual(engine.state.pathCostGeneration, generation)

        var tile = GridPoint(10, 10)
        for y in 8..<90 {
            for x in 8..<90 {
                let point = GridPoint(x, y)
                if engine.state.map.terrain(at: point) == .plains,
                   engine.state.building(at: point) == nil,
                   DesirePaths.canHoldPath(on: engine.state.map, at: point) {
                    tile = point
                    break
                }
            }
        }
        for _ in 0..<Int(Catalog.pathEstablishedWear) {
            DesirePaths.recordStep(&engine.state, at: tile)
        }
        XCTAssertGreaterThan(engine.state.pathCostGeneration, generation)
        let after = Pathfinding.stepCosts(for: engine.state)
        XCTAssertEqual(after[engine.state.map.index(tile)], Pathfinding.dirtOrthoCost)
        XCTAssertNotEqual(first, after)
    }

    func testLiveAdvanceDoesNotResanitizeAStablePathGrid() {
        let engine = makeEngine()
        let before = engine.state.pathGrade
        let started = Date()
        for _ in 0..<30 {
            engine.tick(realDelta: 1.0 / 30.0)
        }
        let elapsed = Date().timeIntervalSince(started)
        XCTAssertEqual(engine.state.pathGrade.count, before.count)
        XCTAssertLessThan(elapsed, 1.2, "30 village ticks took \(elapsed)s")
    }

    func testOccupancyLookupsOnCrowdedVillageStayCheap() {
        let engine = makeEngine()
        populateLargeVillage(engine)
        XCTAssertGreaterThanOrEqual(engine.state.buildings.count, 40)
        // Warm the occupancy cache before measuring.
        _ = engine.state.building(at: engine.state.castle!.center)
        let started = Date()
        var hits = 0
        for _ in 0..<800 {
            for building in engine.state.buildings {
                if engine.state.building(at: building.center) != nil {
                    hits += 1
                }
            }
        }
        let elapsed = Date().timeIntervalSince(started)
        XCTAssertGreaterThan(hits, 1_000)
        // Debug CI hosts are slower than a phone. 1.5s still catches the old
        // per-lookup `tiles` allocation plus linear building scan.
        XCTAssertLessThan(elapsed, 1.5, "cached building(at:) lookups took \(elapsed)s")
    }

    func testFogContentHashChangesOnlyWhenCellsChange() {
        var fog = FogOfWar(width: 20, height: 20)
        let empty = fog.contentHash
        fog.reveal(x: 4.2, y: 5.8, radius: 3)
        let revealed = fog.contentHash
        XCTAssertNotEqual(empty, revealed)
        fog.reveal(x: 4.2, y: 5.8, radius: 3)
        XCTAssertEqual(fog.contentHash, revealed)
    }

    func testFoundationalRendererAndSessionSourcesStayOptimized() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        let castle = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Castle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(castle.contains("treeVisualSignature"))
        XCTAssertTrue(castle.contains("refreshTreeShadowLOD"))
        XCTAssertTrue(castle.contains("followGroundMarkers"))
        XCTAssertTrue(castle.contains("World3D.position(field: field"))
        XCTAssertFalse(castle.contains("treeEntities.map { \"\\($0.id):\\($0.stage.rawValue)"))

        let battle = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Battle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(battle.contains("deployOverlay"))
        XCTAssertTrue(battle.contains("fog.contentHash"))
        XCTAssertFalse(battle.contains("SCNCylinder(radius: 1.2, height: 0.03)"))
        XCTAssertTrue(battle.contains("if !unit.isAttacker {\n            Material3D.prepareLoadedMaterials(on: node, wind: false, tint:"))

        let scout = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Scout3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(scout.contains("fog.contentHash"))
        XCTAssertFalse(scout.contains("Int(scout.x * 4)"))

        let session = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Game/GameSession.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(session.contains("publishHUDIfChanged"))
        XCTAssertTrue(session.contains("var scoutStickX: Double = 0"))
        XCTAssertFalse(session.contains("@Published var scoutStickX"))
        XCTAssertFalse(session.contains("@Published var scoutStickY"))

        let minimap = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/UI/MinimapView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(minimap.contains("var session: GameSession"))
        XCTAssertFalse(minimap.contains("@EnvironmentObject var session: GameSession"))
        XCTAssertTrue(minimap.contains("fog.contentHash"))

        let art = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Art/MedievalArtCache.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(art.contains("images[name]"))

        let finding = try String(
            contentsOf: repo.appendingPathComponent("Packages/SiegeWarsCore/Sources/SiegeWarsCore/Pathfinding.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(finding.contains("pathCostGeneration"))
        XCTAssertFalse(finding.contains("gradeHash("))

        let simulation = try String(
            contentsOf: repo.appendingPathComponent("Packages/SiegeWarsCore/Sources/SiegeWarsCore/Simulation.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(simulation.contains("producerIndex"))
        XCTAssertTrue(simulation.contains("consumerIndex"))
        XCTAssertFalse(simulation.contains("let snapshot = state"))

        let version = try String(
            contentsOf: repo.appendingPathComponent("project.yml"),
            encoding: .utf8
        )
        XCTAssertTrue(version.contains("MARKETING_VERSION: \"2.0.24\""))
    }

    private func populateLargeVillage(_ engine: GameEngine) {
        DesirePaths.ensureStorage(&engine.state)
        var nextOrigin = 8
        let kinds: [BuildingKind] = [
            .woodcutter, .sawmill, .wheatFarm, .mill, .bakery, .waterworks, .hunter,
            .fisher, .quarry, .granary, .barracks, .wall, .defenseTower, .smallHouse
        ]
        while engine.state.buildings.count < 48 {
            let kind = kinds[engine.state.buildings.count % kinds.count]
            let origin = GridPoint(nextOrigin % 80 + 8, (nextOrigin / 7) % 70 + 10)
            nextOrigin += 3
            if engine.state.building(at: origin) != nil { continue }
            if kind == .wall {
                if engine.state.map.terrain(at: origin) != .plains { continue }
            } else if Placement.validate(kind: kind, origin: origin, rotation: 0, state: engine.state) != nil {
                continue
            }
            let id = engine.state.allocateBuildingID()
            var building = Building(
                id: id,
                kind: kind,
                origin: origin,
                rotation: 0,
                phase: .active,
                progress: 1,
                neededPlanks: 0,
                neededStone: 0,
                buildOrder: id
            )
            if let profession = Catalog.definition(for: kind).profession {
                let personID = engine.state.allocatePersonID()
                var person = Person(id: personID, x: Double(origin.x), y: Double(origin.y))
                person.profession = profession
                person.buildingID = id
                engine.state.people.append(person)
                building.workerIDs.append(personID)
            }
            engine.state.buildings.append(building)
        }
        while engine.state.people.count < 124 {
            let id = engine.state.allocatePersonID()
            engine.state.people.append(Person(id: id, x: 50, y: 50))
        }
        WallLink.refreshWallRotations(&engine.state)
    }
}
