import Foundation

/// Compact castle-panel tabs. Every stored good belongs to exactly one stock tab.
public enum CastleStockTab: String, CaseIterable, Sendable {
    case materials
    case food
    case transport
    case military
    case statistics

    public var polishName: String {
        switch self {
        case .materials: return "Surowce"
        case .food: return "Żywność"
        case .transport: return "Transport"
        case .military: return "Wojsko"
        case .statistics: return "Statystyki"
        }
    }

    /// Warehouse goods shown on this tab. Coins stay on the treasury tile in Surowce.
    public var goods: [Good] {
        switch self {
        case .materials:
            return [.logs, .planks, .stone, .coal, .ironOre, .goldOre, .iron, .gold, .water]
        case .food:
            return [.wheat, .flour, .bread, .pig, .meat, .fish]
        case .transport, .statistics:
            return []
        case .military:
            return [.sword, .spear, .bow, .shield, .armor, .lightArmor, .arrows]
        }
    }

    public static var stockGoods: [Good] {
        allCases.flatMap(\.goods)
    }
}
