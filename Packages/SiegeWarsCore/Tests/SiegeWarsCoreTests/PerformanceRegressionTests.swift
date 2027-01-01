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
        XCTAssertTrue(finding.contains("maxExpansions"))
        XCTAssertTrue(finding.contains("tickSearchBudget"))

        let session = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Game/GameSession.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(session.contains("saveQueue.async"))
        XCTAssertTrue(session.contains("let worker = GameEngine(state: snapshot)"))
        XCTAssertTrue(castle.contains("session.isSkippingTime || session.isCatchingUp"))
        XCTAssertTrue(castle.contains("buildingNodes"))
        XCTAssertTrue(castle.contains("buildingNodeSignatures"))
        XCTAssertFalse(castle.contains("buildingRoot.childNodes.forEach { $0.removeFromParentNode() }"))
    }

    func testLargeVillageTicksStayWithinFrameBudgetAtDawn() {
        let engine = makeEngine()
        populateLargeVillage(engine)
        XCTAssertGreaterThanOrEqual(engine.state.people.count, 124)
        XCTAssertGreaterThanOrEqual(engine.state.buildings.count, 40)

        engine.state.gameTime = DayNightCycle.cycleSeconds - 0.2
        for _ in 0..<4 {
            engine.tick(realDelta: 1.0 / 30.0)
        }
        var samples: [Double] = []
        samples.reserveCapacity(24)
        for _ in 0..<24 {
            let started = Date()
            engine.tick(realDelta: 1.0 / 30.0)
            samples.append(Date().timeIntervalSince(started))
        }
        let average = samples.reduce(0, +) / Double(samples.count)
        let peak = samples.max() ?? 1
        // Debug CI machines are slower than a phone frame. These ceilings still
        // catch the multi-hundred-millisecond dawn stalls from unbounded A*.
        XCTAssertLessThan(average, 0.045, "tick average \(average)s exceeded the village budget")
        XCTAssertLessThan(peak, 0.150, "peak tick \(peak)s stalled the village loop")
        XCTAssertTrue(samples.allSatisfy { $0 < 0.150 }, "a village tick exceeded the 150ms stall ceiling")
    }

    func testPathfindingStopsQuicklyWhenTheGoalIsUnreachable() {
        var terrain = Array(repeating: Terrain.plains, count: 100 * 100)
        for y in 0..<100 {
            terrain[y * 100 + 50] = .water
        }
        let map = GameMap(terrain: terrain, trees: Array(repeating: false, count: 10_000), seed: 3)
        let started = Date()
        let path = Pathfinding.findPath(
            from: GridPoint(2, 2),
            to: GridPoint(90, 90),
            map: map,
            blocked: { point in !map.terrain(at: point).isWalkableForCarrier }
        )
        XCTAssertNil(path)
        XCTAssertLessThan(Date().timeIntervalSince(started), 0.050)
    }

    func testSparsePathSaveRoundTripsWithoutDenseTenThousandArrays() throws {
        let engine = makeEngine()
        let tile = firstPlains(engine: engine)
        for _ in 0..<Int(Catalog.pathEstablishedWear) {
            DesirePaths.recordStep(&engine.state, at: tile)
        }
        let data = try engine.exportJSON()
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(object["pathWear"])
        XCTAssertNotNil(object["pathWearSparse"])
        let restored = GameEngine()
        try restored.importJSON(data)
        XCTAssertEqual(DesirePaths.surface(on: restored.state, at: tile), .dirt)
        XCTAssertEqual(restored.state.pathWear.count, restored.state.map.size * restored.state.map.size)
    }

    private func populateLargeVillage(_ engine: GameEngine) {
        DesirePaths.ensureStorage(&engine.state)
        var nextOrigin = 8
        let kinds: [BuildingKind] = [
            .woodcutter, .sawmill, .wheatFarm, .mill, .bakery, .waterworks, .hunter,
            .fisher, .quarry, .granary, .barracks, .wall, .defenseTower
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
        for y in 40..<60 {
            for x in 40..<60 {
                DesirePaths.recordStep(&engine.state, at: GridPoint(x, y), amount: 8)
            }
        }
        WallLink.refreshWallRotations(&engine.state)
    }
}
