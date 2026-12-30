import XCTest
@testable import SiegeWarsCore

final class UnitOrdersAndTerrainTests: XCTestCase {
    func testUnitPathfindsFromCastleOntoForestTile() {
        let engine = GameEngine(state: .newGame(seed: 21))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        let scout = engine.state.fieldUnits.first { $0.kind == .scout }!
        let forest = engine.state.map.points(of: .forest).min { lhs, rhs in
            lhs.manhattan(to: GridPoint(50, 50)) < rhs.manhattan(to: GridPoint(50, 50))
        }
        XCTAssertNotNil(forest)
        XCTAssertTrue(engine.state.map.terrain(at: forest!).isWalkable)
        XCTAssertFalse(engine.state.isUnitBlocked(forest!))

        let start = GridPoint(Int(scout.x.rounded()), Int(scout.y.rounded()))
        let path = Pathfinding.findPath(
            from: start,
            to: forest!,
            map: engine.state.map,
            blockedMask: engine.state.unitBlockedMask()
        )
        XCTAssertNotNil(path)
        XCTAssertEqual(path?.last, forest)
        XCTAssertEqual(engine.commandFieldUnit(id: scout.id, to: forest!), forest)

        var reached = false
        for _ in 0..<1600 {
            engine.tick(realDelta: 0.25)
            let unit = engine.state.fieldUnits.first { $0.id == scout.id }!
            if GridPoint(Int(unit.x.rounded()), Int(unit.y.rounded())) == forest {
                reached = true
                break
            }
        }
        XCTAssertTrue(reached, "Scout should march onto the forest tile")
    }

    func testEveryMountainPassConnectsToValleyAndIsReachable() {
        for seed: UInt64 in [3, 11, 21, 42, 99] {
            let map = MapGenerator.generate(seed: seed)
            let origin = UnitOrders.valleyOrigin(on: map)
            let reachable = UnitOrders.reachableWalkableTiles(from: origin, map: map)
            let trails = map.points(of: .mountainTrail)
            XCTAssertFalse(trails.isEmpty, "seed \(seed) should carve mountain passes")
            for trail in trails {
                XCTAssertTrue(map.terrain(at: trail).isWalkable, "trail \(trail) must be walkable")
                XCTAssertTrue(reachable.contains(trail), "trail \(trail) on seed \(seed) is isolated from the valley")
                let path = Pathfinding.findPath(
                    from: origin,
                    to: trail,
                    map: map,
                    blocked: { !map.terrain(at: $0).isWalkable }
                )
                XCTAssertNotNil(path, "unit must pathfind onto trail \(trail) seed \(seed)")
                XCTAssertEqual(path?.last, trail)
            }
        }
    }

    func testMountainCliffTapSnapsToNearbyPass() {
        var terrain = Array(repeating: Terrain.plains, count: 100 * 100)
        terrain[10 * 100 + 10] = .mountains
        terrain[10 * 100 + 11] = .mountainTrail
        let map = GameMap(terrain: terrain, trees: Array(repeating: false, count: 10_000), seed: 1)
        let resolved = UnitOrders.resolveDestination(
            tap: GridPoint(10, 10),
            map: map,
            blocked: { !map.terrain(at: $0).isWalkable }
        )
        XCTAssertEqual(resolved, GridPoint(11, 10))
    }

    func testRequiredTerrainTexturesExistAndChunksStayWithinMetalLimit() {
        XCTAssertTrue(TerrainChunks.dimensionsAreMetalSafe)
        XCTAssertLessThanOrEqual(TerrainChunks.chunkPixelWidth, 2048)
        XCTAssertLessThanOrEqual(TerrainChunks.chunkPixelHeight, 2048)
        XCTAssertGreaterThanOrEqual(TerrainChunks.pixelsPerTile, 128)
        XCTAssertLessThanOrEqual(TerrainChunks.tilesPerChunk, 10)

        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let art = repo.appendingPathComponent("SiegeWarsOnline/Resources/MedievalArt")
        for name in TerrainChunks.requiredTextureNames {
            let url = art.appendingPathComponent("\(name).png")
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "missing \(name).png")
            let data = try? Data(contentsOf: url)
            XCTAssertNotNil(data)
            XCTAssertGreaterThan(data?.count ?? 0, 1024)
        }
    }
}
