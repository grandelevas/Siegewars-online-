import XCTest
@testable import SiegeWarsCore

final class PathfindingTests: XCTestCase {
    func testStraightPathOnPlains() {
        let terrain = Array(repeating: Terrain.plains, count: 100 * 100)
        let map = GameMap(terrain: terrain, trees: Array(repeating: false, count: 10000), seed: 1)
        let path = Pathfinding.findPath(from: GridPoint(1, 1), to: GridPoint(4, 1), map: map, blocked: { _ in false })
        XCTAssertNotNil(path)
        XCTAssertEqual(path?.first, GridPoint(1, 1))
        XCTAssertEqual(path?.last, GridPoint(4, 1))
    }

    func testAvoidsWaterAndForest() {
        var terrain = Array(repeating: Terrain.plains, count: 100 * 100)
        for y in 0..<10 {
            terrain[y * 100 + 3] = .water
        }
        let map = GameMap(terrain: terrain, trees: Array(repeating: false, count: 10000), seed: 1)
        let path = Pathfinding.findPath(
            from: GridPoint(1, 1),
            to: GridPoint(5, 1),
            map: map,
            blocked: { point in !map.terrain(at: point).isWalkableForCarrier }
        )
        XCTAssertNotNil(path)
        XCTAssertFalse(path!.contains(where: { map.terrain(at: $0) == .water }))
    }
}
