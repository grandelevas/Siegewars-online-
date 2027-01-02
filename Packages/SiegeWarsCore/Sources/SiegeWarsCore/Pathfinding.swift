import Foundation

public enum Pathfinding {
    public static let grassOrthoCost = 100
    public static let faintOrthoCost = 88
    public static let dirtOrthoCost = 75
    public static let stoneOrthoCost = 60
    /// Hard stop so a blocked 100×100 search cannot flood the whole map.
    public static let maxExpansions = 2_400
    /// Live village ticks may start only a few new A* searches.
    public static let tickSearchBudget = 4
    /// Failed searches stay cached this long unless walkability changes.
    public static let failureCooldownSeconds: Double = 3

    private static let budgetLock = NSLock()
    private static var budgetRemaining = Int.max
    private static var budgetSkip = false
    private static let statsLock = NSLock()
    public private(set) static var completedSearchCount = 0

    public static var tickBudgetExhausted: Bool {
        budgetLock.lock()
        defer { budgetLock.unlock() }
        return budgetRemaining <= 0
    }

    public static var lastSearchSkippedBudget: Bool {
        budgetLock.lock()
        defer { budgetLock.unlock() }
        return budgetSkip
    }

    public static func beginTickBudget(_ limit: Int = tickSearchBudget) {
        budgetLock.lock()
        budgetRemaining = max(0, limit)
        budgetSkip = false
        budgetLock.unlock()
    }

    public static func endTickBudget() {
        budgetLock.lock()
        budgetRemaining = Int.max
        budgetSkip = false
        budgetLock.unlock()
    }

    public static func resetSearchStats() {
        statsLock.lock()
        completedSearchCount = 0
        statsLock.unlock()
        PathSearchMemo.reset()
    }

    private static func recordCompletedSearch() {
        statsLock.lock()
        completedSearchCount += 1
        statsLock.unlock()
    }

