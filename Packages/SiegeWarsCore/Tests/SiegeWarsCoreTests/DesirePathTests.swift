import XCTest
@testable import SiegeWarsCore

final class DesirePathTests: XCTestCase {
    func makeEngine(seed: UInt64 = 42) -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: seed))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        DesirePaths.ensureStorage(&engine.state)
        return engine
    }

    func firstPlains(engine: GameEngine, awayFromCastle: Int = 8) -> GridPoint {
        let castle = engine.state.castle!.center
        for y in 4..<96 {
            for x in 4..<96 {
                let point = GridPoint(x, y)
                if engine.state.map.terrain(at: point) == .plains
                    && engine.state.building(at: point) == nil
                    && castle.manhattan(to: point) >= awayFromCastle
                    && DesirePaths.canHoldPath(on: engine.state.map, at: point) {
                    return point
                }
            }
        }
        XCTFail("No plains tile")
        return GridPoint(10, 10)
    }

    func establish(_ engine: GameEngine, at point: GridPoint) {
        for _ in 0..<Int(Catalog.pathEstablishedWear) {
            DesirePaths.recordStep(&engine.state, at: point)
        }
    }

    func testFootTrafficWearFormsEstablishedPath() {
        let engine = makeEngine()
        let tile = firstPlains(engine: engine)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .none)

        for _ in 0..<Int(Catalog.pathFaintWear) {
            DesirePaths.recordStep(&engine.state, at: tile)
        }
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .faint)
        XCTAssertFalse(DesirePaths.isEstablished(engine.state, at: tile))

        for _ in 0..<Int(Catalog.pathEstablishedWear - Catalog.pathFaintWear) {
            DesirePaths.recordStep(&engine.state, at: tile)
        }
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .dirt)
        XCTAssertTrue(VillagePaths.isRoad(tile, state: engine.state))
        XCTAssertEqual(DesirePaths.speedMultiplier(on: engine.state, at: tile), 1.10, accuracy: 0.0001)
    }

    func testSteepMountainSlopesNeverGetRoadsOrWear() {
        let engine = makeEngine()
        let peaks = engine.state.map.points(of: .mountains)
        XCTAssertFalse(peaks.isEmpty)
        for peak in peaks.prefix(12) {
            XCTAssertFalse(DesirePaths.canHoldPath(on: engine.state.map, at: peak))
            DesirePaths.recordStep(&engine.state, at: peak, amount: 40)
            XCTAssertEqual(DesirePaths.wear(on: engine.state, at: peak), 0)
            XCTAssertEqual(DesirePaths.surface(on: engine.state, at: peak), .none)
            XCTAssertFalse(VillagePaths.legacyTiles(map: engine.state.map, buildings: engine.state.buildings).contains(peak))
        }

        if let trail = engine.state.map.points(of: .mountainTrail).first {
            XCTAssertTrue(DesirePaths.canHoldPath(on: engine.state.map, at: trail))
        }
    }

    func testForesterSkipsEstablishedTrampledPaths() {
        let engine = makeEngine()
        let origin = firstValidForester(engine)
        XCTAssertNil(engine.placeBuilding(kind: .forester, origin: origin, rotation: 0))
        guard let id = engine.state.buildings.first(where: { $0.kind == .forester })?.id,
              let index = engine.state.buildingIndex(id: id) else {
            return XCTFail("forester missing")
        }
        engine.state.buildings[index].deliveredPlanks = engine.state.buildings[index].neededPlanks
        engine.state.buildings[index].deliveredStone = engine.state.buildings[index].neededStone
        Simulation.finishConstruction(&engine.state, index: index)
        let lodge = engine.state.building(id: id)!

        var path: [GridPoint] = []
        for y in 8..<90 where path.count < 6 {
            for x in 8..<90 where path.count < 6 {
                let point = GridPoint(x, y)
                if engine.state.map.terrain(at: point) == .plains
                    && engine.state.building(at: point) == nil
                    && DesirePaths.canHoldPath(on: engine.state.map, at: point) {
                    path.append(point)
                }
            }
        }
        XCTAssertGreaterThanOrEqual(path.count, 4)
        for tile in path {
            establish(engine, at: tile)
        }
        XCTAssertTrue(engine.setPlantingZone(buildingID: lodge.id, center: path[0]))
        for _ in 0..<16 {
            Simulation.plantTree(&engine.state, near: lodge)
        }
        for tree in engine.state.map.treeEntities where tree.planted {
            XCTAssertFalse(path.contains(tree.tile), "Forester planted on established path \(tree.tile)")
            XCTAssertFalse(DesirePaths.isEstablished(engine.state, at: tree.tile))
        }
    }

    func testUpgradeEstablishedPathSegmentSpendsStone() {
        let engine = makeEngine()
        var segment: [GridPoint] = []
        outer: for y in 6..<94 {
            for x in 6..<90 {
                let run = (0..<5).map { GridPoint(x + $0, y) }
                let usable = run.allSatisfy {
                    engine.state.map.inBounds($0)
                        && DesirePaths.canHoldPath(on: engine.state.map, at: $0)
                        && engine.state.building(at: $0) == nil
                        && engine.state.map.terrain(at: $0) == .plains
                }
                if usable {
                    segment = run
                    break outer
                }
            }
        }
        XCTAssertEqual(segment.count, 5)
        let start = segment[0]
        for tile in segment {
            establish(engine, at: tile)
        }

        let inspection = engine.inspectPath(at: start)
        XCTAssertEqual(inspection?.surface, .dirt)
        XCTAssertEqual(inspection?.speedBonusPercent, 10)
        XCTAssertEqual(inspection?.canUpgrade, true)
        XCTAssertGreaterThanOrEqual(inspection?.segmentTiles.count ?? 0, 3)
        let cost = inspection!.stoneCost
        XCTAssertEqual(cost, inspection!.segmentTiles.count * Catalog.pathUpgradeStonePerTile)

        engine.state.castleStorage.add(.stone, cost)
        let before = engine.state.castleStorage.amount(of: .stone)
        let upgraded = engine.upgradePath(at: start)
        XCTAssertEqual(upgraded?.surface, .stone)
        XCTAssertEqual(engine.state.castleStorage.amount(of: .stone), before - cost)
        for tile in inspection!.segmentTiles {
            XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .stone)
        }
    }

    func testMovementSpeedBonusOnUpgradedRoads() {
        let engine = makeEngine()
        let tile = firstPlains(engine: engine)
        establish(engine, at: tile)
        XCTAssertEqual(DesirePaths.speedMultiplier(on: engine.state, at: tile), 1.10, accuracy: 0.0001)

        engine.state.castleStorage.add(.stone, 4)
        _ = engine.upgradePath(at: tile)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: tile), .stone)
        XCTAssertEqual(DesirePaths.speedMultiplier(on: engine.state, at: tile), 1.35, accuracy: 0.0001)

        let grass = firstPlains(engine: engine, awayFromCastle: 14)
        if grass != tile {
            XCTAssertEqual(DesirePaths.speedMultiplier(on: engine.state, at: grass), 1.0, accuracy: 0.0001)
        }
    }

    func testBuildingAndCastleUpgradesPaveNearbyEstablishedPaths() {
        let engine = makeEngine()
        let castle = engine.state.castle!
        var nearCastle: GridPoint?
        for radius in 1...Catalog.castlePathPaveRadius {
            for dy in -radius...radius where nearCastle == nil {
                for dx in -radius...radius {
                    let point = GridPoint(castle.center.x + dx, castle.center.y + dy)
                    if engine.state.map.inBounds(point),
                       engine.state.building(at: point) == nil,
                       DesirePaths.canHoldPath(on: engine.state.map, at: point),
                       hypot(Double(dx), Double(dy)) <= Double(Catalog.castlePathPaveRadius) {
                        nearCastle = point
                        break
                    }
                }
            }
        }
        XCTAssertNotNil(nearCastle)
        establish(engine, at: nearCastle!)

        var far = firstPlains(engine: engine, awayFromCastle: 18)
        if far == nearCastle { far = GridPoint(far.x + 3, far.y) }
        establish(engine, at: far)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: far), .dirt)

        guard let castleIndex = engine.state.buildingIndex(id: castle.id) else {
            return XCTFail("castle missing")
        }
        engine.state.buildings[castleIndex].phase = .upgrading
        engine.state.buildings[castleIndex].progress = 1
        Simulation.finishConstruction(&engine.state, index: castleIndex)
        XCTAssertEqual(engine.state.castle?.level, 2)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: nearCastle!), .stone)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: far), .dirt)

        let houseOrigin = firstValidHouse(engine)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: houseOrigin, rotation: 0))
        guard let houseID = engine.state.buildings.first(where: { $0.kind == .smallHouse })?.id,
              let houseIndex = engine.state.buildingIndex(id: houseID) else {
            return XCTFail("house missing")
        }
        engine.state.buildings[houseIndex].deliveredPlanks = engine.state.buildings[houseIndex].neededPlanks
        engine.state.buildings[houseIndex].deliveredStone = engine.state.buildings[houseIndex].neededStone
        Simulation.finishConstruction(&engine.state, index: houseIndex)
        let house = engine.state.building(id: houseID)!

        var nearHouse: GridPoint?
        for dy in -Catalog.buildingPathPaveRadius...Catalog.buildingPathPaveRadius where nearHouse == nil {
            for dx in -Catalog.buildingPathPaveRadius...Catalog.buildingPathPaveRadius {
                let point = GridPoint(house.center.x + dx, house.center.y + dy)
                if engine.state.map.inBounds(point),
                   engine.state.building(at: point) == nil,
                   DesirePaths.canHoldPath(on: engine.state.map, at: point),
                   point != far {
                    nearHouse = point
                    break
                }
            }
        }
        XCTAssertNotNil(nearHouse)
        establish(engine, at: nearHouse!)
        engine.state.buildings[houseIndex].phase = .upgrading
        Simulation.finishConstruction(&engine.state, index: houseIndex)
        XCTAssertEqual(engine.state.building(id: houseID)?.level, 2)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: nearHouse!), .stone)
        XCTAssertEqual(DesirePaths.surface(on: engine.state, at: far), .dirt)
    }

    func testLegacySaveSeedsEstablishedPathsAndStripsMountainRoads() throws {
        let engine = makeEngine(seed: 11)
        let exported = try engine.exportJSON()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: exported) as? [String: Any])
        object.removeValue(forKey: "pathWear")
        object.removeValue(forKey: "pathGrade")
        let legacy = try JSONSerialization.data(withJSONObject: object)

        let restored = GameEngine()
        try restored.importJSON(legacy)
        XCTAssertEqual(restored.state.pathWear.count, restored.state.map.size * restored.state.map.size)
        XCTAssertEqual(restored.state.pathGrade.count, restored.state.map.size * restored.state.map.size)

        let seeded = DesirePaths.establishedTiles(restored.state)
        XCTAssertFalse(seeded.isEmpty)
        for tile in seeded {
            XCTAssertTrue(DesirePaths.canHoldPath(on: restored.state.map, at: tile))
            XCTAssertNotEqual(restored.state.map.terrain(at: tile), .mountains)
        }
        for peak in restored.state.map.points(of: .mountains) {
            XCTAssertFalse(DesirePaths.isEstablished(restored.state, at: peak))
            XCTAssertEqual(DesirePaths.wear(on: restored.state, at: peak), 0)
        }
    }

    private func firstValidForester(_ engine: GameEngine) -> GridPoint {
        firstValid(engine, kind: .forester)
    }

    private func firstValidHouse(_ engine: GameEngine) -> GridPoint {
        firstValid(engine, kind: .smallHouse)
    }

    private func firstValid(_ engine: GameEngine, kind: BuildingKind) -> GridPoint {
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                if Placement.validate(kind: kind, origin: origin, rotation: 0, state: engine.state) == nil {
                    return origin
                }
            }
        }
        XCTFail("No origin for \(kind)")
        return GridPoint(0, 0)
    }
}
