import XCTest
@testable import SiegeWarsCore

final class FastForwardCrashTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        DesirePaths.ensureStorage(&engine.state)
        return engine
    }

    func testLargeVillageFastForwardHourAndSixHoursStayFiniteAndFast() {
        let hourEngine = makeEngine()
        populateLargeVillage(hourEngine)
        XCTAssertGreaterThanOrEqual(hourEngine.state.people.count, 124)
        XCTAssertGreaterThanOrEqual(hourEngine.state.buildings.count, 40)
        hourEngine.state.gameTime = 3 * 3600
        let hourAge = hourEngine.state.villageAgeSeconds
        let hourLogsBefore = stored(hourEngine.state, good: .logs) + stored(hourEngine.state, good: .planks)
        let hourStart = Date()
        hourEngine.skipOffline(hours: 1)
        let hourElapsed = Date().timeIntervalSince(hourStart)
        // Debug CI is slower than a phone; macos-15 took 2.6s for this 1h skip.
        // Release on this machine finishes both skips in well under 1s.
        XCTAssertLessThan(hourElapsed, 4.0, "1h skip on a 124-villager village took \(hourElapsed)s")
        XCTAssertEqual(hourEngine.state.gameTime, 4 * 3600, accuracy: 0.01)
        XCTAssertEqual(hourEngine.state.villageAgeSeconds, hourAge + 3600, accuracy: 0.01)
        XCTAssertEqual(DayNightCycle.phase(at: hourEngine.state.gameTime), .day)
        XCTAssertGreaterThanOrEqual(stored(hourEngine.state, good: .logs) + stored(hourEngine.state, good: .planks), hourLogsBefore)
        assertFinitePlayableState(hourEngine.state)

        let sixEngine = makeEngine()
        populateLargeVillage(sixEngine)
        sixEngine.state.gameTime = 5 * 3600
        let sixAge = sixEngine.state.villageAgeSeconds
        let sixStart = Date()
        sixEngine.skipOffline(hours: 6)
        let sixElapsed = Date().timeIntervalSince(sixStart)
        XCTAssertLessThan(sixElapsed, 4.0, "6h skip on a 124-villager village took \(sixElapsed)s")
        XCTAssertEqual(sixEngine.state.gameTime, 11 * 3600, accuracy: 0.01)
        XCTAssertEqual(sixEngine.state.villageAgeSeconds, sixAge + 6 * 3600, accuracy: 0.01)
        XCTAssertEqual(DayNightCycle.phase(at: sixEngine.state.gameTime), .night)
        XCTAssertGreaterThan(sixEngine.state.people.count, 0)
        assertFinitePlayableState(sixEngine.state)
    }

    func testSkipHoursSnapshotsStateOffTheMainActor() throws {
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
        XCTAssertTrue(session.contains("let snapshot = engine.state"))
        XCTAssertTrue(session.contains("let worker = GameEngine(state: snapshot)"))
        XCTAssertTrue(session.contains("worker.skipOffline(hours: hours)"))
        XCTAssertTrue(session.contains("self.engine.replaceState(updated)"))
        XCTAssertTrue(session.contains("timer?.invalidate()"))
        XCTAssertFalse(session.contains("engine.skipOffline(hours: hours)"))

        let village = try String(
            contentsOf: repo.appendingPathComponent("SiegeWarsOnline/Render3D/Castle3DScene.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(village.contains("session.isSkippingTime || session.isCatchingUp"))
    }

    private func stored(_ state: GameState, good: Good) -> Int {
        state.castleStorage.amount(of: good)
            + state.buildings.reduce(0) { $0 + $1.inputBuffer.amount(of: good) + $1.outputBuffer.amount(of: good) }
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
        engine.tick(realDelta: 1)
        WallLink.refreshWallRotations(&engine.state)
    }

    private func assertFinitePlayableState(_ state: GameState) {
        XCTAssertTrue(state.gameTime.isFinite)
        XCTAssertTrue(state.villageAgeSeconds.isFinite)
        XCTAssertGreaterThanOrEqual(state.villageAgeSeconds, 0)
        XCTAssertGreaterThanOrEqual(state.treasury, 0)
        XCTAssertGreaterThanOrEqual(state.donkeys, 0)
        XCTAssertLessThanOrEqual(state.haulQueue.count, 400)
        XCTAssertLessThanOrEqual(state.wildlife.count, VillageLife.wildlifeCap)
        for person in state.people {
            XCTAssertTrue(person.x.isFinite && person.y.isFinite, "person \(person.id) has non-finite position")
        }
        for animal in state.wildlife {
            XCTAssertTrue(animal.x.isFinite && animal.y.isFinite, "wildlife \(animal.id) has non-finite position")
        }
        for building in state.buildings {
            XCTAssertTrue(building.progress.isFinite)
            XCTAssertTrue(building.productionProgress.isFinite)
            XCTAssertGreaterThanOrEqual(building.progress, 0)
            XCTAssertGreaterThanOrEqual(building.deliveredPlanks, 0)
            XCTAssertGreaterThanOrEqual(building.deliveredStone, 0)
        }
        for good in Good.allCases {
            XCTAssertGreaterThanOrEqual(state.castleStorage.amount(of: good), 0)
        }
    }
}
