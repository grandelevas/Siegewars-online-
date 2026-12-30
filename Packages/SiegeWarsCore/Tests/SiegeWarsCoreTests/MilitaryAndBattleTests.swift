import XCTest
@testable import SiegeWarsCore

final class MilitaryAndBattleTests: XCTestCase {
    func testBarracksCapAndTrainingCosts() {
        let engine = GameEngine(state: .newGame(seed: 5))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        engine.state.castleStorage.add(.sword, 1)
        engine.state.castleStorage.add(.shield, 1)
        engine.state.castleStorage.add(.armor, 1)
        engine.state.treasury = 50

        var barracksOrigin: GridPoint?
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                if Placement.validate(kind: .barracks, origin: origin, rotation: 0, state: engine.state) == nil {
                    let mask = engine.state.carrierBlockedMask()
                    let castleCenter = engine.state.castle?.center ?? GridPoint(50, 50)
                    var castle = castleCenter
                    if mask[engine.state.map.index(castleCenter)] {
                        outer: for radius in 1...12 {
                            for dy in -radius...radius {
                                for dx in -radius...radius {
                                    let point = GridPoint(castleCenter.x + dx, castleCenter.y + dy)
                                    if engine.state.map.inBounds(point), !mask[engine.state.map.index(point)] {
                                        castle = point
                                        break outer
                                    }
                                }
                            }
                        }
                    }
                    let size = Catalog.definition(for: .barracks).footprint
                    let center = GridPoint(origin.x + size.width / 2, origin.y + size.height / 2)
                    if Pathfinding.findPath(from: castle, to: center, map: engine.state.map, blockedMask: mask, allowGoalBlocked: true) != nil {
                        barracksOrigin = origin
                        break
                    }
                }
            }
            if barracksOrigin != nil { break }
        }
        XCTAssertNotNil(barracksOrigin)
        XCTAssertNil(engine.placeBuilding(kind: .barracks, origin: barracksOrigin!, rotation: 0))
        engine.skipOffline(hours: 8)
        let barracks = engine.state.buildings.first { $0.kind == .barracks && $0.isOperational }
        XCTAssertNotNil(barracks)
        guard let barracks else { return }
        XCTAssertEqual(engine.state.militaryCap, 50)
        XCTAssertNil(engine.startTraining(barracksID: barracks.id, unit: .swordsman))
        engine.skipOffline(hours: 0.2)
        XCTAssertEqual(engine.state.soldiers.count, 1)
        XCTAssertEqual(engine.state.soldiers[0].kind, .swordsman)
        XCTAssertEqual(engine.state.people.count, Catalog.startingCivilians)
    }

    func testRankingThresholds() {
        XCTAssertEqual(Ranking.attackerElements(destructionPercent: 49.9), 0)
        XCTAssertEqual(Ranking.attackerElements(destructionPercent: 50), 1)
        XCTAssertEqual(Ranking.attackerElements(destructionPercent: 75), 2)
        XCTAssertEqual(Ranking.attackerElements(destructionPercent: 100), 3)
        XCTAssertEqual(Ranking.defenderElements(destructionPercent: 25), 3)
        XCTAssertEqual(Ranking.defenderElements(destructionPercent: 25.1), 2)
        XCTAssertEqual(Ranking.defenderElements(destructionPercent: 50), 2)
        XCTAssertEqual(Ranking.defenderElements(destructionPercent: 75), 1)
        XCTAssertEqual(Ranking.defenderElements(destructionPercent: 75.1), 0)
        var ranking = RankingState()
        ranking.add(elements: 2)
        ranking.add(elements: 2)
        XCTAssertEqual(ranking.completedEmblems, 1)
        XCTAssertEqual(ranking.currentElements, 1)
    }

    func testBattleDestructionAndLoot() {
        var player = GameState.newGame(seed: 3)
        player.soldiers = [Soldier(id: 1, kind: .swordsman), Soldier(id: 2, kind: .archer)]
        let opponent = SandboxMatchmakingService.generateOpponent(seed: 21, player: player)
        var battle = BattleEngine.start(player: player, opponent: opponent)
        XCTAssertTrue(battle.civiliansHidden)
        let deployY = battle.deployZoneMinY
        XCTAssertTrue(BattleEngine.deploy(state: &battle, kind: .swordsman, at: GridPoint(10, deployY)))
        BattleEngine.select(state: &battle, ids: battle.units.filter(\.isAttacker).map(\.id))
        if let wall = battle.buildings.first(where: { $0.kind == .wall }) {
            BattleEngine.command(state: &battle, target: wall.origin)
        }
        for _ in 0..<400 {
            BattleEngine.tick(state: &battle, dt: 0.5)
        }
        let destruction = BattleEngine.destructionPercent(battle)
        XCTAssertGreaterThanOrEqual(destruction, 0)
        battle.finished = true
        let result = BattleEngine.makeResult(state: battle, opponent: opponent, player: &player)
        XCTAssertEqual(result.attackerElements, Ranking.attackerElements(destructionPercent: result.destructionPercent))
        XCTAssertEqual(player.soldiers[0].hp, player.soldiers[0].maxHP)
    }

    func testScoutReportPartialIntel() {
        let player = GameState.newGame(seed: 8)
        let opponent = SandboxMatchmakingService.generateOpponent(seed: 8, player: player)
        var scout = ScoutEngine.start(opponent: opponent)
        ScoutEngine.move(state: &scout, dx: 0, dy: -20)
        let report = ScoutEngine.report(state: scout)
        XCTAssertTrue(report.partial)
    }

    func testMatchmakingProtocolSandbox() async throws {
        let service: OnlineMatchmakingService = SandboxMatchmakingService()
        let opponent = try await service.findOpponent(for: .newGame(seed: 1))
        XCTAssertFalse(opponent.buildings.isEmpty)
        XCTAssertTrue(opponent.buildings.contains { $0.kind == .castle })
    }
}
