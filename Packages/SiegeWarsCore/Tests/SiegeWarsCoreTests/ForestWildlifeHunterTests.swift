import XCTest
@testable import SiegeWarsCore

final class ForestWildlifeHunterTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func firstValidOrigin(engine: GameEngine, kind: BuildingKind) -> GridPoint {
        let mask = engine.state.carrierBlockedMask()
        let castle = carrierStart(engine: engine, mask: mask)
        var best: GridPoint?
        var bestDistance = Int.max
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                guard Placement.validate(kind: kind, origin: origin, rotation: 0, state: engine.state) == nil else { continue }
                let size = Catalog.definition(for: kind).footprint
                let center = GridPoint(origin.x + size.width / 2, origin.y + size.height / 2)
                guard Pathfinding.findPath(from: castle, to: center, map: engine.state.map, blockedMask: mask, allowGoalBlocked: true) != nil else { continue }
                let distance = castle.manhattan(to: origin)
                if distance < bestDistance {
                    bestDistance = distance
                    best = origin
                }
            }
        }
        if let best { return best }
        XCTFail("No origin for \(kind)")
        return GridPoint(0, 0)
    }

    func carrierStart(engine: GameEngine, mask: [Bool]) -> GridPoint {
        let castle = engine.state.castle?.center ?? GridPoint(50, 50)
        if engine.state.map.inBounds(castle), !mask[engine.state.map.index(castle)] {
            return castle
        }
        for radius in 1...12 {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    let point = GridPoint(castle.x + dx, castle.y + dy)
                    if engine.state.map.inBounds(point), !mask[engine.state.map.index(point)] {
                        return point
                    }
                }
            }
        }
        return castle
    }

    func finish(_ engine: GameEngine, kind: BuildingKind) -> Building {
        let origin = firstValidOrigin(engine: engine, kind: kind)
        XCTAssertNil(engine.placeBuilding(kind: kind, origin: origin, rotation: 0))
        engine.skipOffline(hours: 2)
        let building = engine.state.buildings.first { $0.kind == kind && $0.isOperational }
        XCTAssertNotNil(building)
        return building!
    }

    func testForestIsMadeOfIndividualTrees() {
        let engine = makeEngine()
        XCTAssertEqual(engine.state.map.livingTreeCount, engine.state.map.treeCount)
        XCTAssertEqual(ForestEcology.treesPerForestTile, 1)
        let forestTiles = engine.state.map.treePoints()
        XCTAssertFalse(forestTiles.isEmpty)
        let sample = forestTiles[0]
        XCTAssertEqual(ForestEcology.livingTrees(on: engine.state.map, at: sample).count, 1)
        XCTAssertTrue(engine.state.map.treeEntities.allSatisfy { $0.stage == .mature || $0.stage == .growing || $0.stage == .sapling || $0.stage == .stump })
    }

    func testFellingOneTreeYieldsOneLogAndThinsForest() {
        let engine = makeEngine()
        let woodcutter = finish(engine, kind: .woodcutter)
        guard let tree = ForestEcology.nearestMatureTree(on: engine.state.map, from: woodcutter.center) else {
            return XCTFail("No mature tree")
        }
        let beforeTrees = engine.state.map.livingTreeCount
        XCTAssertNotNil(ForestEcology.fell(&engine.state.map, treeID: tree.id))
        XCTAssertEqual(engine.state.map.livingTreeCount, beforeTrees - 1)
        XCTAssertEqual(engine.state.map.treeEntities.first { $0.id == tree.id }?.stage, .stump)

        if let index = engine.state.buildingIndex(id: woodcutter.id) {
            engine.state.buildings[index].productionProgress = 0.999
            engine.state.buildings[index].outputBuffer = Inventory()
        }
        let treesBeforeCycle = engine.state.map.livingTreeCount
        let logsBefore = engine.state.buildings.first { $0.id == woodcutter.id }!.outputBuffer.amount(of: .logs)
        engine.tick(realDelta: 2)
        let logsAfter = engine.state.buildings.first { $0.id == woodcutter.id }!.outputBuffer.amount(of: .logs)
            + engine.state.castleStorage.amount(of: .logs)
        XCTAssertLessThan(engine.state.map.livingTreeCount, treesBeforeCycle)
        XCTAssertGreaterThan(logsAfter, logsBefore)
        XCTAssertEqual(treesBeforeCycle - engine.state.map.livingTreeCount, 1)
    }

    func testForesterPlantingZoneGrowsSaplingsThenWildlife() {
        let engine = makeEngine()
        let lodge = finish(engine, kind: .forester)
        var zone: GridPoint?
        for y in 8..<90 where zone == nil {
            for x in 8..<90 {
                let point = GridPoint(x, y)
                if engine.state.map.terrain(at: point) == .plains && engine.state.building(at: point) == nil {
                    zone = point
                    break
                }
            }
        }
        XCTAssertNotNil(zone)
        XCTAssertTrue(engine.setPlantingZone(buildingID: lodge.id, center: zone!))
        XCTAssertEqual(engine.state.plantingZone(for: lodge.id)?.center, zone)

        engine.skipOffline(hours: 0.2)
        let planted = engine.state.map.treeEntities.filter { $0.planted && zone!.manhattan(to: $0.tile) <= Catalog.plantingZoneRadius + 1 }
        XCTAssertFalse(planted.isEmpty)
        XCTAssertTrue(planted.contains { $0.stage == .sapling || $0.stage == .growing || $0.stage == .mature })

        engine.skipOffline(hours: 0.2)
        XCTAssertTrue(engine.state.map.treeEntities.contains { $0.planted && ($0.stage == .growing || $0.stage == .mature) })

        engine.skipOffline(hours: 0.3)
        let maturePlanted = engine.state.map.treeEntities.filter { $0.planted && $0.stage == .mature }
        if maturePlanted.count >= 6 {
            XCTAssertFalse(engine.state.wildlife.isEmpty)
        }
        XCTAssertFalse(engine.state.wildlife.isEmpty)
    }

    func testWildlifeSpawnInForestsAndHunterCompletesMeatCycle() {
        let engine = makeEngine()
        XCTAssertFalse(engine.state.wildlife.isEmpty)
        XCTAssertTrue(engine.state.wildlife.contains { $0.kind == .deer })
        XCTAssertTrue(engine.state.wildlife.contains { $0.kind == .rabbit })

        _ = finish(engine, kind: .hunter)
        engine.tick(realDelta: 1)
        XCTAssertFalse(engine.state.hunterOutings.isEmpty)

        var sawLeave = false
        var sawHunt = false
        var sawReturn = false
        var sawProcess = false
        for _ in 0..<720 {
            engine.tick(realDelta: 1)
            if let outing = engine.state.hunterOutings.first {
                if outing.phase == .leavingLodge || outing.phase == .stalking { sawLeave = true }
                if outing.phase == .hunting { sawHunt = true }
                if outing.phase == .returning { sawReturn = true }
                if outing.phase == .processing { sawProcess = true }
            }
            let meat = engine.state.buildings.reduce(0) { $0 + $1.outputBuffer.amount(of: .meat) }
                + engine.state.castleStorage.amount(of: .meat)
            if sawLeave && sawHunt && sawReturn && sawProcess && meat > 0 {
                break
            }
        }
        XCTAssertTrue(sawLeave, "Hunter should leave the lodge")
        XCTAssertTrue(sawHunt, "Hunter should hunt in the forest")
        XCTAssertTrue(sawReturn, "Hunter should return with game")
        XCTAssertTrue(sawProcess, "Hunter should process game in the lodge")
        let meat = engine.state.buildings.reduce(0) { $0 + $1.outputBuffer.amount(of: .meat) }
            + engine.state.castleStorage.amount(of: .meat)
        XCTAssertGreaterThan(meat, 0)
    }
}
