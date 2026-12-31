import Foundation

/// Exact next-level deltas shown in every building inspector before `Ulepsz`.
public struct UpgradePreview: Equatable, Sendable {
    public var nextLevel: Int
    public var planks: Int
    public var stone: Int
    public var seconds: Double
    public var lines: [String]

    public init(nextLevel: Int, planks: Int, stone: Int, seconds: Double, lines: [String]) {
        self.nextLevel = nextLevel
        self.planks = planks
        self.stone = stone
        self.seconds = seconds
        self.lines = lines
    }

    public var costLine: String {
        "Koszt: \(planks) desek, \(stone) kamienia, \(Self.durationText(seconds))."
    }

    public static func durationText(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 && minutes > 0 {
            return "\(hours) h \(minutes) min"
        }
        if hours > 0 {
            return "\(hours) h"
        }
        if minutes > 0 {
            return "\(minutes) min"
        }
        return "\(total) s"
    }
}

public extension Catalog {
    static func upgradePreview(for kind: BuildingKind, fromLevel: Int) -> UpgradePreview? {
        let def = definition(for: kind)
        let current = max(1, fromLevel)
        guard current < def.maxLevel else { return nil }
        let next = current + 1
        let cost = upgradeCost(for: kind, toLevel: next)
        var lines: [String] = ["Następny poziom: \(next)"]

        let hpDelta = battleHP(for: kind, level: next) - battleHP(for: kind, level: current)
        if hpDelta != 0 {
            lines.append("+\(hpDelta) HP")
        }

        let housingDelta = housing(for: kind, level: next) - housing(for: kind, level: current)
        if housingDelta != 0 {
            lines.append("+\(housingDelta) miejsca dla ludzi")
        }

        let warehouseDelta = warehouseCapacity(for: kind, level: next) - warehouseCapacity(for: kind, level: current)
        if warehouseDelta != 0 {
            lines.append("+\(warehouseDelta) pojemności magazynu")
        }

        let workerDelta = workers(for: kind, level: next) - workers(for: kind, level: current)
        if workerDelta != 0 {
            lines.append("+\(workerDelta) pracownik")
        }

        if def.profession != nil {
            let before = productionMultiplier(level: current)
            let after = productionMultiplier(level: next)
            let percent = Int(((after / max(before, 0.0001)) - 1) * 100)
            if percent > 0 {
                lines.append("+\(percent)% wydajność/produkcja")
            }
        }

        if kind == .barracks {
            lines.append("+50 miejsc wojska")
        }

        if def.isDefense {
            let before = defenderSlots(for: kind, level: current)
            let after = defenderSlots(for: kind, level: next)
            if after > before {
                lines.append("+\(after - before) miejsca obrony")
            }
        }

        if kind == .castle {
            let garrisonDelta = castleGarrisonCount(level: next) - castleGarrisonCount(level: current)
            if garrisonDelta > 0 {
                lines.append("+\(garrisonDelta) załoga zamku")
            }
            let prodBefore = castleProductionMultiplier(level: current)
            let prodAfter = castleProductionMultiplier(level: next)
            let prodPercent = Int(((prodAfter / max(prodBefore, 0.0001)) - 1) * 100)
            if prodPercent > 0 {
                lines.append("+\(prodPercent)% produkcji wioski")
            }
        }

        lines.append(UpgradePreview(nextLevel: next, planks: cost.planks, stone: cost.stone, seconds: cost.seconds, lines: []).costLine)
        return UpgradePreview(
            nextLevel: next,
            planks: cost.planks,
            stone: cost.stone,
            seconds: cost.seconds,
            lines: lines
        )
    }
}
