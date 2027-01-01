import Foundation

/// Start-to-end defensive wall runs. Straight segments stay axis-aligned;
/// diagonal ends snap to a neat L-shaped corner so the wall reads as one
/// continuous fortification instead of a jagged diagonal.
public enum WallLine {
    public struct Plan: Equatable, Sendable {
        public var start: GridPoint
        public var end: GridPoint
        public var tiles: [GridPoint]
        public var validTiles: [GridPoint]
        public var blockedTiles: [GridPoint]
        public var neededPlanks: Int
        public var neededStone: Int

        public var segmentCount: Int { validTiles.count }
        public var isValid: Bool { !validTiles.isEmpty }

        public func hasEnoughStone(in state: GameState) -> Bool {
            state.castleStorage.amount(of: .stone) >= neededStone
        }

        public func canConfirm(in state: GameState) -> Bool {
            isValid && hasEnoughStone(in: state)
        }

        public init(
            start: GridPoint,
            end: GridPoint,
            tiles: [GridPoint],
            validTiles: [GridPoint],
            blockedTiles: [GridPoint],
            neededPlanks: Int,
            neededStone: Int
        ) {
            self.start = start
            self.end = end
            self.tiles = tiles
            self.validTiles = validTiles
            self.blockedTiles = blockedTiles
            self.neededPlanks = neededPlanks
            self.neededStone = neededStone
        }
    }

    /// Axis-aligned or L-shaped tiles from `start` through `end`, inclusive.
    public static func tiles(from start: GridPoint, to end: GridPoint) -> [GridPoint] {
        candidateRuns(from: start, to: end).first ?? [start]
    }

    public static func plan(
        from start: GridPoint,
        to end: GridPoint,
        state: GameState,
        occupied: Set<GridPoint>? = nil
    ) -> Plan {
        let occupied = occupied ?? state.occupiedTiles()
        let runs = candidateRuns(from: start, to: end)
        let chosen = runs.max { lhs, rhs in
            validCount(lhs, state: state, occupied: occupied) < validCount(rhs, state: state, occupied: occupied)
        } ?? [start]
        var valid: [GridPoint] = []
        var blocked: [GridPoint] = []
        for tile in chosen {
            if isValidWallTile(tile, state: state, occupied: occupied) {
                valid.append(tile)
            } else {
                blocked.append(tile)
            }
        }
        let cost = materials(forSegmentCount: valid.count)
        return Plan(
            start: start,
            end: end,
            tiles: chosen,
            validTiles: valid,
            blockedTiles: blocked,
            neededPlanks: cost.planks,
            neededStone: cost.stone
        )
    }

    public static func materials(forSegmentCount count: Int) -> (planks: Int, stone: Int) {
        let segments = max(0, count)
        let def = Catalog.definition(for: .wall)
        return (def.planksCost * segments, def.stoneCost * segments)
    }

    public static func isValidWallTile(
        _ tile: GridPoint,
        state: GameState,
        occupied: Set<GridPoint>? = nil
    ) -> Bool {
        Placement.validate(kind: .wall, origin: tile, rotation: 0, state: state, occupied: occupied) == nil
    }

    private static func validCount(_ tiles: [GridPoint], state: GameState, occupied: Set<GridPoint>) -> Int {
        tiles.reduce(0) { $0 + (isValidWallTile($1, state: state, occupied: occupied) ? 1 : 0) }
    }

    private static func candidateRuns(from start: GridPoint, to end: GridPoint) -> [[GridPoint]] {
        if start == end {
            return [[start]]
        }
        if start.x == end.x || start.y == end.y {
            return [straight(from: start, to: end)]
        }
        let horizontalFirst = abs(end.x - start.x) >= abs(end.y - start.y)
        let primary = lShape(from: start, to: end, horizontalFirst: horizontalFirst)
        let secondary = lShape(from: start, to: end, horizontalFirst: !horizontalFirst)
        return [primary, secondary]
    }

    private static func straight(from start: GridPoint, to end: GridPoint) -> [GridPoint] {
        var tiles: [GridPoint] = []
        if start.x == end.x {
            let step = end.y >= start.y ? 1 : -1
            var y = start.y
            while true {
                tiles.append(GridPoint(start.x, y))
                if y == end.y { break }
                y += step
            }
        } else {
            let step = end.x >= start.x ? 1 : -1
            var x = start.x
            while true {
                tiles.append(GridPoint(x, start.y))
                if x == end.x { break }
                x += step
            }
        }
        return tiles
    }

    private static func lShape(from start: GridPoint, to end: GridPoint, horizontalFirst: Bool) -> [GridPoint] {
        if horizontalFirst {
            let corner = GridPoint(end.x, start.y)
            return join(straight(from: start, to: corner), straight(from: corner, to: end))
        }
        let corner = GridPoint(start.x, end.y)
        return join(straight(from: start, to: corner), straight(from: corner, to: end))
    }

    private static func join(_ first: [GridPoint], _ second: [GridPoint]) -> [GridPoint] {
        guard let last = first.last else { return second }
        if second.first == last {
            return first + second.dropFirst()
        }
        return first + second
    }
}
