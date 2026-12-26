import Foundation

public enum Ranking {
    public static func attackerElements(destructionPercent: Double) -> Int {
        if destructionPercent < 50 { return 0 }
        if destructionPercent < 75 { return 1 }
        if destructionPercent < 100 { return 2 }
        return 3
    }

    public static func defenderElements(destructionPercent: Double) -> Int {
        if destructionPercent <= 25 { return 3 }
        if destructionPercent <= 50 { return 2 }
        if destructionPercent <= 75 { return 1 }
        return 0
    }

    public static func destructionPercent(buildingDamage: Double, buildingMax: Double, unitDamage: Double, unitMax: Double) -> Double {
        let b = buildingMax <= 0 ? 0 : min(1, max(0, buildingDamage / buildingMax))
        let u = unitMax <= 0 ? 0 : min(1, max(0, unitDamage / unitMax))
        return (0.75 * b + 0.25 * u) * 100
    }

    public static func lootFraction(destructionPercent: Double) -> Double {
        min(1, max(0, destructionPercent / 100))
    }
}
