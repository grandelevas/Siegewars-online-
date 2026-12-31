import Foundation

public enum Pathfinding {
    public static let grassOrthoCost = 100
    public static let faintOrthoCost = 88
    public static let dirtOrthoCost = 75
    public static let stoneOrthoCost = 60

    public static func findPath(
        from start: GridPoint,
        to goal: GridPoint,
        map: GameMap,
        blocked: (GridPoint) -> Bool,
        allowGoalBlocked: Bool = false,
        stepCosts: [Int]? = nil
    ) -> [GridPoint]? {
        var mask = Array(repeating: false, count: map.size * map.size)
        for y in 0..<map.size {
            for x in 0..<map.size {
                let point = GridPoint(x, y)
                mask[map.index(point)] = blocked(point)
            }
        }
        return findPath(
            from: start,
            to: goal,
            map: map,
            blockedMask: mask,
            allowGoalBlocked: allowGoalBlocked,
            stepCosts: stepCosts
        )
    }

    public static func findPath(
        from start: GridPoint,
        to goal: GridPoint,
        map: GameMap,
        blockedMask: [Bool],
        allowGoalBlocked: Bool = false,
        stepCosts: [Int]? = nil
    ) -> [GridPoint]? {
        if start == goal { return [start] }
        guard map.inBounds(start), map.inBounds(goal) else { return nil }

        let count = map.size * map.size
        var cameFrom = Array(repeating: -1, count: count)
        var gScore = Array(repeating: Int.max, count: count)
        var closed = Array(repeating: false, count: count)
        var heap = MinHeap()
        let minOrtho = minimumOrthoCost(stepCosts)

        let startIndex = map.index(start)
        gScore[startIndex] = 0
        heap.push(HeapNode(index: startIndex, f: heuristic(start, goal, minOrtho: minOrtho)))

        while let current = heap.pop() {
            if closed[current.index] { continue }
            closed[current.index] = true
            let point = map.point(at: current.index)
            if point == goal {
                return reconstruct(cameFrom: cameFrom, map: map, current: current.index)
            }

            for neighbor in point.neighbors8 {
                guard map.inBounds(neighbor) else { continue }
                let nIndex = map.index(neighbor)
                if closed[nIndex] { continue }
                let isGoal = neighbor == goal
                if blockedMask[nIndex] && !(isGoal && allowGoalBlocked) { continue }
                let leavingBlockedStart = point == start && blockedMask[startIndex]
                if neighbor.x != point.x && neighbor.y != point.y && !leavingBlockedStart {
                    let sideA = GridPoint(point.x, neighbor.y)
                    let sideB = GridPoint(neighbor.x, point.y)
                    if blockedMask[map.index(sideA)] || blockedMask[map.index(sideB)] { continue }
                }
                let ortho = orthoCost(at: nIndex, stepCosts: stepCosts)
                let step = (neighbor.x != point.x && neighbor.y != point.y) ? (ortho * 14) / 10 : ortho
                let tentative = gScore[current.index] + step
                if tentative < gScore[nIndex] {
                    cameFrom[nIndex] = current.index
                    gScore[nIndex] = tentative
                    heap.push(HeapNode(index: nIndex, f: tentative + heuristic(neighbor, goal, minOrtho: minOrtho)))
                }
            }
        }
        return nil
    }

