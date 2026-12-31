import Foundation

/// Polish inspector copy for a selected village unit. Used by the HUD so a
/// selected unit is never left without a visible name and status.
public struct UnitInspection: Equatable, Sendable {
    public var roleName: String
    public var status: String
    public var canIssueMove: Bool

    public init(roleName: String, status: String, canIssueMove: Bool) {
        self.roleName = roleName
        self.status = status
        self.canIssueMove = canIssueMove
    }

    public var title: String {
        "\(roleName)  •  \(status)"
    }
}

public enum UnitInspectionBuilder {
    public static func fieldUnit(_ unit: FieldUnit, hiddenInForest: Bool) -> UnitInspection {
        var parts: [String] = []
        if unit.destination != nil {
            parts.append("Marsz")
        } else {
            parts.append("Czeka na rozkaz")
        }
        if unit.stealth { parts.append("Skradanie") }
        if hiddenInForest && unit.kind == .scout { parts.append("Ukrycie w lesie") }
        return UnitInspection(
            roleName: unit.kind.polishName,
            status: parts.joined(separator: " • "),
            canIssueMove: true
        )
    }

    public static func person(_ person: Person, state: GameState) -> UnitInspection {
        let role: String
        if person.isIdleCivilian {
            role = "Tragarz"
        } else if let profession = person.profession {
            role = profession.polishName
        } else {
            role = "Tragarz"
        }

        let status: String
        if person.profession == .hunter, state.hunterOrders[person.id] != nil {
            status = "Marsz"
        } else if let outing = state.hunterOutings.first(where: { $0.personID == person.id }) {
            switch outing.phase {
            case .leavingLodge, .stalking: status = "Polowanie"
            case .hunting: status = "Atakuje zwierzynę"
            case .returning: status = "Wraca z łupem"
            case .processing: status = "Oprawia mięso"
            case .atLodge: status = "W chacie"
            }
        } else if state.carrierTasks.contains(where: { $0.personID == person.id }) {
            status = "Niesie towar"
        } else if person.buildingID != nil {
            status = "Pracuje"
        } else {
            status = "Wolny tragarz"
        }

        return UnitInspection(
            roleName: role,
            status: status,
            canIssueMove: person.profession == .hunter
        )
    }

    public static func soldier(_ soldier: Soldier) -> UnitInspection {
        let status = soldier.assignedDefenseBuildingID == nil ? "Garnizon zamku" : "Na posterunku"
        return UnitInspection(
            roleName: soldier.kind.polishName,
            status: status,
            canIssueMove: false
        )
    }
}
