import Foundation

public enum BuildQueue {
    public static func queuedBuildings(_ state: GameState) -> [Building] {
        state.buildings
            .filter(\.isQueuedConstruction)
            .sorted(by: ranksHigher)
    }

    public static func ranksHigher(_ lhs: Building, _ rhs: Building) -> Bool {
        if lhs.buildPriority != rhs.buildPriority {
            return lhs.buildPriority > rhs.buildPriority
        }
        if lhs.buildOrder != rhs.buildOrder {
            return lhs.buildOrder < rhs.buildOrder
        }
        return lhs.id < rhs.id
    }

    public static func priority(of buildingID: Int?, in state: GameState) -> Int {
        priority(of: buildingID, buildings: state.buildings)
    }

    public static func priority(of buildingID: Int?, buildings: [Building]) -> Int {
        guard let buildingID, let building = buildings.first(where: { $0.id == buildingID }), building.isQueuedConstruction else {
            return Int.min / 4
        }
        return building.buildPriority
    }

    public static func haulRanksHigher(_ lhs: HaulRequest, _ rhs: HaulRequest, state: GameState) -> Bool {
        haulRanksHigher(lhs, rhs, buildings: state.buildings)
    }

    public static func haulRanksHigher(_ lhs: HaulRequest, _ rhs: HaulRequest, buildings: [Building]) -> Bool {
        let leftConstruction = lhs.purpose == .construction
        let rightConstruction = rhs.purpose == .construction
        if leftConstruction != rightConstruction {
            return leftConstruction && !rightConstruction
        }
        if leftConstruction && rightConstruction {
            if let leftID = lhs.toBuildingID, let rightID = rhs.toBuildingID,
               let leftBuilding = buildings.first(where: { $0.id == leftID }),
               let rightBuilding = buildings.first(where: { $0.id == rightID }),
               leftBuilding.isQueuedConstruction, rightBuilding.isQueuedConstruction {
                if ranksHigher(leftBuilding, rightBuilding) { return true }
                if ranksHigher(rightBuilding, leftBuilding) { return false }
            } else {
                let lp = priority(of: lhs.toBuildingID, buildings: buildings)
                let rp = priority(of: rhs.toBuildingID, buildings: buildings)
                if lp != rp { return lp > rp }
            }
        }
        if lhs.createdTick != rhs.createdTick {
            return lhs.createdTick < rhs.createdTick
        }
        return lhs.id < rhs.id
    }

    public static func builtCount(of kind: BuildingKind, in state: GameState) -> (built: Int, constructing: Int) {
        var built = 0
        var constructing = 0
        for building in state.buildings where building.kind == kind {
            if building.phase == .constructing {
                constructing += 1
            } else if building.phase != .demolishing {
                built += 1
            }
        }
        return (built, constructing)
    }

    /// Distinct ranks: first displayed slot gets the highest priority, last gets 1.
    public static func normalizeRanks(_ state: inout GameState) {
        let orderedIDs = queuedBuildings(state).map(\.id)
        let count = orderedIDs.count
        for (index, id) in orderedIDs.enumerated() {
            guard let buildingIndex = state.buildingIndex(id: id) else { continue }
            state.buildings[buildingIndex].buildPriority = count - index
        }
    }

    @discardableResult
    public static func moveUp(buildingID: Int, state: inout GameState) -> Bool {
        move(buildingID: buildingID, delta: -1, state: &state)
    }

    @discardableResult
    public static func moveDown(buildingID: Int, state: inout GameState) -> Bool {
        move(buildingID: buildingID, delta: 1, state: &state)
    }

    @discardableResult
    public static func jumpToFront(buildingID: Int, state: inout GameState) -> Bool {
        var queue = queuedBuildings(state)
        guard let index = queue.firstIndex(where: { $0.id == buildingID }) else { return false }
        if index == 0 {
            normalizeRanks(&state)
            return true
        }
        let item = queue.remove(at: index)
        queue.insert(item, at: 0)
        applyOrder(queue.map(\.id), state: &state)
        state.statusMessage = "Plac budowy przesunięty na start."
        return true
    }

