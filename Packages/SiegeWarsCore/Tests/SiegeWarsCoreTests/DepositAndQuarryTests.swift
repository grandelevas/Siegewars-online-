import XCTest
@testable import SiegeWarsCore

final class DepositAndQuarryTests: XCTestCase {
    func testDistinctDepositTypesExistOnGeneratedMaps() {
        let map = MapGenerator.generate(seed: 21)
        XCTAssertEqual(map.count(of: .stone), MapGenerator.stoneDeposits)
        XCTAssertEqual(map.count(of: .coal), MapGenerator.coalDeposits)
        XCTAssertEqual(map.count(of: .iron), MapGenerator.ironDeposits)
        XCTAssertEqual(map.count(of: .gold), MapGenerator.goldDeposits)
        XCTAssertGreaterThan(map.count(of: .mountains), 0)
        XCTAssertEqual(map.resourceSignature().filter { MapGenerator.fairSignature()[$0.key] != nil }, MapGenerator.fairSignature())

        XCTAssertEqual(Terrain.stone.depositKind, .stone)
        XCTAssertEqual(Terrain.mountains.depositKind, .stone)
        XCTAssertEqual(Terrain.coal.depositKind, .coal)
        XCTAssertEqual(Terrain.iron.depositKind, .iron)
        XCTAssertEqual(Terrain.gold.depositKind, .gold)
        XCTAssertEqual(DepositKind.stone.polishName, "Kamień")
        XCTAssertEqual(DepositKind.coal.polishName, "Węgiel")
        XCTAssertEqual(DepositKind.iron.polishName, "Żelazo")
        XCTAssertEqual(DepositKind.gold.polishName, "Złoto")
        XCTAssertNotEqual(DepositKind.stone.polishName, DepositKind.coal.polishName)
    }

    func testQuarryHighlightsStoneAndValidatesPlacement() {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        let highlights = Deposits.highlightTiles(for: .quarry, on: engine.state.map)
        XCTAssertFalse(highlights.isEmpty)
        XCTAssertTrue(highlights.contains { engine.state.map.terrain(at: $0) == .stone || engine.state.map.terrain(at: $0) == .mountains })

        var valid: GridPoint?
        var invalid: GridPoint?
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                if Deposits.quarryPlacementIsValid(origin: origin, rotation: 0, state: engine.state) {
                    valid = origin
                } else if Placement.validate(kind: .smallHouse, origin: origin, rotation: 0, state: engine.state) == nil {
                    invalid = origin
                }
            }
        }
        XCTAssertNotNil(valid)
        XCTAssertNil(engine.placeBuilding(kind: .quarry, origin: valid!, rotation: 0))
        if let invalid, !Placement.hasNearbySource(kind: .quarry, tiles: Placement.footprintTiles(kind: .quarry, origin: invalid, rotation: 0), map: engine.state.map) {
            XCTAssertEqual(Placement.validate(kind: .quarry, origin: invalid, rotation: 0, state: engine.state), .invalidTerrain)
        }
        XCTAssertEqual(Catalog.definition(for: .quarry).gatherTerrain.contains(.stone), true)
        XCTAssertFalse(Deposits.highlightTiles(for: .coalMine, on: engine.state.map).isEmpty)
        XCTAssertFalse(Deposits.highlightTiles(for: .ironMine, on: engine.state.map).isEmpty)
        XCTAssertFalse(Deposits.highlightTiles(for: .goldMine, on: engine.state.map).isEmpty)
    }
}