    public static func nearestWalkable(
        to target: GridPoint,
        from start: GridPoint,
        map: GameMap,
        blocked: (GridPoint) -> Bool
    ) -> GridPoint? {
        if map.inBounds(target) && !blocked(target) {
            return target
        }
        var best: GridPoint?
        var bestDist = Int.max
        for radius in 1...8 {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    let point = GridPoint(target.x + dx, target.y + dy)
                    guard map.inBounds(point), !blocked(point) else { continue }
                    let dist = start.manhattan(to: point)
                    if dist < bestDist {
                        bestDist = dist
                        best = point
                    }
                }
            }
            if best != nil { return best }
        }
        return best
    }

    public static func blockedMask(for state: GameState) -> [Bool] {
        state.carrierBlockedMask()
    }

    /// Orthogonal enter-cost per tile. Stone is cheapest, then dirt, faint trail, grass.
    public static func stepCosts(for state: GameState) -> [Int] {
        let count = max(0, state.map.size * state.map.size)
        var costs = Array(repeating: grassOrthoCost, count: count)
        let grades = state.pathGrade
        let wear = state.pathWear
        for i in 0..<count {
            let grade = grades.indices.contains(i) ? grades[i] : 0
            let worn = wear.indices.contains(i) ? wear[i] : 0
            if grade >= PathSurface.stone.rawValue {
                costs[i] = stoneOrthoCost
            } else if grade >= PathSurface.dirt.rawValue || worn >= Catalog.pathEstablishedWear {
                costs[i] = dirtOrthoCost
            } else if grade >= PathSurface.faint.rawValue || worn >= Catalog.pathFaintWear {
                costs[i] = faintOrthoCost
            }
        }
        return costs
    }

    public static func findPath(
        from start: GridPoint,
        to goal: GridPoint,
        state: GameState,
        blockedMask: [Bool],
        allowGoalBlocked: Bool = false
    ) -> [GridPoint]? {
        findPath(
            from: start,
            to: goal,
            map: state.map,
            blockedMask: blockedMask,
            allowGoalBlocked: allowGoalBlocked,
            stepCosts: stepCosts(for: state)
        )
    }

    private static func minimumOrthoCost(_ stepCosts: [Int]?) -> Int {
        guard let stepCosts, let lowest = stepCosts.min(), lowest > 0 else {
            return grassOrthoCost
        }
        return lowest
    }

    private static func orthoCost(at index: Int, stepCosts: [Int]?) -> Int {
        guard let stepCosts, stepCosts.indices.contains(index) else { return grassOrthoCost }
        return max(1, stepCosts[index])
    }

    private static func heuristic(_ a: GridPoint, _ b: GridPoint, minOrtho: Int = grassOrthoCost) -> Int {
        let dx = abs(a.x - b.x)
        let dy = abs(a.y - b.y)
        let diag = (minOrtho * 14) / 10
        return minOrtho * (dx + dy) + (diag - 2 * minOrtho) * min(dx, dy)
    }

    private static func reconstruct(cameFrom: [Int], map: GameMap, current: Int) -> [GridPoint] {
        var path: [GridPoint] = [map.point(at: current)]
        var cursor = current
        while cameFrom[cursor] >= 0 {
            cursor = cameFrom[cursor]
            path.append(map.point(at: cursor))
        }
        return path.reversed()
    }

    private struct HeapNode {
        var index: Int
        var f: Int
    }

    private struct MinHeap {
        var nodes: [HeapNode] = []

        mutating func push(_ node: HeapNode) {
            nodes.append(node)
            siftUp(nodes.count - 1)
        }

        mutating func pop() -> HeapNode? {
            guard !nodes.isEmpty else { return nil }
            let first = nodes[0]
            let last = nodes.removeLast()
            if !nodes.isEmpty {
                nodes[0] = last
                siftDown(0)
            }
            return first
        }

        mutating func siftUp(_ index: Int) {
            var i = index
            while i > 0 {
                let parent = (i - 1) / 2
                if nodes[i].f >= nodes[parent].f { break }
                nodes.swapAt(i, parent)
                i = parent
            }
        }

        mutating func siftDown(_ index: Int) {
            var i = index
            while true {
                let left = i * 2 + 1
                let right = left + 1
                var smallest = i
                if left < nodes.count && nodes[left].f < nodes[smallest].f { smallest = left }
                if right < nodes.count && nodes[right].f < nodes[smallest].f { smallest = right }
                if smallest == i { break }
                nodes.swapAt(i, smallest)
                i = smallest
            }
        }
    }
}
