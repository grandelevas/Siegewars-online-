import Foundation

public enum WheatStage: String, Codable, Sendable {
    case sown
    case sprouts
    case ripe

    public var polishName: String {
        switch self {
        case .sown: return "Świeżo zasiane"
        case .sprouts: return "Młode źdźbła"
        case .ripe: return "Dojrzała pszenica"
        }
    }
}

public struct WheatPatch: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var farmID: Int
    public var tile: GridPoint
    public var stage: WheatStage
    public var growth: Double

    public init(id: Int, farmID: Int, tile: GridPoint, stage: WheatStage = .sown, growth: Double = 0) {
        self.id = id
        self.farmID = farmID
        self.tile = tile
        self.stage = stage
        self.growth = growth
    }
}

/// Visible wheat sowing, growth, and harvest around each farm.
public enum WheatFields {
    public static func ensureDefaultZone(_ state: inout GameState, farm: Building) {
        guard farm.kind == .wheatFarm else { return }
        if state.plantingZone(for: farm.id) == nil {
            state.plantingZones.append(
                PlantingZone(buildingID: farm.id, center: farm.center, radius: Catalog.farmZoneRadius)
            )
        }
    }

    public static func canSow(on state: GameState, at point: GridPoint, farm: Building) -> Bool {
        canSow(on: state, at: point, farm: farm, occupied: nil, patches: nil)
    }

    private static func canSow(
        on state: GameState,
        at point: GridPoint,
        farm: Building,
        occupied: Set<GridPoint>?,
        patches: [GridPoint: WheatPatch]?
    ) -> Bool {
        guard state.map.inBounds(point) else { return false }
        guard state.map.terrain(at: point) == .plains else { return false }
        if let occupied {
            guard !occupied.contains(point) else { return false }
        } else {
            guard state.building(at: point) == nil else { return false }
        }
        guard !state.map.hasTree(at: point) else { return false }
        guard DesirePaths.canHoldPath(on: state.map, at: point) else { return false }
        guard !DesirePaths.isEstablished(state, at: point) else { return false }
        guard state.map.terrain(at: point).depositKind == nil else { return false }
        if let patches, patches[point] != nil { return false }
        let zone = state.plantingZone(for: farm.id)
            ?? PlantingZone(buildingID: farm.id, center: farm.center, radius: Catalog.farmZoneRadius)
        return zone.contains(point)
    }

    public static func patch(on state: GameState, at point: GridPoint) -> WheatPatch? {
        state.wheatPatches.first { $0.tile == point }
    }

    public static func advanceGrowth(_ state: inout GameState, dt: Double) {
        for i in state.wheatPatches.indices {
            switch state.wheatPatches[i].stage {
            case .sown:
                state.wheatPatches[i].growth += dt / max(1, Catalog.wheatSownSeconds)
                if state.wheatPatches[i].growth >= 1 {
                    state.wheatPatches[i].stage = .sprouts
                    state.wheatPatches[i].growth = 0
                }
            case .sprouts:
                state.wheatPatches[i].growth += dt / max(1, Catalog.wheatSproutSeconds)
                if state.wheatPatches[i].growth >= 1 {
                    state.wheatPatches[i].stage = .ripe
                    state.wheatPatches[i].growth = 1
                }
            case .ripe:
                state.wheatPatches[i].growth = 1
            }
        }
    }

