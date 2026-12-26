import Foundation

public enum Motion {
    public static func interpolate(
        path: [GridPoint],
        pathIndex: Int,
        moveProgress: Double
    ) -> (x: Double, y: Double, facing: Double, moving: Bool) {
        guard !path.isEmpty else { return (0, 0, 0, false) }
        let index = min(max(0, pathIndex), path.count - 1)
        let from = path[index]
        if index >= path.count - 1 {
            return (Double(from.x), Double(from.y), 0, false)
        }
        let to = path[index + 1]
        let t = min(1, max(0, moveProgress))
        let x = Double(from.x) + Double(to.x - from.x) * t
        let y = Double(from.y) + Double(to.y - from.y) * t
        let facing = atan2(Double(to.y - from.y), Double(to.x - from.x))
        return (x, y, facing, true)
    }

    public static func lerp(current: Double, target: Double, dt: Double, rate: Double = 14) -> Double {
        let alpha = 1 - exp(-rate * max(0, dt))
        return current + (target - current) * alpha
    }
}
