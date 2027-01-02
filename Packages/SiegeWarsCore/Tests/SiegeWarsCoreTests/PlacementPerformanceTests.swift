import XCTest
@testable import SiegeWarsCore

final class PlacementPerformanceTests: XCTestCase {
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

    func testCachedHeightMatchesFullSampleOnVillageField() {
        let engine = makeEngine()
        let field = Heightfield3D.Field(map: engine.state.map)
        for y in stride(from: 4, through: 92, by: 7) {
            for x in stride(from: 4, through: 92, by: 7) {
                let gx = Double(x) + 0.35
                let gy = Double(y) + 0.62
                XCTAssertEqual(
                    field.height(gridX: gx, gridY: gy),
                    field.sample(gridX: gx, gridY: gy).height,
                    accuracy: 1e-9
                )
            }
        }
    }

    func testRapidPlacementValidationOnLargeVillageStaysCheap() {
        let engine = makeEngine()
        populateLargeVillage(engine)
        XCTAssertGreaterThanOrEqual(engine.state.people.count, 124)
        XCTAssertGreaterThanOrEqual(engine.state.buildings.count, 40)

        let occupied = engine.state.occupiedTiles()
        let kinds: [BuildingKind] = [
            .smallHouse, .woodcutter, .quarry, .coalMine, .wheatFarm, .fisher, .wall
        ]
        var origins: [GridPoint] = []
        origins.reserveCapacity(80)
        for y in stride(from: 6, through: 90, by: 4) {
            for x in stride(from: 6, through: 90, by: 4) {
                origins.append(GridPoint(x, y))
            }
        }

        let started = Date()
        var accepted = 0
        for step in 0..<240 {
            let kind = kinds[step % kinds.count]
            let origin = origins[step % origins.count]
            if Placement.validate(
                kind: kind,
                origin: origin,
                rotation: step % 4,
                state: engine.state,
                occupied: occupied
            ) == nil {
                accepted += 1
            }
        }
        let elapsed = Date().timeIntervalSince(started)
        XCTAssertGreaterThanOrEqual(accepted, 0)
        XCTAssertLessThan(elapsed, 0.080, "240 cached placement validations took \(elapsed)s")
    }

    func testNearestValidOriginReusesOccupancyOnCrowdedVillage() {
        let engine = makeEngine()
        populateLargeVillage(engine)
        let started = Date()
        let origin = PlacementFlow.nearestValidOrigin(
            kind: .smallHouse,
            around: GridPoint(50, 50),
            rotation: 0,
            state: engine.state
        )
        let elapsed = Date().timeIntervalSince(started)
        XCTAssertTrue(engine.state.map.inBounds(origin))
        XCTAssertLessThan(elapsed, 0.050, "nearestValidOrigin on a 124-villager village took \(elapsed)s")
    }

    func testPlacementPickingRaysStayInsideFrameSlice() {
        let engine = makeEngine()
        populateLargeVillage(engine)
        let field = Heightfield3D.Field(map: engine.state.map)
        let pose = Camera3DMath.startingPose(focusX: 150, focusZ: 150)
        for i in 0..<12 {
            _ = MapPicking.pickTerrain(
                viewX: 120.0 + Double(i) * 20,
                viewY: 90,
                viewWidth: 844,
                viewHeight: 393,
                pose: pose,
                focusY: 1.4,
                map: engine.state.map,
                field: field
            )
        }
        let started = Date()
        var hits = 0
        for i in 0..<180 {
            let viewX = 80.0 + Double(i % 18) * 36
            let viewY = 40.0 + Double(i / 18) * 28
            if MapPicking.pickTerrain(
                viewX: viewX,
                viewY: viewY,
                viewWidth: 844,
                viewHeight: 393,
                pose: pose,
                focusY: 1.4,
                map: engine.state.map,
                field: field
            ) != nil {
                hits += 1
            }
        }
        let elapsed = Date().timeIntervalSince(started)
        XCTAssertGreaterThan(hits, 40)
        // Debug CI hosts, especially macOS runners, are slower than a phone.
        // 0.45s still catches the old 2200 m / 0.4 m march that stalled placement.
        XCTAssertLessThan(elapsed, 0.450, "180 placement pick rays took \(elapsed)s")
        XCTAssertLessThan(MapPicking.pickingMaxDistance(mapSize: 100), Camera3DMath.cameraZFar)
    }

    func testPlacementDragSourcesStayDecoupledFromSwiftUIRevision() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        let session = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Game/GameSession.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(session.contains("var previewOrigin: GridPoint?"))
        XCTAssertFalse(session.contains("@Published var previewOrigin"))
        XCTAssertTrue(session.contains("publishPlacementChromeIfNeeded"))
        XCTAssertTrue(session.contains("if previewOrigin == origin { return }"))
        XCTAssertFalse(session.contains("previewOrigin = origin\n        revision += 1"))

        let castle = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Castle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertFalse(castle.contains("hitTest("))
        XCTAssertTrue(castle.contains("refreshPlacementPreview"))
        XCTAssertTrue(castle.contains("mergedDepositHighlightNode"))
        XCTAssertTrue(castle.contains("World3D.footprintCenter(field:"))
        XCTAssertTrue(castle.contains("World3D.tileCenter(field:"))
        XCTAssertTrue(castle.contains("cachedGhostOrigin"))
        XCTAssertFalse(castle.contains("depositHighlightRoot.addChildNode(\n                    tileMarker"))

        let picking = try String(
            contentsOf: repo.appendingPathComponent("Packages/SiegeWarsCore/Sources/SiegeWarsCore/MapPicking.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(picking.contains("pickingMaxDistance"))
        XCTAssertTrue(picking.contains("field.height("))
        XCTAssertFalse(picking.contains("hitTest("))

        let flow = try String(
            contentsOf: repo.appendingPathComponent("Packages/SiegeWarsCore/Sources/SiegeWarsCore/PlacementFlow.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(flow.contains("let occupied = state.occupiedTiles()"))
        XCTAssertTrue(flow.contains("occupied: occupied"))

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
