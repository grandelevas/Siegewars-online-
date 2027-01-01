import Foundation

/// Village production, consumption, and net balance for the castle statistics tab.
public enum ProductionStatistics {
    public static let unitLabel = "/ godz."
    public static let workHoursNote = "Produkcja w godzinach pracy. W nocy cywile śpią."

    public enum Group: String, CaseIterable, Sendable {
        case materials
        case food
        case military

        public var polishName: String {
            switch self {
            case .materials: return "Surowce i budulec"
            case .food: return "Żywność"
            case .military: return "Wojsko i transport"
            }
        }

        public var goods: [Good] {
            switch self {
            case .materials:
                return [.logs, .planks, .stone, .coal, .ironOre, .goldOre, .iron, .gold, .coins]
            case .food:
                return [.wheat, .flour, .bread, .water, .pig, .meat, .fish]
            case .military:
                return [.sword, .spear, .bow, .shield, .armor, .lightArmor, .arrows]
            }
        }
    }

    public struct WorkforceSummary: Equatable, Sendable {
        public var population: Int
        public var assignedWorkers: Int
        public var freeCarriers: Int
        public var activeWorkplaces: Int
        public var pausedWorkplaces: Int
        public var donkeyProductionPerHour: Double

        public init(
            population: Int,
            assignedWorkers: Int,
            freeCarriers: Int,
            activeWorkplaces: Int,
            pausedWorkplaces: Int,
            donkeyProductionPerHour: Double
        ) {
            self.population = population
            self.assignedWorkers = assignedWorkers
            self.freeCarriers = freeCarriers
            self.activeWorkplaces = activeWorkplaces
            self.pausedWorkplaces = pausedWorkplaces
            self.donkeyProductionPerHour = donkeyProductionPerHour
        }
    }

    public struct ResourceRow: Equatable, Sendable, Identifiable {
        public var good: Good
        public var group: Group
        public var stock: Int
        public var productionPerHour: Double
        public var consumptionPerHour: Double

        public var id: Good { good }

        public var netPerHour: Double {
            productionPerHour - consumptionPerHour
        }

        public init(
            good: Good,
            group: Group,
            stock: Int,
            productionPerHour: Double,
            consumptionPerHour: Double
        ) {
            self.good = good
            self.group = group
            self.stock = stock
            self.productionPerHour = productionPerHour
            self.consumptionPerHour = consumptionPerHour
        }
    }

    public struct Report: Equatable, Sendable {
        public var workforce: WorkforceSummary
        public var rows: [ResourceRow]
        public var unitLabel: String

        public init(workforce: WorkforceSummary, rows: [ResourceRow], unitLabel: String = ProductionStatistics.unitLabel) {
            self.workforce = workforce
            self.rows = rows
            self.unitLabel = unitLabel
        }

        public func rows(in group: Group) -> [ResourceRow] {
            rows.filter { $0.group == group }
        }
    }

    public static func report(for state: GameState) -> Report {
        var production: [Good: Double] = [:]
        var consumption: [Good: Double] = [:]
        var donkeyRate = 0.0

        for building in state.buildings {
            guard let rates = workplaceRates(building: building, state: state) else { continue }
            for (good, amount) in rates.outputs {
                production[good, default: 0] += amount
            }
            for (good, amount) in rates.inputs {
                consumption[good, default: 0] += amount
            }
            donkeyRate += rates.donkeys
        }

        let eaters = Double(state.people.count + state.soldiers.count)
        let mealsPerHour = eaters * (3600 / Catalog.foodIntervalSeconds)
        applyFoodConsumption(&consumption, mealsPerHour: mealsPerHour, state: state)

        let rows = Group.allCases.flatMap { group in
            group.goods.map { good in
                ResourceRow(
                    good: good,
                    group: group,
                    stock: stock(of: good, in: state),
                    productionPerHour: production[good, default: 0],
                    consumptionPerHour: consumption[good, default: 0]
                )
            }
        }

        let workplaces = state.buildings.filter(\.isWorkplace)
        let workforce = WorkforceSummary(
            population: state.people.count,
            assignedWorkers: state.assignedWorkerCount,
            freeCarriers: state.freeCarrierCount,
            activeWorkplaces: workplaces.filter { $0.isOperational && !$0.isPaused }.count,
            pausedWorkplaces: workplaces.filter { $0.isOperational && $0.isPaused }.count,
            donkeyProductionPerHour: donkeyRate
        )
        return Report(workforce: workforce, rows: rows)
    }

