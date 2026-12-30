import XCTest
@testable import SiegeWarsCore

final class SaveCompatibilityTests: XCTestCase {
    func testV206SaveWithoutScoutIntelOrTrainingFlagDecodes() throws {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        let opponent = SandboxMatchmakingService.generateOpponent(seed: 7, player: engine.state)
        engine.state.pendingOpponent = opponent
        engine.state.scoutIntel["legacy"] = ScoutIntel(
            targetKey: "legacy",
            fog: FogOfWar(width: 4, height: 4),
            revealedBuildingIDs: [1]
        )

        let current = try engine.exportJSON()
        let v206 = try stripV207Keys(from: current)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: v206) as? [String: Any])
        XCTAssertNil(object["scoutIntel"])
        if let pending = object["pendingOpponent"] as? [String: Any] {
            XCTAssertNil(pending["isTraining"])
        } else {
            XCTFail("v2.0.6-shaped save should keep pendingOpponent")
        }

        let restored = GameEngine()
        try restored.importJSON(v206)
        XCTAssertEqual(restored.state.map.seed, engine.state.map.seed)
        XCTAssertEqual(restored.state.buildings.map(\.id), engine.state.buildings.map(\.id))
        XCTAssertEqual(restored.state.castle?.origin, engine.state.castle?.origin)
        XCTAssertEqual(restored.state.people.count, engine.state.people.count)
        XCTAssertEqual(restored.state.castleStorage, engine.state.castleStorage)
        XCTAssertTrue(restored.state.scoutIntel.isEmpty)
        XCTAssertEqual(restored.state.pendingOpponent?.name, opponent.name)
        XCTAssertEqual(restored.state.pendingOpponent?.isTraining, false)
        XCTAssertEqual(restored.state.phase, .playing)
        XCTAssertNotNil(restored.state.castle)
        XCTAssertTrue(restored.state.buildings.allSatisfy { !$0.isPaused })
    }

    func testOpponentCastleDecodesWithoutTrainingFlag() throws {
        let engine = GameEngine(state: .newGame(seed: 11))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        let opponent = SandboxMatchmakingService.generateOpponent(seed: 3, player: engine.state)
        let encoded = try JSONEncoder().encode(opponent)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "isTraining")
        let stripped = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(OpponentCastle.self, from: stripped)
        XCTAssertEqual(decoded.name, opponent.name)
        XCTAssertEqual(decoded.buildings.count, opponent.buildings.count)
        XCTAssertFalse(decoded.isTraining)
    }

    private func stripV207Keys(from data: Data) throws -> Data {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "scoutIntel")
        if var pending = object["pendingOpponent"] as? [String: Any] {
            pending.removeValue(forKey: "isTraining")
            object["pendingOpponent"] = pending
        }
        return try JSONSerialization.data(withJSONObject: object)
    }
}
