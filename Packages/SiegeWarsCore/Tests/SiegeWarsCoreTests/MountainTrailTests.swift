import XCTest
@testable import SiegeWarsCore

final class MountainTrailTests: XCTestCase {
    func testGeneratedMapsContainPeaksAndWalkableTrails() {
        let map = MapGenerator.generate(seed: 21)
        XCTAssertGreaterThanOrEqual(map.count(of: .mountainTrail), MapGenerator.mountainTrailTiles)
        XCTAssertEqual(map.count(of: .mountains) + map.count(of: .mountainTrail), MapGenerator.mountainTiles)
        XCTAssertFalse(Terrain.mountains.isWalkableForUnit)
        XCTAssertTrue(Terrain.mountainTrail.isWalkableForUnit)
        XCTAssertTrue(Terrain.forest.isWalkable)
        XCTAssertTrue(Terrain.mountainTrail.isWalkable)
        XCTAssertFalse(Terrain.mountainTrail.isWalkableForCarrier)
    }

    func testUnitsPathThroughTrailsButNotSolidPeaks() {
        var terrain = Array(repeating: Terrain.plains, count: 100 * 100)
        for y in 0..<12 {
            terrain[y * 100 + 4] = .mountains
        }
        terrain[5 * 100 + 4] = .mountainTrail
        let map = GameMap(terrain: terrain, trees: Array(repeating: false, count: 10000), seed: 3)

        let peakPath = Pathfinding.findPath(
            from: GridPoint(2, 2),
            to: GridPoint(6, 2),
            map: map,
            blocked: { !map.terrain(at: $0).isWalkableForUnit }
        )
        XCTAssertNotNil(peakPath)
        XCTAssertFalse(peakPath!.contains(where: { map.terrain(at: $0) == .mountains }))

        let trailPath = Pathfinding.findPath(
            from: GridPoint(2, 5),
            to: GridPoint(6, 5),
            map: map,
            blocked: { !map.terrain(at: $0).isWalkableForUnit }
        )
        XCTAssertNotNil(trailPath)
        XCTAssertTrue(trailPath!.contains(GridPoint(4, 5)))
        XCTAssertEqual(map.terrain(at: GridPoint(4, 5)), .mountainTrail)
    }

    func testMountainTrailAmbushBonusAndCover() {
        XCTAssertEqual(Tactics.ambushMultiplier(attackerOnTrail: true, firstStrike: true), Catalog.mountainAmbushMultiplier)
        XCTAssertEqual(Tactics.ambushMultiplier(attackerOnTrail: true, firstStrike: false), 1.0)
        XCTAssertEqual(Tactics.ambushMultiplier(attackerOnTrail: false, firstStrike: true), 1.0)
        XCTAssertLessThan(
            Tactics.scoutDetectionRadius(stealth: false, hiddenInForest: false, ambushCover: true),
            Tactics.scoutDetectionRadius(stealth: false, hiddenInForest: false, ambushCover: false)
        )

        var player = GameState.newGame(seed: 4)
        player.soldiers = [Soldier(id: 1, kind: .archer)]
        let opponent = SandboxMatchmakingService.generateOpponent(seed: 8, player: player)
        var battle = BattleEngine.start(player: player, opponent: opponent)
        let deployY = battle.deployZoneMinY
        XCTAssertTrue(BattleEngine.deploy(state: &battle, kind: .archer, at: GridPoint(10, deployY)))
        guard let attacker = battle.units.firstIndex(where: { $0.isAttacker }),
              let defender = battle.units.firstIndex(where: { !$0.isAttacker }) else {
            return XCTFail("units")
        }

        var trail: GridPoint?
        for y in 0..<battle.map.size where trail == nil {
            for x in 0..<battle.map.size {
                if battle.map.terrain(at: GridPoint(x, y)) == .mountainTrail {
                    trail = GridPoint(x, y)
                    break
                }
            }
        }
        XCTAssertNotNil(trail)
        battle.units[attacker].x = Double(trail!.x)
        battle.units[attacker].y = Double(trail!.y)
        battle.units[attacker].ambushReady = true
        battle.units[defender].x = Double(trail!.x) + 1.0
        battle.units[defender].y = Double(trail!.y)
        battle.units[defender].facing = .pi
        let hpBefore = battle.units[defender].hp
        battle.units[attacker].targetUnitID = battle.units[defender].id
        BattleEngine.tick(state: &battle, dt: 0.2)
        XCTAssertLessThan(battle.units[defender].hp, hpBefore)
        XCTAssertTrue(battle.units[attacker].lastAmbush)
        let firstDamage = hpBefore - battle.units[defender].hp

        battle.units[attacker].attackCooldown = 0
        battle.units[attacker].ambushReady = false
        var plains: GridPoint?
        for y in 0..<battle.map.size where plains == nil {
            for x in 0..<battle.map.size {
                let point = GridPoint(x, y)
                if battle.map.terrain(at: point) == .plains {
                    plains = point
                    break
                }
            }
        }
        XCTAssertNotNil(plains)
        battle.units[attacker].x = Double(plains!.x)
        battle.units[attacker].y = Double(plains!.y)
        battle.units[defender].x = Double(plains!.x) + 1.0
        battle.units[defender].y = Double(plains!.y)
        battle.units[defender].facing = .pi
        battle.units[attacker].targetUnitID = battle.units[defender].id
        let hpMid = battle.units[defender].hp
        BattleEngine.tick(state: &battle, dt: 0.2)
        let secondDamage = hpMid - battle.units[defender].hp
        XCTAssertGreaterThan(firstDamage, secondDamage)
    }
}