    private static func consumeSearchBudget() -> Bool {
        budgetLock.lock()
        defer { budgetLock.unlock() }
        if budgetRemaining == Int.max {
            budgetSkip = false
            return true
        }
        if budgetRemaining <= 0 {
            budgetSkip = true
            return false
        }
        budgetRemaining -= 1
        budgetSkip = false
        return true
    }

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
        stepCosts: [Int]? = nil,
        minOrtho knownMinOrtho: Int? = nil
    ) -> [GridPoint]? {
        if start == goal { return [start] }
        guard map.inBounds(start), map.inBounds(goal) else { return nil }
        guard consumeSearchBudget() else { return nil }
        recordCompletedSearch()

        let buffers = SearchBuffers.current()
        let count = map.size * map.size
        buffers.prepare(count: count)
        buffers.heap.removeAll(keepingCapacity: true)
        let weighted = stepCosts?.count == count
        let costs = weighted ? stepCosts! : []
        let minOrtho = knownMinOrtho ?? (weighted ? minimumCost(in: costs) : grassOrthoCost)

        let startIndex = map.index(start)
        buffers.cameFrom[startIndex] = -1
        buffers.gScore[startIndex] = 0
        buffers.seen[startIndex] = buffers.generation
        buffers.heap.push(HeapNode(index: startIndex, f: heuristic(start, goal, minOrtho: minOrtho)))

        let size = map.size
        var expansions = 0
        while let current = buffers.heap.pop() {
            if buffers.closed[current.index] == buffers.generation { continue }
            buffers.closed[current.index] = buffers.generation
            expansions += 1
            if expansions > maxExpansions { return nil }
            if current.index == map.index(goal) {
                return reconstruct(cameFrom: buffers.cameFrom, map: map, current: current.index)
            }
            let cx = current.index % size
            let cy = current.index / size
            let leavingBlockedStart = current.index == startIndex && blockedMask[startIndex]

            for direction in 0..<8 {
                let nx = cx + neighborDX[direction]
                let ny = cy + neighborDY[direction]
                if nx < 0 || ny < 0 || nx >= size || ny >= size { continue }
                let nIndex = ny * size + nx
                if buffers.closed[nIndex] == buffers.generation { continue }
                let isGoal = nx == goal.x && ny == goal.y
                if blockedMask[nIndex] && !(isGoal && allowGoalBlocked) { continue }
                let diagonal = neighborDX[direction] != 0 && neighborDY[direction] != 0
                if diagonal && !leavingBlockedStart {
                    let sideA = cy * size + nx
                    let sideB = ny * size + cx
                    if blockedMask[sideA] || blockedMask[sideB] { continue }
                }
                let ortho = weighted ? max(1, costs[nIndex]) : grassOrthoCost
                let step = diagonal ? (ortho * 14) / 10 : ortho
                let currentScore = buffers.gScore[current.index]
                let tentative = currentScore + step
                let known = buffers.seen[nIndex] == buffers.generation ? buffers.gScore[nIndex] : Int.max
                if tentative < known {
                    buffers.seen[nIndex] = buffers.generation
                    buffers.cameFrom[nIndex] = current.index
                    buffers.gScore[nIndex] = tentative
                    buffers.heap.push(HeapNode(index: nIndex, f: tentative + heuristic(nx, ny, goal, minOrtho: minOrtho)))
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
        nearestWalkable(to: target, from: start, map: map, isBlocked: blocked)
    }

    public static func nearestWalkable(
        to target: GridPoint,
        from start: GridPoint,
        map: GameMap,
        blockedMask: [Bool]
    ) -> GridPoint? {
        nearestWalkable(to: target, from: start, map: map, isBlocked: { point in
            blockedMask[map.index(point)]
        })
    }

    private static func nearestWalkable(
        to target: GridPoint,
        from start: GridPoint,
        map: GameMap,
        isBlocked: (GridPoint) -> Bool
    ) -> GridPoint? {
        if map.inBounds(target) && !isBlocked(target) {
            return target
        }
        var best: GridPoint?
        var bestDist = Int.max
        for radius in 1...8 {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    let point = GridPoint(target.x + dx, target.y + dy)
                    guard map.inBounds(point), !isBlocked(point) else { continue }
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

    public static func walkabilityKey(for state: GameState) -> String {
        state.occupancySignature
    }

    /// Orthogonal enter-cost per tile. Stone is cheapest, then dirt, faint trail, grass.
    /// Cached against `pathGrade` so repeated A* calls do not rebuild a 100×100 table.
    public static func stepCosts(for state: GameState) -> [Int] {
        cachedCosts(for: state).values
    }

    private static let costLock = NSLock()
    private static var cachedGradeHash = 0
    private static var cachedCostValues: [Int] = []
    private static var cachedMinCost = grassOrthoCost

    private static let neighborDX = [1, -1, 0, 0, 1, 1, -1, -1]
    private static let neighborDY = [0, 0, 1, -1, 1, -1, 1, -1]

    private struct ResolvedCosts {
        var values: [Int]
        var minCost: Int
    }

    private static func minimumCost(in costs: [Int]) -> Int {
        var lowest = grassOrthoCost
        for cost in costs where cost > 0 && cost < lowest {
            lowest = cost
        }
        return max(1, lowest)
    }

    private static func cachedCosts(for state: GameState) -> ResolvedCosts {
        let count = max(0, state.map.size * state.map.size)
        let hash = gradeHash(state.pathGrade, count: count)
        costLock.lock()
        if hash == cachedGradeHash, cachedCostValues.count == count {
            let hit = ResolvedCosts(values: cachedCostValues, minCost: cachedMinCost)
            costLock.unlock()
            return hit
        }
        costLock.unlock()

        var costs = Array(repeating: grassOrthoCost, count: count)
        var lowest = grassOrthoCost
        let grades = state.pathGrade
        let wear = state.pathWear
        for i in 0..<count {
            let grade = i < grades.count ? grades[i] : 0
            let worn = i < wear.count ? wear[i] : 0
            let cost: Int
            if grade >= PathSurface.stone.rawValue {
                cost = stoneOrthoCost
            } else if grade >= PathSurface.dirt.rawValue || worn >= Catalog.pathEstablishedWear {
                cost = dirtOrthoCost
            } else if grade >= PathSurface.faint.rawValue || worn >= Catalog.pathFaintWear {
                cost = faintOrthoCost
            } else {
                cost = grassOrthoCost
            }
            costs[i] = cost
            if cost < lowest { lowest = cost }
        }

        costLock.lock()
        cachedGradeHash = hash
        cachedCostValues = costs
        cachedMinCost = max(1, lowest)
        costLock.unlock()
        return ResolvedCosts(values: costs, minCost: max(1, lowest))
    }

    private static func gradeHash(_ grades: [UInt8], count: Int) -> Int {
        var hasher = 2_166_136_261
        hasher = hasher &* 16_777_619 &+ count
        var nonzero = 0
        for i in 0..<min(count, grades.count) where grades[i] != 0 {
            hasher = hasher &* 16_777_619 &+ i &+ Int(grades[i])
            nonzero += 1
        }
        hasher = hasher &* 16_777_619 &+ nonzero
        return hasher
    }

    public static func findPath(
        from start: GridPoint,
        to goal: GridPoint,
        state: GameState,
        blockedMask: [Bool],
        allowGoalBlocked: Bool = false
    ) -> [GridPoint]? {
        let resolved = cachedCosts(for: state)
        return findPath(
            from: start,
            to: goal,
            map: state.map,
            blockedMask: blockedMask,
            allowGoalBlocked: allowGoalBlocked,
            stepCosts: resolved.values,
            minOrtho: resolved.minCost
        )
    }

    private static func heuristic(_ a: GridPoint, _ b: GridPoint, minOrtho: Int = grassOrthoCost) -> Int {
        heuristic(a.x, a.y, b, minOrtho: minOrtho)
    }

    private static func heuristic(_ ax: Int, _ ay: Int, _ b: GridPoint, minOrtho: Int) -> Int {
        let dx = abs(ax - b.x)
        let dy = abs(ay - b.y)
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

    /// Reused A* tables. Generation stamps avoid clearing 10,000 slots on every search.
    /// Thread-local so parallel XCTest cases do not serialize on one global buffer.
    private final class SearchBuffers {
        var generation = 1
        var cameFrom: [Int] = []
        var gScore: [Int] = []
        var seen: [Int] = []
        var closed: [Int] = []
        var heap = MinHeap()

        private static let threadKey = "siegewars.pathfinding.buffers"

        static func current() -> SearchBuffers {
            if let existing = Thread.current.threadDictionary[threadKey] as? SearchBuffers {
                return existing
            }
            let created = SearchBuffers()
            Thread.current.threadDictionary[threadKey] = created
            return created
        }

        func prepare(count: Int) {
            if cameFrom.count != count {
                cameFrom = Array(repeating: -1, count: count)
                gScore = Array(repeating: Int.max, count: count)
                seen = Array(repeating: 0, count: count)
                closed = Array(repeating: 0, count: count)
                generation = 1
            }
            if heap.nodes.capacity < 256 {
                heap.nodes.reserveCapacity(512)
            }
            generation += 1
            if generation == Int.max {
                seen = Array(repeating: 0, count: count)
                closed = Array(repeating: 0, count: count)
                generation = 1
            }
        }
    }

    private struct HeapNode {
        var index: Int
        var f: Int
    }

    private struct MinHeap {
        var nodes: [HeapNode] = []

        mutating func removeAll(keepingCapacity: Bool) {
            nodes.removeAll(keepingCapacity: keepingCapacity)
        }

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

/// Remembers failed A* goals so unreachable mines and blocked sites do not
/// rerun a 2,400-node search every tick.
public enum PathSearchMemo {
    private static let lock = NSLock()
    private static var walkabilityKey = ""
    private static var retryAfter: [String: Double] = [:]

    public static func reset() {
        lock.lock()
        walkabilityKey = ""
        retryAfter.removeAll(keepingCapacity: true)
        lock.unlock()
    }

    public static func syncWalkability(_ key: String) {
        lock.lock()
        if walkabilityKey != key {
            walkabilityKey = key
            retryAfter.removeAll(keepingCapacity: true)
        }
        lock.unlock()
    }

    public static func isCoolingDown(_ key: String, gameTime: Double) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let until = retryAfter[key] else { return false }
        return gameTime < until
    }

    public static func rememberFailure(_ key: String, gameTime: Double) {
        lock.lock()
        if retryAfter.count > 400 {
            retryAfter.removeAll(keepingCapacity: true)
        }
        retryAfter[key] = gameTime + Pathfinding.failureCooldownSeconds
        lock.unlock()
    }
}
