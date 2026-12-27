import Foundation

/// Resolves tap-to-move destinations so forests stay selectable and mountain
/// cliff taps snap onto a nearby walkable pass.
public enum UnitOrders {
    public static let mountainSnapRadius = 3

    public static func resolveDestination(
        tap: GridPoint,
        map: GameMap,
        blocked: (GridPoint) -> Bool
    ) -> GridPoint? {
        guard map.inBounds(tap) else { return nil }
        if !blocked(tap) {
            return tap
        }

        let preferTrail = map.terrain(at: tap) == .mountains
        var best: GridPoint?
        var bestScore = Int.max
        for radius in 1...mountainSnapRadius {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    let point = GridPoint(tap.x + dx, tap.y + dy)
                    guard map.inBounds(point), !blocked(point) else { continue }
                    var score = tap.manhattan(to: point) * 10 + radius
                    if preferTrail, map.terrain(at: point) == .mountainTrail {
                        score -= 40
                    }
                    if map.terrain(at: point) == .forest {
                        score -= 4
                    }
                    if score < bestScore {
                        bestScore = score
                        best = point
                    }
                }
            }
        }
        return best
    }

    public static func valleyOrigin(on map: GameMap) -> GridPoint {
        let center = GridPoint(map.size / 2, map.size / 2)
        if map.inBounds(center), map.terrain(at: center).isWalkable {
            return center
        }
        for radius in 1..<map.size {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    let point = GridPoint(center.x + dx, center.y + dy)
                    if map.inBounds(point), map.terrain(at: point).isWalkable {
                        return point
                    }
                }
            }
        }
        return center
    }

    public static func reachableWalkableTiles(from start: GridPoint, map: GameMap) -> Set<GridPoint> {
        var seen: Set<GridPoint> = []
        guard map.inBounds(start), map.terrain(at: start).isWalkable else { return seen }
        var queue = [start]
        seen.insert(start)
        var index = 0
        while index < queue.count {
            let current = queue[index]
            index += 1
            for neighbor in current.neighbors4 where map.inBounds(neighbor) && map.terrain(at: neighbor).isWalkable {
                if seen.insert(neighbor).inserted {
                    queue.append(neighbor)
                }
            }
        }
        return seen
    }
}
