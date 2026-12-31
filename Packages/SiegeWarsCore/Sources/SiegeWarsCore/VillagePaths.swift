import Foundation

/// Established village paths. Foresters never plant saplings on these tiles,
/// and the 3D terrain paints them as worn dirt or cobbled roads.
public enum VillagePaths {
    /// Legacy castle-to-building traces used only to migrate older saves.
    public static func legacyTiles(map: GameMap, buildings: [Building]) -> Set<GridPoint> {
        var tiles = Set<GridPoint>()
        for building in buildings {
            for tile in building.tiles {
                tiles.insert(tile)
                for neighbor in tile.neighbors8 where map.inBounds(neighbor) {
                    tiles.insert(neighbor)
                }
            }
        }
        if let castle = buildings.first(where: { $0.kind == .castle }) {
            for building in buildings {
                var x = castle.center.x
                var y = castle.center.y
                let tx = building.center.x
                let ty = building.center.y
                while x != tx || y != ty {
                    tiles.insert(GridPoint(x, y))
                    if x < tx { x += 1 } else if x > tx { x -= 1 }
                    if y < ty { y += 1 } else if y > ty { y -= 1 }
                }
            }
        }
        return tiles.filter { DesirePaths.canHoldPath(on: map, at: $0) }
    }

    public static func tiles(map: GameMap, buildings: [Building]) -> Set<GridPoint> {
        legacyTiles(map: map, buildings: buildings)
    }

    public static func tiles(state: GameState) -> Set<GridPoint> {
        DesirePaths.establishedTiles(state)
    }

    public static func contains(_ point: GridPoint, map: GameMap, buildings: [Building]) -> Bool {
        tiles(map: map, buildings: buildings).contains(point)
    }

    public static func contains(_ point: GridPoint, state: GameState) -> Bool {
        DesirePaths.isEstablished(state, at: point)
    }

    /// Road tiles that should stay visually clear of trees and planting.
    public static func isRoad(_ point: GridPoint, map: GameMap, buildings: [Building]) -> Bool {
        contains(point, map: map, buildings: buildings)
    }

    public static func isRoad(_ point: GridPoint, state: GameState) -> Bool {
        DesirePaths.isEstablished(state, at: point)
    }
}