    public static func formatRate(_ value: Double) -> String {
        let magnitude = abs(value)
        if magnitude < 0.05 { return "0" }
        if abs(value - value.rounded()) < 0.05 {
            return String(Int(value.rounded()))
        }
        return String(format: "%.1f", value)
    }

    public static func formatSignedRate(_ value: Double) -> String {
        let formatted = formatRate(abs(value))
        if formatted == "0" { return "0" }
        return value > 0 ? "+\(formatted)" : "-\(formatted)"
    }

    private struct WorkplaceRates {
        var inputs: [Good: Double]
        var outputs: [Good: Double]
        var donkeys: Double
    }

    private static func workplaceRates(building: Building, state: GameState) -> WorkplaceRates? {
        guard building.isOperational, !building.isPaused else { return nil }
        let def = building.definition
        guard !def.recipes.isEmpty else { return nil }
        guard !building.workerIDs.isEmpty else { return nil }

        let recipeIndex = min(
            state.selectedRecipe[building.id, default: building.recipeIndex],
            def.recipes.count - 1
        )
        let recipe = def.recipes[max(0, recipeIndex)]

        var speed = 0.0
        for workerID in building.workerIDs {
            if let person = state.people.first(where: { $0.id == workerID }), let profession = def.profession {
                let level = person.experienceLevel(for: profession)
                speed += Catalog.experienceSpeedMultiplier(level: level) * person.efficiency
            }
        }
        speed *= Catalog.productionMultiplier(level: building.level)
        speed *= state.castleProductionMultiplier
        guard speed > 0 else { return nil }

        var cycle = recipe.cycleSeconds
        if building.kind == .hunter {
            cycle = max(cycle, Catalog.hunterHuntSeconds + Catalog.hunterProcessSeconds)
        }
        if !def.gatherTerrain.isEmpty {
            let distance = Placement.nearestSourceDistance(building: building, map: state.map)
            cycle += Double(distance) * 2.0
        }
        guard cycle > 0 else { return nil }

        let cyclesPerHour = (speed / cycle) * 3600
        var inputs: [Good: Double] = [:]
        var outputs: [Good: Double] = [:]
        for (good, amount) in recipe.inputs where amount > 0 {
            inputs[good] = Double(amount) * cyclesPerHour
        }
        if building.kind != .forester {
            for (good, amount) in recipe.outputs where amount > 0 {
                outputs[good] = Double(amount) * cyclesPerHour
            }
        }
        let donkeys = recipe.producesDonkey ? cyclesPerHour : 0
        return WorkplaceRates(inputs: inputs, outputs: outputs, donkeys: donkeys)
    }

    private static func stock(of good: Good, in state: GameState) -> Int {
        if good == .coins { return state.treasury }
        let buffered = state.buildings.reduce(0) { partial, building in
            partial + building.inputBuffer.amount(of: good) + building.outputBuffer.amount(of: good)
        }
        return state.castleStorage.amount(of: good) + buffered
    }

    /// Civilians and soldiers eat bread, then meat, then fish, one meal every two hours.
    private static func applyFoodConsumption(
        _ consumption: inout [Good: Double],
        mealsPerHour: Double,
        state: GameState
    ) {
        guard mealsPerHour > 0 else { return }
        var remaining = mealsPerHour
        for good in [Good.bread, .meat, .fish] {
            let available = Double(max(0, stock(of: good, in: state)))
            let hourlyStockDraw = min(remaining, available > 0 ? remaining : 0)
            if available > 0 {
                consumption[good, default: 0] += hourlyStockDraw
                remaining -= hourlyStockDraw
            }
            if remaining <= 0.0001 { return }
        }
        if remaining > 0 {
            consumption[.bread, default: 0] += remaining
        }
    }
}