    public static func tickFarms(_ state: inout GameState, dt: Double) {
        advanceGrowth(&state, dt: dt)
        let occupied = state.occupiedTiles()
        var patches = Dictionary(uniqueKeysWithValues: state.wheatPatches.map { ($0.tile, $0) })
        var peopleIndex: [Int: Int] = [:]
        for (index, person) in state.people.enumerated() {
            peopleIndex[person.id] = index
        }
        for i in state.buildings.indices where state.buildings[i].kind == .wheatFarm && state.buildings[i].canStaffWorkers {
            ensureDefaultZone(&state, farm: state.buildings[i])
            let farm = state.buildings[i]
            let outputSpace = Catalog.bufferCapacity(base: farm.definition.outputBufferBase, level: farm.level)
            for workerID in farm.workerIDs {
                guard let personIndex = peopleIndex[workerID] else { continue }
                state.people[personIndex].experience[Profession.farmer.rawValue, default: 0] += dt
                guard let target = workTarget(state, farm: farm, from: state.people[personIndex], occupied: occupied, patches: patches) else {
                    state.people[personIndex].x = Double(farm.center.x)
                    state.people[personIndex].y = Double(farm.center.y)
                    continue
                }
                walkFarmer(&state, personIndex: personIndex, toward: target, dt: dt)
                let here = GridPoint(
                    Int(state.people[personIndex].x.rounded()),
                    Int(state.people[personIndex].y.rounded())
                )
                guard here == target else { continue }
                if let ripe = patches[target], ripe.stage == .ripe {
                    if state.buildings[i].outputBuffer.total < outputSpace {
                        state.wheatPatches.removeAll { $0.id == ripe.id }
                        patches.removeValue(forKey: target)
                        state.buildings[i].outputBuffer.add(.wheat, 1)
                    }
                } else if patches[target] == nil, canSow(on: state, at: target, farm: farm, occupied: occupied, patches: patches) {
                    let id = state.allocateWheatID()
                    let sown = WheatPatch(id: id, farmID: farm.id, tile: target)
                    state.wheatPatches.append(sown)
                    patches[target] = sown
                }
            }
        }
        let farmIDs = Set(state.buildings.filter { $0.kind == .wheatFarm }.map(\.id))
        state.wheatPatches.removeAll { !farmIDs.contains($0.farmID) }
    }

    public static func workTarget(_ state: GameState, farm: Building, from person: Person) -> GridPoint? {
        workTarget(state, farm: farm, from: person, occupied: state.occupiedTiles(), patches: Dictionary(uniqueKeysWithValues: state.wheatPatches.map { ($0.tile, $0) }))
    }

    private static func workTarget(
        _ state: GameState,
        farm: Building,
        from person: Person,
        occupied: Set<GridPoint>,
        patches: [GridPoint: WheatPatch]
    ) -> GridPoint? {
        let origin = GridPoint(Int(person.x.rounded()), Int(person.y.rounded()))
        let ripe = patches.values
            .filter { $0.farmID == farm.id && $0.stage == .ripe }
            .map(\.tile)
            .min { origin.manhattan(to: $0) < origin.manhattan(to: $1) }
        if let ripe { return ripe }
        var best: GridPoint?
        var bestDist = Int.max
        let zone = state.plantingZone(for: farm.id)
            ?? PlantingZone(buildingID: farm.id, center: farm.center, radius: Catalog.farmZoneRadius)
        for dy in -zone.radius...zone.radius {
            for dx in -zone.radius...zone.radius {
                let point = GridPoint(zone.center.x + dx, zone.center.y + dy)
                guard canSow(on: state, at: point, farm: farm, occupied: occupied, patches: patches) else { continue }
                let dist = origin.manhattan(to: point)
                if dist < bestDist {
                    bestDist = dist
                    best = point
                }
            }
        }
        return best
    }

    private static let farmerRouteLock = NSLock()
    private static var farmerRoutes: [Int: (target: GridPoint, path: [GridPoint], generation: UInt64)] = [:]

    private static func walkFarmer(_ state: inout GameState, personIndex: Int, toward target: GridPoint, dt: Double) {
        let start = GridPoint(Int(state.people[personIndex].x.rounded()), Int(state.people[personIndex].y.rounded()))
        let personID = state.people[personIndex].id
        let path: [GridPoint]
        farmerRouteLock.lock()
        let cachedRoute = farmerRoutes[personID]
        farmerRouteLock.unlock()
        if let route = cachedRoute, route.target == target, route.generation == state.pathCostGeneration, let index = route.path.firstIndex(of: start) {
            path = Array(route.path[index...])
        } else if start == target {
            path = [start]
        } else {
            if Simulation.fastForwarding {
                path = [start, target]
            } else {
                let mask = state.unitBlockedMask()
                if let found = Pathfinding.findPath(from: start, to: target, state: state, blockedMask: mask, allowGoalBlocked: true) {
                    path = found
                    farmerRouteLock.lock()
                    if farmerRoutes.count > 200 {
                        farmerRoutes.removeAll(keepingCapacity: true)
                    }
                    farmerRoutes[personID] = (target, path, state.pathCostGeneration)
                    farmerRouteLock.unlock()
                } else {
                    path = [start, target]
                }
            }
        }
        let speed = Catalog.carrierSpeedFoot * DesirePaths.speedMultiplier(
            on: state,
            x: state.people[personIndex].x,
            y: state.people[personIndex].y
        )
        Simulation.followWorldPath(&state, personIndex: personIndex, path: path, dt: dt, speed: speed)
    }
}
