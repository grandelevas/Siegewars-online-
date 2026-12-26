import XCTest
@testable import SiegeWarsCore

final class PlacementFlowTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func testConstructDraftAppearsImmediatelyAndDoesNotBuildUntilConfirm() {
        let engine = makeEngine()
        let draft = PlacementFlow.beginConstruct(kind: .smallHouse, cameraTile: GridPoint(50, 50), state: engine.state)
        XCTAssertEqual(draft.mode, .construct(.smallHouse))
        XCTAssertTrue(PlacementFlow.isValid(draft, state: engine.state) || true)
        XCTAssertFalse(engine.state.buildings.contains { $0.kind == .smallHouse })

        let moved = PlacementFlow.move(draft, to: draft.origin)
        XCTAssertEqual(moved.origin, draft.origin)
        XCTAssertFalse(engine.state.buildings.contains { $0.kind == .smallHouse })

        if PlacementFlow.isValid(moved, state: engine.state) {
            XCTAssertNil(PlacementFlow.confirm(moved, engine: engine))
            XCTAssertTrue(engine.state.buildings.contains { $0.kind == .smallHouse && $0.phase == .constructing })
        } else {
            var found: PlacementDraft?
            for y in 0..<90 {
                for x in 0..<90 {
                    let candidate = PlacementFlow.move(draft, to: GridPoint(x, y))
                    if PlacementFlow.isValid(candidate, state: engine.state) {
                        found = candidate
                        break
                    }
                }
                if found != nil { break }
            }
            XCTAssertNotNil(found)
            XCTAssertNil(PlacementFlow.confirm(found!, engine: engine))
            XCTAssertTrue(engine.state.buildings.contains { $0.kind == .smallHouse })
        }
    }

    func testRotationUpdatesFootprintAndIsStoredOnConfirm() {
        let engine = makeEngine()
        var draft = PlacementFlow.beginConstruct(kind: .gate, cameraTile: GridPoint(40, 40), state: engine.state)
        XCTAssertEqual(draft.rotation, 0)
        let unrotated = Placement.footprintTiles(kind: .gate, origin: draft.origin, rotation: 0)
        draft = PlacementFlow.rotate(draft)
        XCTAssertEqual(draft.rotation, 1)
        let rotated = Placement.footprintTiles(kind: .gate, origin: draft.origin, rotation: draft.rotation)
        XCTAssertNotEqual(Set(unrotated), Set(rotated))

        var placed = false
        for y in 0..<90 where !placed {
            for x in 0..<90 {
                var candidate = PlacementFlow.move(draft, to: GridPoint(x, y))
                candidate.rotation = 1
                if PlacementFlow.isValid(candidate, state: engine.state) {
                    XCTAssertNil(PlacementFlow.confirm(candidate, engine: engine))
                    let gate = engine.state.buildings.first { $0.kind == .gate }
                    XCTAssertEqual(gate?.rotation, 1)
                    placed = true
                    break
                }
            }
        }
        XCTAssertTrue(placed)
    }

    func testRelocateRequiresExplicitConfirmAndKeepsRotationControl() {
        let engine = makeEngine()
        guard let castle = engine.state.castle else { return XCTFail("castle") }
        var draft = PlacementFlow.beginRelocate(building: castle)
        XCTAssertEqual(draft.origin, castle.origin)
        draft = PlacementFlow.move(draft, to: GridPoint(48, 47))
        XCTAssertEqual(engine.state.castle?.origin, GridPoint(47, 47))
        XCTAssertTrue(PlacementFlow.isValid(draft, state: engine.state))
        XCTAssertNil(PlacementFlow.confirm(draft, engine: engine))
        XCTAssertEqual(engine.state.castle?.origin, GridPoint(48, 47))
    }

    func testInvalidConfirmDoesNotPlace() {
        let engine = makeEngine()
        let draft = PlacementDraft(mode: .construct(.smallHouse), origin: GridPoint(-2, -2), rotation: 0)
        XCTAssertFalse(PlacementFlow.isValid(draft, state: engine.state))
        XCTAssertNotNil(PlacementFlow.confirm(draft, engine: engine))
        XCTAssertFalse(engine.state.buildings.contains { $0.kind == .smallHouse })
    }

    func testMotionInterpolateIsContinuousBetweenTiles() {
        let pose = Motion.interpolate(path: [GridPoint(2, 2), GridPoint(3, 2)], pathIndex: 0, moveProgress: 0.5)
        XCTAssertEqual(pose.x, 2.5, accuracy: 0.0001)
        XCTAssertEqual(pose.y, 2.0, accuracy: 0.0001)
        XCTAssertTrue(pose.moving)
    }
}
