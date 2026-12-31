import Foundation

/// Result of tapping a village tile. Indoor or sleeping workers never win
/// against the building they occupy, day or night.
public enum VillageTapResult: Equatable, Sendable {
    case fieldUnit(Int)
    case hunter(Int)
    case person(Int)
    case soldier(Int)
    case building(Int)
    case path(GridPoint)
    case empty
}

public enum VillageSelection {
    public static func resolve(tile: GridPoint, state: GameState) -> VillageTapResult {
        let sleeping = VillageLife.civiliansAreSleeping(at: state.gameTime)
        let building = state.building(at: tile)

        if let unit = nearestFieldUnit(to: tile, state: state) {
            if building == nil || hypot(unit.x - Double(tile.x), unit.y - Double(tile.y)) <= 0.85 {
                return .fieldUnit(unit.id)
            }
        }

        if let soldier = nearestSoldier(to: tile, state: state), building == nil {
            return .soldier(soldier)
        }

        if let building {
            return .building(building.id)
        }

        if !sleeping, let hunter = nearestHunter(to: tile, state: state), !isIndoor(hunter, state: state) {
            return .hunter(hunter.id)
        }

        if !sleeping, let person = nearestVisiblePerson(to: tile, state: state), !isIndoor(person, state: state) {
            return .person(person.id)
        }

        if let soldier = nearestSoldier(to: tile, state: state) {
            return .soldier(soldier)
        }

        if DesirePaths.isEstablished(state, at: tile) {
            return .path(tile)
        }
        return .empty
    }

    public static func isIndoor(_ person: Person, state: GameState) -> Bool {
        if VillageLife.civiliansAreSleeping(at: state.gameTime) {
            return true
        }
        let tile = GridPoint(Int(person.x.rounded()), Int(person.y.rounded()))
        if let buildingID = person.buildingID, let building = state.building(id: buildingID) {
            if building.tiles.contains(tile) || tile == building.center {
                return true
            }
        }
        if let occupant = state.building(at: tile), occupant.kind != .gate {
            return true
        }
        return false
    }

    public static func pickPrefersBuilding(
        hit: MapPicking.Hit,
        state: GameState
    ) -> MapPicking.Hit {
        if VillageLife.civiliansAreSleeping(at: state.gameTime), hit.hunterID != nil {
            if let building = state.building(at: hit.tile) {
                var next = hit
                next.hunterID = nil
                next.buildingID = building.id
                next.tile = building.center
                return next
            }
        }
        if let hunterID = hit.hunterID,
           let hunter = state.people.first(where: { $0.id == hunterID }),
           isIndoor(hunter, state: state),
           let building = state.building(at: hit.tile) ?? hunter.buildingID.flatMap({ state.building(id: $0) }) {
            var next = hit
            next.hunterID = nil
            next.buildingID = building.id
            next.tile = building.center
            return next
        }
        return hit
    }

    private static func nearestFieldUnit(to tile: GridPoint, state: GameState) -> FieldUnit? {
        state.fieldUnits.min { lhs, rhs in
            hypot(lhs.x - Double(tile.x), lhs.y - Double(tile.y))
                < hypot(rhs.x - Double(tile.x), rhs.y - Double(tile.y))
        }.flatMap { unit in
            hypot(unit.x - Double(tile.x), unit.y - Double(tile.y)) <= 1.35 ? unit : nil
        }
    }

    private static func nearestHunter(to tile: GridPoint, state: GameState) -> Person? {
        state.people.filter { $0.profession == .hunter }.min { lhs, rhs in
            hypot(lhs.x - Double(tile.x), lhs.y - Double(tile.y))
                < hypot(rhs.x - Double(tile.x), rhs.y - Double(tile.y))
        }.flatMap { hunter in
            hypot(hunter.x - Double(tile.x), hunter.y - Double(tile.y)) <= 1.45 ? hunter : nil
        }
    }

    private static func nearestVisiblePerson(to tile: GridPoint, state: GameState) -> Person? {
        let visible = state.people.filter { person in
            person.buildingID != nil
                || person.profession == .hunter
                || state.carrierTasks.contains { $0.personID == person.id }
        }
        return visible.min { lhs, rhs in
            hypot(lhs.x - Double(tile.x), lhs.y - Double(tile.y))
                < hypot(rhs.x - Double(tile.x), rhs.y - Double(tile.y))
        }.flatMap { person in
            hypot(person.x - Double(tile.x), person.y - Double(tile.y)) <= 1.35 ? person : nil
        }
    }

    private static func nearestSoldier(to tile: GridPoint, state: GameState) -> Int? {
        guard let castle = state.castle else { return nil }
        return state.soldiers.enumerated().compactMap { index, soldier -> (Int, Double)? in
            let gx: Double
            let gy: Double
            if let defenseID = soldier.assignedDefenseBuildingID, let defense = state.building(id: defenseID) {
                gx = Double(defense.origin.x)
                gy = Double(defense.origin.y)
            } else {
                let col = index % 6
                let row = index / 6
                gx = Double(castle.origin.x + 1 + col)
                gy = Double(castle.origin.y - 1 - row)
            }
            let distance = hypot(gx - Double(tile.x), gy - Double(tile.y))
            return distance <= 1.45 ? (soldier.id, distance) : nil
        }.min { $0.1 < $1.1 }?.0
    }
}
