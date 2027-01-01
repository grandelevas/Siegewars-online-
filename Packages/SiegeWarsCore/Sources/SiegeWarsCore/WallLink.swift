import Foundation

/// Neighbor-aware orientation for wall tiles so a run, corner, gate, or tower
/// reads as one continuous fortification.
public enum WallLink {
    public enum Axis: Equatable, Sendable {
        case eastWest
        case northSouth
    }

    public struct Neighbors: Equatable, Sendable {
        public var north: BuildingKind?
        public var south: BuildingKind?
        public var east: BuildingKind?
        public var west: BuildingKind?

        public init(
            north: BuildingKind? = nil,
            south: BuildingKind? = nil,
            east: BuildingKind? = nil,
            west: BuildingKind? = nil
        ) {
            self.north = north
            self.south = south
            self.east = east
            self.west = west
        }

        public var eastWestCount: Int { (east != nil ? 1 : 0) + (west != nil ? 1 : 0) }
        public var northSouthCount: Int { (north != nil ? 1 : 0) + (south != nil ? 1 : 0) }
        public var connectionCount: Int { eastWestCount + northSouthCount }

        public var runsEastWest: Bool { eastWestCount > 0 }
        public var runsNorthSouth: Bool { northSouthCount > 0 }
        public var isCorner: Bool { runsEastWest && runsNorthSouth }
        public var isJunction: Bool { connectionCount >= 3 }
        public var isEnd: Bool { connectionCount == 1 }
        public var isIsolated: Bool { connectionCount == 0 }

        public var touchesStructure: Bool {
            [north, south, east, west].contains { kind in
                kind == .gate || kind == .defenseTower
            }
        }

        public var needsPillar: Bool {
            isCorner || isJunction || isEnd || isIsolated || touchesStructure
        }

        public var primaryAxis: Axis {
            if eastWestCount == 0 && northSouthCount > 0 {
                return .northSouth
            }
            if northSouthCount > eastWestCount {
                return .northSouth
            }
            return .eastWest
        }

        /// SceneKit yaw that lays the wall model's long X axis along `primaryAxis`.
        public var yawRadians: Float {
            primaryAxis == .eastWest ? 0 : Float.pi / 2
        }

        public var quarterTurns: Int {
            primaryAxis == .eastWest ? 0 : 1
        }
    }

    public static func isConnector(_ kind: BuildingKind) -> Bool {
        kind == .wall || kind == .gate || kind == .defenseTower
    }

    public static func neighbors(
        at tile: GridPoint,
        occupancy: (GridPoint) -> BuildingKind?
    ) -> Neighbors {
        Neighbors(
            north: connector(occupancy(GridPoint(tile.x, tile.y - 1))),
            south: connector(occupancy(GridPoint(tile.x, tile.y + 1))),
            east: connector(occupancy(GridPoint(tile.x + 1, tile.y))),
            west: connector(occupancy(GridPoint(tile.x - 1, tile.y)))
        )
    }

    public static func neighbors(
        at tile: GridPoint,
        state: GameState,
        extraWallTiles: Set<GridPoint> = [],
        ignoringBuildingID: Int? = nil
    ) -> Neighbors {
        neighbors(at: tile) { point in
            if extraWallTiles.contains(point) {
                return .wall
            }
            guard let building = state.building(at: point), building.id != ignoringBuildingID else {
                return nil
            }
            return isConnector(building.kind) ? building.kind : nil
        }
    }

    /// True when any tile on that face of a multi-tile defense sits next to a wall, gate, or tower.
    public static func towerFaceConnections(
        origin: GridPoint,
        size: GridSize,
        occupancy: (GridPoint) -> BuildingKind?
    ) -> Neighbors {
        var north = false
        var south = false
        var east = false
        var west = false
        for dx in 0..<max(size.width, 1) {
            if connector(occupancy(GridPoint(origin.x + dx, origin.y - 1))) != nil { north = true }
            if connector(occupancy(GridPoint(origin.x + dx, origin.y + size.height))) != nil { south = true }
        }
        for dy in 0..<max(size.height, 1) {
            if connector(occupancy(GridPoint(origin.x - 1, origin.y + dy))) != nil { west = true }
            if connector(occupancy(GridPoint(origin.x + size.width, origin.y + dy))) != nil { east = true }
        }
        return Neighbors(
            north: north ? .wall : nil,
            south: south ? .wall : nil,
            east: east ? .wall : nil,
            west: west ? .wall : nil
        )
    }

    public static func refreshWallRotations(_ state: inout GameState) {
        var occupancy: [GridPoint: BuildingKind] = [:]
        occupancy.reserveCapacity(state.buildings.count)
        for building in state.buildings where isConnector(building.kind) {
            for tile in building.tiles {
                occupancy[tile] = building.kind
            }
        }
        for index in state.buildings.indices where state.buildings[index].kind == .wall {
            let tile = state.buildings[index].origin
            state.buildings[index].rotation = neighbors(at: tile) { occupancy[$0] }.quarterTurns
        }
    }

    private static func connector(_ kind: BuildingKind?) -> BuildingKind? {
        guard let kind, isConnector(kind) else { return nil }
        return kind
    }
}
