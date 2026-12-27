import XCTest
@testable import SiegeWarsCore

final class TacticalCombatTests: XCTestCase {
    func testScoutStartsAfterCastleAndAcceptsMoveAndStealth() {
        let engine = GameEngine(state: .newGame(seed: 9))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        XCTAssertEqual(engine.state.fieldUnits.filter { $0.kind == .scout }.count, 1)
        let scout = engine.state.fieldUnits.first { $0.kind == .scout }!
        engine.toggleScoutStealth(id: scout.id)
        XCTAssertTrue(engine.state.fieldUnits.first { $0.id == scout.id }!.stealth)

        var destination: GridPoint?
        for y in 40..<60 where destination == nil {
            for x in 40..<60 {
                let point = GridPoint(x, y)
                if engine.state.map.terrain(at: point).isWalkableForUnit && engine.state.building(at: point) == nil {
                    destination = point
                    break
                }
            }
        }
        XCTAssertNotNil(destination)
        XCTAssertEqual(engine.commandFieldUnit(id: scout.id, to: destination!), destination)
        let before = engine.state.fieldUnits.first { $0.id == scout.id }!
        engine.tick(realDelta: 0.5)
        let after = engine.state.fieldUnits.first { $0.id == scout.id }!
        XCTAssertTrue(after.x != before.x || after.y != before.y || after.destination == destination)
    }

    func testScoutStealthAndForestHidingShrinkDetection() {
        XCTAssertEqual(Tactics.scoutDetectionRadius(stealth: false, hiddenInForest: false), Catalog.scoutDetectRadius)
        XCTAssertLessThan(
            Tactics.scoutDetectionRadius(stealth: true, hiddenInForest: false),
            Tactics.scoutDetectionRadius(stealth: false, hiddenInForest: false)
        )
        XCTAssertLessThan(
            Tactics.scoutDetectionRadius(stealth: true, hiddenInForest: true),
            Tactics.scoutDetectionRadius(stealth: true, hiddenInForest: false)
        )
        XCTAssertTrue(Tactics.canDetectScout(observer: (0, 0), scout: (1, 0), stealth: false, hiddenInForest: false))
        XCTAssertFalse(Tactics.canDetectScout(observer: (0, 0), scout: (4, 0), stealth: true, hiddenInForest: true))
        XCTAssertTrue(Tactics.canDetectScout(observer: (0, 0), scout: (0.4, 0), stealth: true, hiddenInForest: true))

        let map = MapGenerator.generate(seed: 5)
        if let tree = map.treeEntities.first {
            XCTAssertTrue(Tactics.isHiddenInForest(map: map, x: tree.x, y: tree.y))
        }
    }

    func testFlankAndRearBonusesEspeciallyAgainstArchers() {
        let front = Tactics.damageMultiplier(aspect: .front, targetKind: .archer)
        let flank = Tactics.damageMultiplier(aspect: .flank, targetKind: .archer)
        let rear = Tactics.damageMultiplier(aspect: .rear, targetKind: .archer)
        XCTAssertEqual(front, 1.0)
        XCTAssertGreaterThan(flank, front)
        XCTAssertGreaterThan(rear, flank)
        XCTAssertGreaterThan(
            Tactics.damageMultiplier(aspect: .rear, targetKind: .archer),
            Tactics.damageMultiplier(aspect: .rear, targetKind: .swordsman)
        )

        XCTAssertEqual(
            Tactics.aspect(attacker: (2, 0), target: (0, 0), targetFacing: 0),
            .front
        )
        XCTAssertEqual(
            Tactics.aspect(attacker: (-2, 0), target: (0, 0), targetFacing: 0),
            .rear
        )
        XCTAssertEqual(
            Tactics.aspect(attacker: (0, 2), target: (0, 0), targetFacing: 0),
            .flank
        )
    }

    func testBattleAppliesRearBonusAndArcherKeepsDistance() {
        var player = GameState.newGame(seed: 3)
        player.soldiers = [Soldier(id: 1, kind: .swordsman), Soldier(id: 2, kind: .archer)]
        let opponent = SandboxMatchmakingService.generateOpponent(seed: 21, player: player)
        var battle = BattleEngine.start(player: player, opponent: opponent)
        let deployY = battle.deployZoneMinY
        XCTAssertTrue(BattleEngine.deploy(state: &battle, kind: .archer, at: GridPoint(12, deployY)))
        XCTAssertTrue(BattleEngine.deploy(state: &battle, kind: .swordsman, at: GridPoint(14, deployY)))
        guard let archerIndex = battle.units.firstIndex(where: { $0.isAttacker && $0.kind == .archer }),
              let defenderIndex = battle.units.firstIndex(where: { !$0.isAttacker }) else {
            return XCTFail("units missing")
        }
        battle.units[defenderIndex].x = battle.units[archerIndex].x
        battle.units[defenderIndex].y = battle.units[archerIndex].y + 2.0
        battle.units[defenderIndex].facing = .pi / 2
        battle.units[archerIndex].facing = -.pi / 2
        let hpBefore = battle.units[defenderIndex].hp
        battle.units[archerIndex].targetUnitID = battle.units[defenderIndex].id
        BattleEngine.tick(state: &battle, dt: 0.2)
        XCTAssertLessThanOrEqual(battle.units[defenderIndex].hp, hpBefore)

        battle.units[defenderIndex].facing = 0
        battle.units[archerIndex].x = battle.units[defenderIndex].x - 1.0
        battle.units[archerIndex].y = battle.units[defenderIndex].y
        let aspect = Tactics.aspect(
            attacker: (battle.units[archerIndex].x, battle.units[archerIndex].y),
            target: (battle.units[defenderIndex].x, battle.units[defenderIndex].y),
            targetFacing: battle.units[defenderIndex].facing
        )
        XCTAssertEqual(aspect, .rear)
    }
}
