import Foundation

/// Surface of a village path after foot traffic or a player upgrade.
public enum PathSurface: UInt8, Codable, Sendable {
    case none = 0
    case faint = 1
    case dirt = 2
    case stone = 3

    public var polishName: String {
        switch self {
        case .none: return "Trawa"
        case .faint: return "Wydeptany ślad"
        case .dirt: return "Wydeptana ścieżka"
        case .stone: return "Brukowana droga"
        }
    }

    public var speedBonusPercent: Int {
        switch self {
        case .none, .faint: return 0
        case .dirt: return Catalog.pathDirtSpeedBonusPercent
        case .stone: return Catalog.pathStoneSpeedBonusPercent
        }
    }

    public var isEstablished: Bool {
        self == .dirt || self == .stone
    }
}

public struct PathInspection: Equatable, Sendable {
    public var tile: GridPoint
    public var surface: PathSurface
    public var polishName: String
    public var speedBonusPercent: Int
    public var segmentTiles: [GridPoint]
    public var stoneCost: Int
    public var canUpgrade: Bool

    public init(
        tile: GridPoint,
        surface: PathSurface,
        polishName: String,
        speedBonusPercent: Int,
        segmentTiles: [GridPoint],
        stoneCost: Int,
        canUpgrade: Bool
    ) {
        self.tile = tile
        self.surface = surface
        self.polishName = polishName
        self.speedBonusPercent = speedBonusPercent
        self.segmentTiles = segmentTiles
        self.stoneCost = stoneCost
        self.canUpgrade = canUpgrade
    }
}

/// Foot-traffic wear, established dirt paths, and cobbled upgrades.
public enum DesirePaths {
    private static let allowedLock = NSLock()
    private static var allowedSeed: UInt64?
    private static var allowedSize = 0
    private static var allowedMask: [Bool] = []
    private static let apronLock = NSLock()
    private static var apronKey = ""
    private static var apronMask: [Bool] = []

    public static func tileCount(for map: GameMap) -> Int {
        max(0, map.size * map.size)
    }

    /// Gentle walkable ground and carved mountain passes may hold a path.
    /// Steep unwalkable mountain faces and water never can.
    public static func canHoldPath(on map: GameMap, at point: GridPoint) -> Bool {
        guard map.inBounds(point) else { return false }
        return pathAllowedMask(for: map)[map.index(point)]
    }

    public static func pathAllowedMask(for map: GameMap) -> [Bool] {
        allowedLock.lock()
        if allowedSeed == map.seed, allowedSize == map.size, allowedMask.count == tileCount(for: map) {
            let cached = allowedMask
            allowedLock.unlock()
            return cached
        }
        allowedLock.unlock()

        let count = tileCount(for: map)
        var mask = Array(repeating: false, count: count)
        if map.size > 0 {
            for i in 0..<count {
                mask[i] = computeCanHoldPath(on: map, at: map.point(at: i))
            }
        }

        allowedLock.lock()
        allowedSeed = map.seed
        allowedSize = map.size
        allowedMask = mask
        allowedLock.unlock()
        return mask
    }

    private static func computeCanHoldPath(on map: GameMap, at point: GridPoint) -> Bool {
        guard map.inBounds(point) else { return false }
        switch map.terrain(at: point) {
        case .water, .mountains:
            return false
        case .mountainTrail:
            return true
        case .plains, .forest, .stone, .coal, .iron, .gold:
            return !isSteepMountainFace(on: map, at: point)
        }
    }

    /// A walkable tile whose height jumps toward a neighboring peak is treated
    /// as a steep mountain face, so roads cannot climb the slope.
    public static func isSteepMountainFace(on map: GameMap, at point: GridPoint) -> Bool {
        guard map.inBounds(point) else { return true }
        if map.terrain(at: point) == .mountains { return true }
        if map.terrain(at: point) == .mountainTrail { return false }
        let here = Heightfield3D.tileSample(map: map, point: point).height
        return here >= 8
    }

