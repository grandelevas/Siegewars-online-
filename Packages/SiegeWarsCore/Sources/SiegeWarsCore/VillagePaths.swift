import Foundation

/// Dirt and cobble paths that connect village buildings. Foresters must never
/// plant saplings on these tiles, and the 3D terrain paints them as roads.
public enum VillagePaths {
    public static func tiles(map: GameMap, buildings: [Building]) -> Set<GridPoint> {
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
        return tiles
    }

    public static func contains(_ point: GridPoint, map: GameMap, buildings: [Building]) -> Bool {
        tiles(map: map, buildings: buildings).contains(point)
    }

    /// Road tiles that should stay visually clear of trees and planting.
    public static func isRoad(_ point: GridPoint, map: GameMap, buildings: [Building]) -> Bool {
        contains(point, map: map, buildings: buildings)
    }
}
