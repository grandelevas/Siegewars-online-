import XCTest
@testable import SiegeWarsCore

final class WalkingPaceAndGroundingTests: XCTestCase {
    func testVillageAndTroopSpeedsAreHumanWalkingPace() {
        XCTAssertLessThan(Catalog.carrierSpeedFoot, 1.0)
        XCTAssertLessThan(Catalog.soldierWalkSpeed, 1.0)
        XCTAssertLessThan(Catalog.scoutWalkSpeed, 1.0)
        XCTAssertLessThan(Catalog.hunterWalkSpeed, 1.0)
        XCTAssertLessThan(Catalog.battleMeleeSpeed, 1.0)
        XCTAssertGreaterThan(Catalog.carrierSpeedFoot, 0.3)
        XCTAssertGreaterThan(Catalog.scoutDashSpeed, Catalog.scoutWalkSpeed)
    }

    func testWalkPlaybackMatchesGroundVelocity() {
        let tiles = Catalog.carrierSpeedFoot
        let playback = Catalog.walkPlaybackSpeed(tilesPerSecond: tiles)
        let clipSpeed = Catalog.walkCycleMeters / Catalog.walkClipSeconds
        let world = Catalog.metersPerSecond(tilesPerSecond: tiles)
        XCTAssertEqual(playback, world / clipSpeed, accuracy: 0.05)
        XCTAssertGreaterThan(playback, 0.8)
        XCTAssertLessThan(playback, 1.8)
        XCTAssertGreaterThan(
            Catalog.walkPlaybackSpeed(tilesPerSecond: Catalog.scoutDashSpeed),
            Catalog.walkPlaybackSpeed(tilesPerSecond: Catalog.scoutWalkSpeed)
        )
    }

    func testGroundedFeetSitOnTerrainWithoutAirGap() {
        let engine = GameEngine(state: .newGame(seed: 7))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        let gridX = 50.5
        let gridY = 48.5
        let terrain = CharacterGrounding.terrainHeight(map: engine.state.map, gridX: gridX, gridY: gridY)
        let y = CharacterGrounding.groundedY(terrainHeight: terrain, modelMinY: 0, scale: 1)
        XCTAssertEqual(y, terrain, accuracy: 1e-9)
        let lifted = CharacterGrounding.groundedY(terrainHeight: terrain, modelMinY: -0.04, scale: 1)
        XCTAssertEqual(lifted, terrain + 0.04, accuracy: 1e-9)
        let sunk = CharacterGrounding.groundedY(terrainHeight: terrain, modelMinY: 0.12, scale: 1)
        XCTAssertEqual(sunk, terrain - 0.12, accuracy: 1e-9)
    }

    func testDragGrabOffsetKeepsBuildingUnderTheFinger() {
        let origin = GridPoint(10, 12)
        let finger = GridPoint(11, 13)
        let offset = PlacementFlow.grabOffset(origin: origin, finger: finger)
        XCTAssertEqual(offset, GridPoint(-1, -1))
        XCTAssertEqual(PlacementFlow.origin(finger: GridPoint(20, 21), grabOffset: offset), GridPoint(19, 20))
        XCTAssertTrue(PlacementFlow.footprintContains(kind: .smallHouse, origin: origin, rotation: 0, tile: GridPoint(10, 12)))
        XCTAssertFalse(PlacementFlow.footprintContains(kind: .smallHouse, origin: origin, rotation: 0, tile: GridPoint(14, 12)))
    }
}