    public static func ensureStorage(_ state: inout GameState) {
        let count = tileCount(for: state.map)
        var resized = false
        if state.pathWear.count != count {
            state.pathWear = Array(repeating: 0, count: count)
            resized = true
        }
        if state.pathGrade.count != count {
            state.pathGrade = Array(repeating: 0, count: count)
            resized = true
        }
        if state.pathIdle.count != count {
            state.pathIdle = Array(repeating: 0, count: count)
            resized = true
        }
        if resized {
            state.notePathCostsChanged()
        }
        if !state.pathDecayElapsed.isFinite || state.pathDecayElapsed < 0 {
            state.pathDecayElapsed = 0
        }
    }

    /// Old saves stored implicit castle-to-building roads. Convert those into
    /// established dirt paths, then strip anything painted on a mountain face.
    public static func migrate(_ state: inout GameState, seedLegacyIfMissing: Bool = false) {
        let count = tileCount(for: state.map)
        let missing = state.pathWear.count != count || state.pathGrade.count != count
        ensureStorage(&state)
        if seedLegacyIfMissing && missing && state.mapLocked {
            seedLegacyVillageRoads(&state)
        }
        // Live ticks call migrate every frame. Full 10k-tile sanitize is only
        // required when storage was missing or a legacy seed just ran.
        if missing {
            sanitize(&state)
        }
    }

    /// Worn dirt ring around each finished building so nearby traffic merges
    /// onto a shared apron instead of trampling parallel grass tracks.
    public static func seedAllBuildingAprons(_ state: inout GameState) {
        for building in state.buildings where building.phase == .active {
            seedBuildingApron(&state, building: building)
        }
    }

    public static func seedBuildingApron(_ state: inout GameState, building: Building) {
        ensureStorage(&state)
        let occupied = state.occupiedTiles()
        var ring = Set<GridPoint>()
        for tile in building.tiles {
            for neighbor in tile.neighbors8 where state.map.inBounds(neighbor) {
                ring.insert(neighbor)
            }
        }
        for tile in ring {
            guard !occupied.contains(tile) else { continue }
            guard canHoldPath(on: state.map, at: tile) else { continue }
            let index = state.map.index(tile)
            if state.pathGrade[index] >= PathSurface.stone.rawValue { continue }
            state.pathWear[index] = max(state.pathWear[index], Catalog.pathEstablishedWear)
            state.pathGrade[index] = PathSurface.dirt.rawValue
            state.pathIdle[index] = 0
            state.notePathCostsChanged()
        }
    }

    public static func sanitize(_ state: inout GameState) {
        ensureStorage(&state)
        var gradeChanged = false
        for i in state.pathWear.indices {
            let point = state.map.point(at: i)
            if !canHoldPath(on: state.map, at: point) {
                if state.pathWear[i] != 0 || state.pathGrade[i] != 0 {
                    gradeChanged = true
                }
                state.pathWear[i] = 0
                state.pathGrade[i] = 0
                state.pathIdle[i] = 0
                continue
            }
            if !state.pathIdle[i].isFinite || state.pathIdle[i] < 0 {
                state.pathIdle[i] = 0
            }
            state.pathWear[i] = min(state.pathWear[i], Catalog.pathMaxWear)
            let grade = PathSurface(rawValue: state.pathGrade[i]) ?? .none
            let before = state.pathGrade[i]
            if grade == .stone {
                state.pathGrade[i] = PathSurface.stone.rawValue
                state.pathWear[i] = max(state.pathWear[i], Catalog.pathEstablishedWear)
            } else if state.pathWear[i] >= Catalog.pathEstablishedWear {
                state.pathGrade[i] = PathSurface.dirt.rawValue
            } else if state.pathWear[i] >= Catalog.pathFaintWear {
                state.pathGrade[i] = PathSurface.faint.rawValue
            } else {
                state.pathGrade[i] = PathSurface.none.rawValue
            }
            if state.pathGrade[i] != before {
                gradeChanged = true
            }
        }
        if gradeChanged {
            state.notePathCostsChanged()
        }
    }

