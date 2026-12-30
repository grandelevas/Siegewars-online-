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
        guard let buildingID, let building = state.building(id: buildingID), building.isQueuedConstruction else {
            return Int.min / 4
        }
        return building.buildPriority
    }

    public static func haulRanksHigher(_ lhs: HaulRequest, _ rhs: HaulRequest, state: GameState) -> Bool {
        let leftConstruction = lhs.purpose == .construction
        let rightConstruction = rhs.purpose == .construction
        if leftConstruction != rightConstruction {
            return leftConstruction && !rightConstruction
        }
        if leftConstruction && rightConstruction {
            let lp = priority(of: lhs.toBuildingID, in: state)
            let rp = priority(of: rhs.toBuildingID, in: state)
            if lp != rp { return lp > rp }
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
}
