import Foundation

/// Compact production copy for the building inspector and the Buduj picker.
public enum BuildingProduction {
    public struct Summary: Equatable, Sendable {
        public var producesLine: String
        public var needsLine: String
        public var stockLine: String
        public var pickerLine: String

        public init(producesLine: String, needsLine: String, stockLine: String, pickerLine: String) {
            self.producesLine = producesLine
            self.needsLine = needsLine
            self.stockLine = stockLine
            self.pickerLine = pickerLine
        }
    }

    public static func summary(for building: Building) -> Summary? {
        summary(kind: building.kind, recipeIndex: building.recipeIndex, input: building.inputBuffer, output: building.outputBuffer)
    }

    public static func pickerLine(for kind: BuildingKind, recipeIndex: Int = 0) -> String? {
        summary(kind: kind, recipeIndex: recipeIndex, input: Inventory(), output: Inventory())?.pickerLine
    }

    /// Exact missing inputs for the inspector, e.g. `Czeka na: Woda`.
    public static func missingInputLine(for building: Building) -> String? {
        let def = building.definition
        guard !def.recipes.isEmpty else { return nil }
        let recipe = def.recipes[min(max(0, building.recipeIndex), def.recipes.count - 1)]
        let missing = Good.allCases.compactMap { good -> String? in
            let needed = recipe.inputs[good] ?? 0
            guard needed > 0, building.inputBuffer.amount(of: good) < needed else { return nil }
            return "\(good.polishName) \(building.inputBuffer.amount(of: good))/\(needed)"
        }
        guard !missing.isEmpty else { return nil }
        return "Czeka na: \(missing.joined(separator: ", "))"
    }

    public static func summary(
        kind: BuildingKind,
        recipeIndex: Int,
        input: Inventory,
        output: Inventory
    ) -> Summary? {
        let def = Catalog.definition(for: kind)
        guard !def.recipes.isEmpty else { return nil }
        let recipe = def.recipes[min(max(0, recipeIndex), def.recipes.count - 1)]
        let produces = producesText(kind: kind, recipe: recipe)
        let needs = needsText(kind: kind, recipe: recipe, gather: def.gatherTerrain)
        let stock = stockText(recipe: recipe, input: input, output: output)
        let picker: String
        if recipe.inputs.isEmpty {
            picker = "Produkuje: \(produces) · \(needs)"
        } else {
            picker = "Produkuje: \(produces) · Wymaga: \(needs)"
        }
        return Summary(
            producesLine: "Produkuje: \(produces)",
            needsLine: recipe.inputs.isEmpty ? needs : "Potrzebuje: \(needs)",
            stockLine: stock,
            pickerLine: picker
        )
    }

    private static func producesText(kind: BuildingKind, recipe: Recipe) -> String {
        if kind == .forester {
            return "sadzonki drzew"
        }
        if recipe.producesDonkey {
            return "Osioł ×1"
        }
        let parts = Good.allCases.compactMap { good -> String? in
            let amount = recipe.outputs[good] ?? 0
            guard amount > 0 else { return nil }
            return "\(good.polishName) ×\(amount)"
        }
        return parts.isEmpty ? "—" : parts.joined(separator: ", ")
    }

    private static func needsText(kind: BuildingKind, recipe: Recipe, gather: [Terrain]) -> String {
        if !recipe.inputs.isEmpty {
            return Good.allCases.compactMap { good -> String? in
                let amount = recipe.inputs[good] ?? 0
                guard amount > 0 else { return nil }
                return "\(good.polishName) \(amount)"
            }.joined(separator: ", ")
        }
        switch kind {
        case .woodcutter:
            return "Zbiera kłody z drzew w lesie"
        case .hunter:
            return "Poluje w lesie"
        case .forester:
            return "Sadzi drzewa na równinie i w lesie"
        case .fisher:
            return "Łowi ryby przy brzegu"
        case .waterworks:
            return "Czerpie wodę z brzegu"
        case .quarry:
            return "Wydobywa kamień z gór i złóż"
        case .coalMine:
            return "Wydobywa węgiel ze złoża"
        case .ironMine:
            return "Wydobywa rudę żelaza ze złoża"
        case .goldMine:
            return "Wydobywa rudę złota ze złoża"
        case .wheatFarm:
            return "Uprawia pszenicę na polu"
        default:
            if gather.isEmpty {
                return "Bez surowców wejściowych"
            }
            return "Zbiera surowiec z mapy"
        }
    }

    private static func stockText(recipe: Recipe, input: Inventory, output: Inventory) -> String {
        var parts: [String] = []
        if recipe.inputs.isEmpty {
            let outputs = Good.allCases.compactMap { good -> String? in
                let held = output.amount(of: good)
                let produced = recipe.outputs[good] ?? 0
                guard produced > 0 || held > 0 else { return nil }
                return "\(good.polishName): \(held)"
            }
            if recipe.producesDonkey {
                parts.append("Gotowe: Osioł")
            } else if outputs.isEmpty {
                parts.append("Gotowe: —")
            } else {
                parts.append("Gotowe: \(outputs.joined(separator: ", "))")
            }
        } else {
            let inputs = Good.allCases.compactMap { good -> String? in
                guard (recipe.inputs[good] ?? 0) > 0 else { return nil }
                return "\(good.polishName): \(input.amount(of: good))"
            }
            let outputs = Good.allCases.compactMap { good -> String? in
                let held = output.amount(of: good)
                let produced = recipe.outputs[good] ?? 0
                guard produced > 0 || held > 0 else { return nil }
                return "\(good.polishName): \(held)"
            }
            parts.append(inputs.joined(separator: ", "))
            if recipe.producesDonkey {
                parts.append("Gotowe: Osioł")
            } else {
                parts.append("Gotowe: \(outputs.isEmpty ? "—" : outputs.joined(separator: ", "))")
            }
        }
        return "Na stanie w budynku: \(parts.joined(separator: " → "))"
    }
}