    public static func seedLegacyVillageRoads(_ state: inout GameState) {
        ensureStorage(&state)
        let legacy = VillagePaths.legacyTiles(map: state.map, buildings: state.buildings)
        for tile in legacy where canHoldPath(on: state.map, at: tile) {
            let index = state.map.index(tile)
            state.pathWear[index] = max(state.pathWear[index], Catalog.pathEstablishedWear)
            if state.pathGrade[index] < PathSurface.dirt.rawValue {
                state.pathGrade[index] = PathSurface.dirt.rawValue
                state.notePathCostsChanged()
            }
            state.pathIdle[index] = 0
        }
    }

    public static func wear(on state: GameState, at point: GridPoint) -> UInt8 {
        guard state.map.inBounds(point), state.pathWear.count == tileCount(for: state.map) else { return 0 }
        return state.pathWear[state.map.index(point)]
    }

    public static func surface(on state: GameState, at point: GridPoint) -> PathSurface {
        guard state.map.inBounds(point) else { return .none }
        let count = tileCount(for: state.map)
        if state.pathGrade.count == count {
            let stored = PathSurface(rawValue: state.pathGrade[state.map.index(point)]) ?? .none
            if stored != .none { return stored }
        }
        guard canHoldPath(on: state.map, at: point) else { return .none }
        let value = wear(on: state, at: point)
        if value >= Catalog.pathEstablishedWear { return .dirt }
        if value >= Catalog.pathFaintWear { return .faint }
        return .none
    }

    public static func isEstablished(_ state: GameState, at point: GridPoint) -> Bool {
        surface(on: state, at: point).isEstablished
    }

    public static func establishedTiles(_ state: GameState) -> Set<GridPoint> {
        var tiles = Set<GridPoint>()
        let count = tileCount(for: state.map)
        guard state.map.size > 0 else { return tiles }
        for i in 0..<count {
            let point = state.map.point(at: i)
            if isEstablished(state, at: point) {
                tiles.insert(point)
            }
        }
        return tiles
    }

    public static func visualTiles(_ state: GameState) -> [(tile: GridPoint, surface: PathSurface)] {
        var result: [(GridPoint, PathSurface)] = []
        let count = tileCount(for: state.map)
        for i in 0..<count {
            let point = state.map.point(at: i)
            let kind = surface(on: state, at: point)
            if kind != .none {
                result.append((point, kind))
            }
        }
        return result
    }

    /// Compact signature of visible path tiers so the atlas rebakes only when a
    /// trail appears, a path becomes permanent, or a road is upgraded.
    /// Hashes stored grades only — never samples height or rebuilds a texture.
    public static func visualSignature(_ state: GameState) -> String {
        var hasher = 2_166_136_261
        let grades = state.pathGrade
        for i in grades.indices where grades[i] != 0 {
            hasher = hasher &* 16_777_619 &+ i &+ Int(grades[i])
        }
        hasher = hasher &* 16_777_619 &+ grades.count
        return "\(grades.count):\(hasher)"
    }

    public static func speedMultiplier(on state: GameState, at point: GridPoint) -> Double {
        switch surface(on: state, at: point) {
        case .stone:
            return 1.0 + Double(Catalog.pathStoneSpeedBonusPercent) / 100.0
        case .dirt:
            return 1.0 + Double(Catalog.pathDirtSpeedBonusPercent) / 100.0
        case .faint, .none:
            return 1.0
        }
    }

    public static func speedMultiplier(on state: GameState, x: Double, y: Double) -> Double {
        let tile = GridPoint(Int(x.rounded()), Int(y.rounded()))
        return speedMultiplier(on: state, at: tile)
    }

    @discardableResult
    public static func recordStep(_ state: inout GameState, at point: GridPoint, amount: UInt8 = 1) -> Bool {
        ensureStorage(&state)
        guard canHoldPath(on: state.map, at: point) else { return false }
        let index = state.map.index(point)
        let before = surface(on: state, at: point)
        let added = Int(state.pathWear[index]) + Int(max(1, amount))
        state.pathWear[index] = UInt8(min(Int(Catalog.pathMaxWear), added))
        state.pathIdle[index] = 0
        if state.pathGrade[index] < PathSurface.stone.rawValue {
            if state.pathWear[index] >= Catalog.pathEstablishedWear {
                state.pathGrade[index] = PathSurface.dirt.rawValue
            } else if state.pathWear[index] >= Catalog.pathFaintWear {
                state.pathGrade[index] = PathSurface.faint.rawValue
            }
        }
        let changed = surface(on: state, at: point) != before
        if changed {
            state.notePathCostsChanged()
        }
        return changed
    }

