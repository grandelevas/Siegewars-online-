import CoreGraphics
import SiegeWarsCore

/// Places towering alpine massifs on mountain clusters while leaving carved passes open.
enum MountainRange {
    struct Massif {
        var x: CGFloat
        var y: CGFloat
        var peak: Bool
        var widthTiles: CGFloat
    }

    static func massifs(on map: GameMap) -> [Massif] {
        var candidates: [GridPoint] = []
        for y in 1..<(map.size - 1) {
            for x in 1..<(map.size - 1) {
                let point = GridPoint(x, y)
                guard map.terrain(at: point) == .mountains else { continue }
                guard distanceToTrail(map: map, from: point) >= 2 else { continue }
                let mountainNeighbors = point.neighbors8.filter { map.inBounds($0) && map.terrain(at: $0) == .mountains }.count
                if mountainNeighbors >= 4 {
                    candidates.append(point)
                }
            }
        }
        candidates.sort { lhs, rhs in
            hash(lhs) < hash(rhs)
        }

        var placed: [Massif] = []
        for point in candidates {
            let tooClose = placed.contains { hypot($0.x - CGFloat(point.x) - 0.5, $0.y - CGFloat(point.y) - 0.5) < 4.4 }
            if tooClose { continue }
            let peak = hash(point) % 3 != 0
            placed.append(
                Massif(
                    x: CGFloat(point.x) + 0.5,
                    y: CGFloat(point.y) + 0.5,
                    peak: peak,
                    widthTiles: peak ? 6.4 : 5.6
                )
            )
        }

        if placed.isEmpty {
            for y in 0..<map.size where placed.isEmpty {
                for x in 0..<map.size {
                    let point = GridPoint(x, y)
                    if map.terrain(at: point) == .mountains {
                        placed.append(Massif(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5, peak: true, widthTiles: 5.2))
                        break
                    }
                }
            }
        }
        return placed
    }

    static func coversTrail(map: GameMap, massif: Massif) -> Bool {
        let radius = Int(ceil(massif.widthTiles * 0.35))
        let origin = GridPoint(Int(massif.x.rounded()), Int(massif.y.rounded()))
        for dy in -radius...radius {
            for dx in -radius...radius {
                let point = GridPoint(origin.x + dx, origin.y + dy)
                if map.inBounds(point), map.terrain(at: point) == .mountainTrail {
                    return true
                }
            }
        }
        return false
    }

    private static func distanceToTrail(map: GameMap, from point: GridPoint) -> Int {
        var best = 99
        for dy in -3...3 {
            for dx in -3...3 {
                let neighbor = GridPoint(point.x + dx, point.y + dy)
                guard map.inBounds(neighbor), map.terrain(at: neighbor) == .mountainTrail else { continue }
                best = min(best, abs(dx) + abs(dy))
            }
        }
        return best
    }

    private static func hash(_ point: GridPoint) -> Int {
        abs(point.x &* 73856093 ^ point.y &* 19349663 ^ 91)
    }
}