    @discardableResult
    private static func move(buildingID: Int, delta: Int, state: inout GameState) -> Bool {
        var queue = queuedBuildings(state)
        guard let index = queue.firstIndex(where: { $0.id == buildingID }) else { return false }
        let target = index + delta
        guard queue.indices.contains(target) else { return false }
        queue.swapAt(index, target)
        applyOrder(queue.map(\.id), state: &state)
        state.statusMessage = "Zmieniono kolejność budowy."
        return true
    }

    private static func applyOrder(_ orderedIDs: [Int], state: inout GameState) {
        let count = orderedIDs.count
        for (index, id) in orderedIDs.enumerated() {
            guard let buildingIndex = state.buildingIndex(id: id) else { continue }
            state.buildings[buildingIndex].buildPriority = count - index
        }
    }
}

public enum BuildingStall: String, Equatable, Sendable {
    case missingWorker
    case missingInput
    case paused
}

public enum ConstructionWait: String, Equatable, Sendable {
    case missingCarriers

    public var polishLabel: String {
        switch self {
        case .missingCarriers: return "Brak tragarzy"
        }
    }
}

public enum VillageLaborStatus {
    public static let noFreeCarriersWarning =
        "Brak wolnych tragarzy — wstrzymaj pracę budynku, aby zwolnić pracowników"

    public static func showsNoFreeCarriersWarning(in state: GameState) -> Bool {
        state.mapLocked && state.phase == .playing && !state.people.isEmpty && !state.hasFreeCarriers
    }
}

public enum BuildingMapStatus {
    /// Floating `Zzz` badge. Fortifications and military buildings never sleep.
    /// Night badges stay on civilian houses, staffed civilian workplaces, and a
    /// castle that still shelters civilian residents. Paused civilian workplaces
    /// keep the resting badge by day as well.
    public static func showsSleepBadge(for building: Building, in state: GameState) -> Bool {
        if building.kind.isMilitary || building.definition.isDefense {
            return false
        }
        if building.phase == .active, building.isPaused, building.isWorkplace {
            return true
        }
        guard VillageLife.civiliansAreSleeping(at: state.gameTime) else { return false }
        guard building.phase == .active else { return false }
        if building.kind.isCivilianHousing {
            return VillageLife.civilianResidents(in: building, state: state) > 0
        }
        if building.isWorkplace {
            return !building.workerIDs.isEmpty
        }
        return false
    }

    public static func stall(for building: Building, in state: GameState) -> BuildingStall? {
        guard building.phase == .active else { return nil }
        if building.isPaused && building.isWorkplace {
            return .paused
        }
        let neededWorkers = Catalog.workers(for: building.kind, level: building.level)
        if neededWorkers > 0 && building.workerIDs.count < neededWorkers {
            return .missingWorker
        }
        let def = building.definition
        guard !def.recipes.isEmpty else { return nil }
        let recipeIndex = min(state.selectedRecipe[building.id, default: building.recipeIndex], def.recipes.count - 1)
        let recipe = def.recipes[max(0, recipeIndex)]
        if !recipe.inputs.isEmpty && !building.inputBuffer.has(recipe.inputs) {
            return .missingInput
        }
        return nil
    }

    public static func constructionWait(for building: Building, in state: GameState) -> ConstructionWait? {
        guard building.isQueuedConstruction else { return nil }
        if !building.materialsReady && !state.hasFreeCarriers {
            return .missingCarriers
        }
        return nil
    }

    public static func constructionCaption(for building: Building, in state: GameState) -> String {
        if let wait = constructionWait(for: building, in: state) {
            return wait.polishLabel
        }
        if building.materialsReady {
            return "\(Int((min(max(building.progress, 0), 1) * 100).rounded()))%"
        }
        return "Deski \(building.deliveredPlanks)/\(building.neededPlanks)  Kamień \(building.deliveredStone)/\(building.neededStone)"
    }
}