    /// Unused trails lose wear on a coarse timer. Building aprons stay fresh
    /// while the building remains; cobble decays much more slowly than dirt.
    @discardableResult
    public static func decayUnused(_ state: inout GameState, elapsed: Double) -> Bool {
        ensureStorage(&state)
        let dt = elapsed.isFinite ? max(0, elapsed) : 0
        guard dt > 0 else { return false }
        let protected = maintainedApronMask(state)
        var gradeChanged = false
        for i in state.pathGrade.indices {
            let grade = PathSurface(rawValue: state.pathGrade[i]) ?? .none
            if grade == .none && state.pathWear[i] == 0 {
                state.pathIdle[i] = 0
                continue
            }
            if protected[i] {
                state.pathIdle[i] = 0
                continue
            }
            let idle = Double(state.pathIdle[i]) + dt
            state.pathIdle[i] = Float(min(idle, 1_000_000))
            let before = state.pathGrade[i]
            if grade == .stone {
                if idle >= Catalog.pathStoneToDirtSeconds {
                    state.pathGrade[i] = PathSurface.dirt.rawValue
                    state.pathWear[i] = Catalog.pathEstablishedWear
                }
            } else if idle >= Catalog.pathDirtIdleGraceSeconds {
                let passes = max(1, Int(ceil(dt / max(1, Catalog.pathDecayIntervalSeconds))))
                let loss = Int(Catalog.pathDirtWearLossPerPass) * passes
                state.pathWear[i] = UInt8(max(0, Int(state.pathWear[i]) - loss))
                if state.pathWear[i] >= Catalog.pathEstablishedWear {
                    state.pathGrade[i] = PathSurface.dirt.rawValue
                } else if state.pathWear[i] >= Catalog.pathFaintWear {
                    state.pathGrade[i] = PathSurface.faint.rawValue
                } else {
                    state.pathGrade[i] = PathSurface.none.rawValue
                    if state.pathWear[i] == 0 {
                        state.pathIdle[i] = 0
                    }
                }
            }
            if state.pathGrade[i] != before {
                gradeChanged = true
            }
        }
        if gradeChanged {
            state.notePathCostsChanged()
        }
        return gradeChanged
    }

    public static func maintainedApronMask(_ state: GameState) -> [Bool] {
        let key = "\(state.map.seed):\(state.buildings.count):\(state.buildings.map { "\($0.id):\($0.phase.rawValue):\($0.origin.x),\($0.origin.y)" }.joined(separator: "|"))"
        apronLock.lock()
        if apronKey == key, apronMask.count == tileCount(for: state.map) {
            let hit = apronMask
            apronLock.unlock()
            return hit
        }
        apronLock.unlock()

        let count = tileCount(for: state.map)
        var mask = Array(repeating: false, count: count)
        let occupied = state.occupiedTiles()
        for building in state.buildings where building.phase == .active {
            for tile in building.tiles {
                for neighbor in tile.neighbors8 where state.map.inBounds(neighbor) {
                    guard !occupied.contains(neighbor) else { continue }
                    guard canHoldPath(on: state.map, at: neighbor) else { continue }
                    mask[state.map.index(neighbor)] = true
                }
            }
        }
        apronLock.lock()
        apronKey = key
        apronMask = mask
        apronLock.unlock()
        return mask
    }

    public static func recordTravel(_ state: inout GameState, from start: GridPoint, to end: GridPoint) {
        recordStep(&state, at: start)
        if start != end {
            recordStep(&state, at: end)
        }
    }

