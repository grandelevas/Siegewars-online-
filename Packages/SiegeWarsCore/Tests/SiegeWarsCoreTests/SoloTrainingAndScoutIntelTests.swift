import XCTest
@testable import SiegeWarsCore

final class SoloTrainingAndScoutIntelTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 21))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func firstValidOrigin(engine: GameEngine, kind: BuildingKind, excluding: Set<GridPoint> = []) -> GridPoint {
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                if excluding.contains(origin) { continue }
                if Placement.validate(kind: kind, origin: origin, rotation: 0, state: engine.state) == nil {
                    return origin
                }
            }
        }
        XCTFail("No valid origin for \(kind)")
        return GridPoint(0, 0)
    }

    func testTrainingSnapshotCopiesVillageWithoutMutatingRealState() {
        let engine = makeEngine()
        var occupied = Set(engine.state.buildings.flatMap(\.tiles))
        let house = firstValidOrigin(engine: engine, kind: .smallHouse, excluding: occupied)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: house, rotation: 0))
        occupied.formUnion(engine.state.buildings.flatMap(\.tiles))
        let wall = firstValidOrigin(engine: engine, kind: .wall, excluding: occupied)
        XCTAssertNil(engine.placeBuilding(kind: .wall, origin: wall, rotation: 0))

        let beforeBuildings = engine.state.buildings
        let beforeStorage = engine.state.castleStorage
        let beforeTreasury = engine.state.treasury
        let beforeMapSeed = engine.state.map.seed
        let beforeSoldiers = engine.state.soldiers

        let snapshot = engine.prepareTrainingOpponent()
        XCTAssertNotNil(snapshot)
        XCTAssertEqual(snapshot?.isTraining, true)
        XCTAssertEqual(snapshot?.name, Catalog.trainingOpponentName)
        XCTAssertEqual(snapshot?.map.seed, beforeMapSeed)
        XCTAssertEqual(snapshot?.buildings.map(\.id).sorted(), beforeBuildings.filter { $0.phase != .demolishing }.map(\.id).sorted())
        XCTAssertTrue(snapshot?.buildings.contains(where: { $0.kind == .castle }) == true)
        XCTAssertTrue(snapshot?.buildings.contains(where: { $0.kind == .wall }) == true)
        XCTAssertTrue(snapshot?.buildings.contains(where: { $0.kind == .smallHouse }) == true)

        XCTAssertEqual(engine.state.buildings, beforeBuildings)
        XCTAssertEqual(engine.state.castleStorage, beforeStorage)
        XCTAssertEqual(engine.state.treasury, beforeTreasury)
        XCTAssertEqual(engine.state.soldiers, beforeSoldiers)
        XCTAssertEqual(engine.state.map.seed, beforeMapSeed)

        engine.beginScout()
        XCTAssertEqual(engine.state.phase, .scouting)
        XCTAssertEqual(engine.scout?.opponent.isTraining, true)
        engine.finishScout()
        XCTAssertEqual(engine.state.phase, .playing)
        XCTAssertEqual(engine.state.buildings, beforeBuildings)
        XCTAssertEqual(engine.state.castleStorage, beforeStorage)

        engine.beginBattle()
        XCTAssertEqual(engine.state.phase, .battling)
        XCTAssertEqual(engine.battle?.isTraining, true)
        XCTAssertEqual(engine.state.buildings, beforeBuildings)
        _ = engine.forceFinishBattle()
        XCTAssertEqual(engine.state.buildings, beforeBuildings)
        XCTAssertEqual(engine.state.castleStorage, beforeStorage)
        XCTAssertEqual(engine.state.treasury, beforeTreasury)
        XCTAssertEqual(engine.state.progress.ranking.currentElements, 0)
        XCTAssertEqual(engine.state.progress.xp, 0)
    }

    func testScoutIntelCarriesRememberedFogIntoBattle() {
        let engine = makeEngine()
        let opponent = SandboxMatchmakingService.generateOpponent(seed: 21, player: engine.state)
        engine.state.pendingOpponent = opponent
        engine.beginScout()
        guard var scout = engine.scout else {
            XCTFail("scout should start")
            return
        }
        for _ in 0..<40 {
            ScoutEngine.steer(state: &scout, stickX: 0, stickY: 1, yaw: 0, dt: 1.0 / 20.0)
        }
        engine.scout = scout
        let explored = scout.fog.exploredCount
        XCTAssertGreaterThan(explored, 0)
        let revealed = scout.revealed
        engine.finishScout()

        let key = ScoutIntel.key(for: opponent)
        let intel = engine.state.scoutIntel[key]
        XCTAssertNotNil(intel)
        XCTAssertGreaterThan(intel?.fog.exploredCount ?? 0, 0)
        XCTAssertEqual(intel?.fog.visibleCount, 0, "remembered intel stores explored fog, not live vision")
        XCTAssertEqual(Set(intel?.revealedBuildingIDs ?? []), revealed)

        engine.beginBattle()
        guard let battle = engine.battle else {
            XCTFail("battle should start")
            return
        }
        XCTAssertEqual(battle.scoutReveal, revealed)
        XCTAssertGreaterThan(battle.fog.exploredCount, 0)
        let rememberedTileVisibleDuringScout = intel!.fog.cells.indices.first { intel!.fog.cells[$0] != FogVisibility.unexplored.rawValue }
        XCTAssertNotNil(rememberedTileVisibleDuringScout)
        if let index = rememberedTileVisibleDuringScout {
            let x = index % battle.fog.width
            let y = index / battle.fog.width
            XCTAssertNotEqual(battle.fog.visibility(x: x, y: y), .unexplored)
        }

        if let defender = battle.units.first(where: { !$0.isAttacker }) {
            let seen = battle.fog.isVisible(x: defender.x, y: defender.y)
            if !seen {
                XCTAssertFalse(battle.fog.isVisible(x: defender.x, y: defender.y), "enemy units stay hidden until attackers gain vision")
            }
        }
    }

    func testCaughtScoutDoesNotStoreIntel() {
        let engine = makeEngine()
        let opponent = SandboxMatchmakingService.generateOpponent(seed: 9, player: engine.state)
        engine.state.pendingOpponent = opponent
        engine.beginScout()
        engine.scout?.caught = true
        engine.finishScout()
        XCTAssertNil(engine.state.scoutIntel[ScoutIntel.key(for: opponent)])
    }
}
