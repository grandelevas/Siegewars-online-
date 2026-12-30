import XCTest
@testable import SiegeWarsCore

final class DayNightAndTimeSkipTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func testDayNightCycleIsSixHoursDayThenSixHoursNight() {
        XCTAssertEqual(DayNightCycle.daySeconds, 6 * 3600)
        XCTAssertEqual(DayNightCycle.nightSeconds, 6 * 3600)
        XCTAssertEqual(DayNightCycle.cycleSeconds, 12 * 3600)

        XCTAssertEqual(DayNightCycle.phase(at: 0), .day)
        XCTAssertEqual(DayNightCycle.phase(at: 6 * 3600 - 1), .day)
        XCTAssertEqual(DayNightCycle.phase(at: 6 * 3600), .night)
        XCTAssertEqual(DayNightCycle.phase(at: 12 * 3600 - 1), .night)
        XCTAssertEqual(DayNightCycle.phase(at: 12 * 3600), .day)
        XCTAssertEqual(DayNightCycle.phase(at: 24 * 3600), .day)

        XCTAssertEqual(DayNightCycle.clockText(gameTime: 3 * 3600 + 15 * 60), "03:15")
        XCTAssertEqual(DayNightCycle.phaseLabel(gameTime: 3 * 3600), "Dzień")
        XCTAssertEqual(DayNightCycle.phaseLabel(gameTime: 7 * 3600), "Noc")
        XCTAssertEqual(DayNightCycle.clockText(gameTime: 7 * 3600 + 40 * 60), "01:40")
    }

    func testNightLightingStaysReadable() {
        let midnight = DayNightCycle.sample(at: 9 * 3600)
        XCTAssertEqual(midnight.phase, .night)
        XCTAssertGreaterThan(midnight.skyColor.luminance, 0.16)
        XCTAssertGreaterThan(midnight.ambientIntensity, 280)
        XCTAssertGreaterThan(midnight.keyIntensity, 500)
        XCTAssertGreaterThan(midnight.fillIntensity, 220)

        let noon = DayNightCycle.sample(at: 3 * 3600)
        XCTAssertEqual(noon.phase, .day)
        XCTAssertGreaterThan(noon.daylight, 0.95)
        XCTAssertGreaterThan(noon.keyIntensity, midnight.keyIntensity)
        XCTAssertGreaterThan(noon.skyColor.luminance, midnight.skyColor.luminance)
    }

    func testVillageAgeAdvancesWithSimulationAndFormatsCleanly() {
        let engine = makeEngine()
        XCTAssertEqual(engine.state.villageAgeSeconds, 0, accuracy: 0.001)
        engine.skipOffline(hours: 1)
        XCTAssertEqual(engine.state.villageAgeSeconds, 3600, accuracy: 1)
        XCTAssertEqual(engine.state.gameTime, 3600, accuracy: 1)
        XCTAssertEqual(DayNightCycle.villageAgeText(ageSeconds: engine.state.villageAgeSeconds), "Dzień 1 · 01:00")
        XCTAssertEqual(DayNightCycle.villageDayText(ageSeconds: engine.state.villageAgeSeconds), "Dzień 1")
        XCTAssertEqual(DayNightCycle.villageDayNumber(ageSeconds: 12 * 3600), 2)
        XCTAssertEqual(DayNightCycle.compactAgeText(ageSeconds: 28 * 3600), "Wiek: 1d 4h")
    }

    func testTwentyFourHourSkipAdvancesAgeAndDayNightWithoutInvalidState() {
        let engine = makeEngine()
        let startAge = engine.state.villageAgeSeconds
        let startPhase = DayNightCycle.phase(at: engine.state.gameTime)

        engine.skipOffline(hours: 24)

        XCTAssertEqual(engine.state.villageAgeSeconds, startAge + 24 * 3600, accuracy: 1)
        XCTAssertEqual(engine.state.gameTime, 24 * 3600, accuracy: 1)
        XCTAssertEqual(DayNightCycle.phase(at: engine.state.gameTime), startPhase)
        XCTAssertEqual(DayNightCycle.villageDayNumber(ageSeconds: engine.state.villageAgeSeconds), 3)
        assertFinitePlayableState(engine.state)
    }

    func testRepeatedTwentyFourHourSkipsStayBoundedAndFinite() {
        let engine = makeEngine()
        for hop in 1...3 {
            engine.skipOffline(hours: 24)
            XCTAssertEqual(engine.state.villageAgeSeconds, Double(hop) * 24 * 3600, accuracy: 2)
            assertFinitePlayableState(engine.state)
        }
        XCTAssertEqual(DayNightCycle.phase(at: engine.state.gameTime), .day)
        XCTAssertLessThanOrEqual(engine.state.wildlife.count, 48)
        XCTAssertLessThanOrEqual(engine.state.haulQueue.count, 400)
        XCTAssertLessThanOrEqual(engine.state.people.count, max(engine.state.civilianCap, Catalog.startingCivilians) + 8)
    }

    func testOlderSavesDecodeVillageAgeFromGameTime() throws {
        let engine = makeEngine()
        engine.skipOffline(hours: 2)
        let encoded = try Persistence.encode(engine.state)
        var object = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        object.removeValue(forKey: "villageAgeSeconds")
        let stripped = try JSONSerialization.data(withJSONObject: object)
        let restored = try Persistence.decode(stripped)
        XCTAssertEqual(restored.villageAgeSeconds, restored.gameTime, accuracy: 0.001)
        XCTAssertEqual(restored.gameTime, engine.state.gameTime, accuracy: 0.001)
    }

    func testVillageAgeRoundTrip() throws {
        let engine = makeEngine()
        engine.skipOffline(hours: 3)
        let restored = GameEngine()
        try restored.importJSON(try engine.exportJSON())
        XCTAssertEqual(restored.state.villageAgeSeconds, engine.state.villageAgeSeconds, accuracy: 0.001)
    }

    private func assertFinitePlayableState(_ state: GameState) {
        XCTAssertTrue(state.gameTime.isFinite)
        XCTAssertTrue(state.villageAgeSeconds.isFinite)
        XCTAssertGreaterThanOrEqual(state.villageAgeSeconds, 0)
        XCTAssertGreaterThanOrEqual(state.treasury, 0)
        XCTAssertGreaterThanOrEqual(state.donkeys, 0)
        for person in state.people {
            XCTAssertTrue(person.x.isFinite && person.y.isFinite, "person \(person.id) has non-finite position")
        }
        for animal in state.wildlife {
            XCTAssertTrue(animal.x.isFinite && animal.y.isFinite, "wildlife \(animal.id) has non-finite position")
        }
        for unit in state.fieldUnits {
            XCTAssertTrue(unit.x.isFinite && unit.y.isFinite, "unit \(unit.id) has non-finite position")
        }
        for building in state.buildings {
            XCTAssertTrue(building.progress.isFinite)
            XCTAssertTrue(building.productionProgress.isFinite)
            XCTAssertGreaterThanOrEqual(building.deliveredPlanks, 0)
            XCTAssertGreaterThanOrEqual(building.deliveredStone, 0)
        }
        for good in Good.allCases {
            XCTAssertGreaterThanOrEqual(state.castleStorage.amount(of: good), 0)
        }
    }
}