    public static func inspect(_ state: GameState, at point: GridPoint) -> PathInspection? {
        let kind = surface(on: state, at: point)
        guard kind.isEstablished else { return nil }
        let segment = upgradeSegment(state, from: point)
        let cost = segment.count * Catalog.pathUpgradeStonePerTile
        return PathInspection(
            tile: point,
            surface: kind,
            polishName: kind.polishName,
            speedBonusPercent: kind.speedBonusPercent,
            segmentTiles: segment,
            stoneCost: cost,
            canUpgrade: kind == .dirt && !segment.isEmpty
        )
    }

    /// Walks the connected dirt corridor through the tapped tile and stops at
    /// junctions, dead ends, buildings, or already paved stone.
    public static func upgradeSegment(_ state: GameState, from origin: GridPoint) -> [GridPoint] {
        guard surface(on: state, at: origin) == .dirt else { return [] }
        var tiles: Set<GridPoint> = [origin]
        let arms = dirtNeighbors(state, of: origin)
        if arms.count <= 2 {
            for start in arms {
                walkCorridor(state, from: origin, toward: start, into: &tiles)
            }
        } else {
            for start in arms {
                tiles.insert(start)
                walkCorridor(state, from: origin, toward: start, into: &tiles)
            }
        }
        return tiles.sorted { lhs, rhs in
            if lhs.y != rhs.y { return lhs.y < rhs.y }
            return lhs.x < rhs.x
        }
    }

    @discardableResult
    public static func upgrade(_ state: inout GameState, at point: GridPoint) -> PathInspection? {
        migrate(&state)
        guard let inspection = inspect(state, at: point), inspection.canUpgrade else { return inspect(state, at: point) }
        let cost = inspection.stoneCost
        guard cost > 0, state.castleStorage.amount(of: .stone) >= cost else { return inspection }
        guard state.castleStorage.remove(.stone, cost) else { return inspection }
        for tile in inspection.segmentTiles {
            guard canHoldPath(on: state.map, at: tile) else { continue }
            let index = state.map.index(tile)
            state.pathGrade[index] = PathSurface.stone.rawValue
            state.pathWear[index] = max(state.pathWear[index], Catalog.pathEstablishedWear)
            state.pathIdle[index] = 0
        }
        state.notePathCostsChanged()
        return inspect(state, at: point)
    }

    /// Castle and building upgrades pave nearby established dirt paths for free,
    /// so the village core becomes cobbled without tapping every tile.
    @discardableResult
    public static func paveAroundUpgradedBuilding(_ state: inout GameState, building: Building) -> [GridPoint] {
        migrate(&state)
        guard building.level >= 2 else { return [] }
        let radius = building.kind == .castle ? Catalog.castlePathPaveRadius : Catalog.buildingPathPaveRadius
        let radius2 = Double(radius * radius)
        var paved: [GridPoint] = []
        let origin = building.center
        for dy in -radius...radius {
            for dx in -radius...radius {
                if Double(dx * dx + dy * dy) > radius2 { continue }
                let point = GridPoint(origin.x + dx, origin.y + dy)
                guard surface(on: state, at: point) == .dirt else { continue }
                let index = state.map.index(point)
                state.pathGrade[index] = PathSurface.stone.rawValue
                state.pathWear[index] = max(state.pathWear[index], Catalog.pathEstablishedWear)
                state.pathIdle[index] = 0
                paved.append(point)
            }
        }
        if !paved.isEmpty {
            state.notePathCostsChanged()
        }
        return paved
    }

    private static func dirtNeighbors(_ state: GameState, of point: GridPoint) -> [GridPoint] {
        point.neighbors8.filter { neighbor in
            surface(on: state, at: neighbor) == .dirt && state.building(at: neighbor) == nil
        }
    }

    private static func walkCorridor(
        _ state: GameState,
        from origin: GridPoint,
        toward start: GridPoint,
        into tiles: inout Set<GridPoint>
    ) {
        var previous = origin
        var current = start
        var guardCounter = 0
        while guardCounter < state.map.size * 2 {
            guardCounter += 1
            guard surface(on: state, at: current) == .dirt else { break }
            if state.building(at: current) != nil { break }
            tiles.insert(current)
            let next = dirtNeighbors(state, of: current).filter { $0 != previous }
            if next.count != 1 { break }
            previous = current
            current = next[0]
        }
    }
}
