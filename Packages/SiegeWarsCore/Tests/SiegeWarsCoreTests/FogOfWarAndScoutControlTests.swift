import XCTest
@testable import SiegeWarsCore

final class FogOfWarAndScoutControlTests: XCTestCase {
    func testFogStartsUnexploredAndScoutRevealClearsVision() {
        var fog = FogOfWar(width: 20, height: 20)
        XCTAssertEqual(fog.visibility(x: 4, y: 4), .unexplored)
        XCTAssertEqual(fog.exploredCount, 0)

        fog.reveal(x: 4.5, y: 4.5, radius: 2.2)
        XCTAssertEqual(fog.visibility(x: 4, y: 4), .visible)
        XCTAssertEqual(fog.visibility(x: 18, y: 18), .unexplored)
        XCTAssertGreaterThan(fog.visibleCount, 0)

        fog.beginFrame()
        XCTAssertEqual(fog.visibility(x: 4, y: 4), .explored)
        XCTAssertEqual(fog.visibleCount, 0)
        XCTAssertGreaterThan(fog.exploredCount, 0)

        fog.reveal(x: 10.5, y: 10.5, radius: 2)
        XCTAssertEqual(fog.visibility(x: 4, y: 4), .explored, "previously seen tiles stay explored")
        XCTAssertEqual(fog.visibility(x: 10, y: 10), .visible)

        let remembered = fog.remembered()
        XCTAssertEqual(remembered.visibility(x: 10, y: 10), .explored)
        XCTAssertEqual(remembered.visibleCount, 0)
        var battleFog = FogOfWar(width: 20, height: 20)
        battleFog.applyRemembered(remembered)
        XCTAssertEqual(battleFog.visibility(x: 4, y: 4), .explored)
        XCTAssertEqual(battleFog.visibility(x: 18, y: 18), .unexplored)
    }

    func testFogIgnoresNaNAndOutOfBoundsQueries() {
        var fog = FogOfWar(width: 8, height: 8)
        fog.reveal(x: .nan, y: .infinity, radius: .nan)
        XCTAssertEqual(fog.visibility(x: -3, y: 99), .unexplored)
        XCTAssertTrue(fog.cells.allSatisfy { FogVisibility(rawValue: $0) != nil })
    }

    func testScoutStartShroudsOpponentMapThenDiscoversAroundSpawn() {
        let player = GameState.newGame(seed: 8)
        let opponent = SandboxMatchmakingService.generateOpponent(seed: 8, player: player)
        let scout = ScoutEngine.start(opponent: opponent)
        XCTAssertEqual(scout.fog.width, opponent.map.size)
        XCTAssertGreaterThan(scout.fog.visibleCount, 0)
        XCTAssertLessThan(scout.fog.exploredCount, scout.fog.cells.count)
        XCTAssertTrue(scout.fog.isVisible(x: scout.x, y: scout.y))
        XCTAssertEqual(scout.fog.visibility(x: 2, y: 2), .unexplored)
    }

    func testJoystickSteerMovesScoutAndClearsFogAlongThePath() {
        let player = GameState.newGame(seed: 11)
        let opponent = SandboxMatchmakingService.generateOpponent(seed: 11, player: player)
        var scout = ScoutEngine.start(opponent: opponent)
        let startY = scout.y
        let startVisible = scout.fog.exploredCount
        for _ in 0..<30 {
            ScoutEngine.steer(state: &scout, stickX: 0, stickY: 1, yaw: 0, dt: 1.0 / 20.0)
        }
        XCTAssertLessThan(scout.y, startY, "stick up at yaw 0 must walk toward −Z / decreasing grid Y")
        XCTAssertGreaterThanOrEqual(scout.fog.exploredCount, startVisible)
        XCTAssertTrue(scout.x.isFinite && scout.y.isFinite)
        XCTAssertTrue(scout.fog.isVisible(x: scout.x, y: scout.y))
    }

    func testDashReconAndStealthStayOnCooldownAndDoNotCrashFog() {
        let player = GameState.newGame(seed: 4)
        let opponent = SandboxMatchmakingService.generateOpponent(seed: 4, player: player)
        var scout = ScoutEngine.start(opponent: opponent)
        ScoutEngine.toggleStealth(state: &scout)
        XCTAssertTrue(scout.stealth)
        ScoutEngine.dash(state: &scout)
        XCTAssertEqual(scout.dashRemaining, 0, "stealth blocks dash")

        ScoutEngine.toggleStealth(state: &scout)
        ScoutEngine.dash(state: &scout)
        XCTAssertGreaterThan(scout.dashRemaining, 0)
        XCTAssertGreaterThan(scout.dashCooldown, 0)

        let before = scout.fog.visibleCount
        ScoutEngine.recon(state: &scout)
        XCTAssertGreaterThanOrEqual(scout.fog.visibleCount, before)
        XCTAssertGreaterThan(scout.reconCooldown, 0)
        ScoutEngine.recon(state: &scout)
        XCTAssertGreaterThan(scout.reconCooldown, 0)

        ScoutEngine.tick(state: &scout, dt: 0.5)
        XCTAssertTrue(scout.fog.isVisible(x: scout.x, y: scout.y) || scout.caught)
    }

    func testPatrolsStayOnTheOpponentMap() {
        let player = GameState.newGame(seed: 6)
        let opponent = SandboxMatchmakingService.generateOpponent(seed: 6, player: player)
        var scout = ScoutEngine.start(opponent: opponent)
        ScoutEngine.tick(state: &scout, dt: 1.2)
        let patrols = ScoutEngine.patrols(state: scout)
        XCTAssertEqual(patrols.count, opponent.defenders.count)
        for patrol in patrols {
            XCTAssertGreaterThanOrEqual(patrol.x, 0)
            XCTAssertGreaterThanOrEqual(patrol.y, 0)
            XCTAssertLessThan(patrol.x, Double(opponent.map.size))
            XCTAssertLessThan(patrol.y, Double(opponent.map.size))
        }
    }
}
