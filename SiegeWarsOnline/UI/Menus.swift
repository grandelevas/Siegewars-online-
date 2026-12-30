import SwiftUI
import SiegeWarsCore
import UIKit

struct BuildMenuView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab = 0

    private let tabs: [(String, [BuildingKind])] = [
        ("Surowce", [.woodcutter, .forester, .hunter, .fisher, .quarry, .coalMine, .ironMine, .goldMine, .wheatFarm, .waterworks, .pigFarm, .donkeyFarm]),
        ("Przetwórstwo", [.sawmill, .mill, .bakery, .butcher, .ironSmelter, .goldSmelter, .mint, .weaponsmith, .armorer, .bowyer]),
        ("Wioska", [.granary, .smallHouse, .mediumHouse, .largeHouse]),
        ("Obrona", [.wall, .gate, .defenseTower]),
        ("Wojsko", [.barracks])
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(tabs.indices, id: \.self) { index in
                    Button {
                        selectedTab = index
                    } label: {
                        Text(tabs[index].0)
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(selectedTab == index ? MedievalTheme.woodDark : MedievalTheme.parchment)
                            .padding(.horizontal, 12)
                            .padding(.vertical, selectedTab == index ? 9 : 7)
                            .background(
                                UnevenRoundedRectangle(
                                    topLeadingRadius: 10,
                                    bottomLeadingRadius: 0,
                                    bottomTrailingRadius: 0,
                                    topTrailingRadius: 10,
                                    style: .continuous
                                )
                                .fill(selectedTab == index ? Color(red: 0.93, green: 0.84, blue: 0.62) : MedievalTheme.woodDark.opacity(0.82))
                            )
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
                Button("Zamknij") { dismiss() }
                    .font(.caption.bold())
                    .foregroundStyle(MedievalTheme.gold)
                    .padding(.bottom, 6)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .background(MedievalTheme.woodDark)

            ScrollView {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6),
                    spacing: 6
                ) {
                    ForEach(tabs[selectedTab].1, id: \.self) { kind in
                        buildingCard(kind)
                    }
                }
                .padding(10)
            }
            .background(Color(red: 0.93, green: 0.84, blue: 0.62))
        }
        .background(MedievalSheetBackground())
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
    }

    private func buildingCard(_ kind: BuildingKind) -> some View {
        let def = Catalog.definition(for: kind)
        let counts = BuildQueue.builtCount(of: kind, in: session.state)
        return Button {
            session.beginPlace(kind)
            dismiss()
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: MedievalArtCache.shared.uiImage(previewName(for: kind)))
                        .resizable()
                        .scaledToFit()
                        .frame(height: 36)
                    Text(countLabel(counts))
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(MedievalTheme.void)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(MedievalTheme.gold))
                }
                Text(def.polishName)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(MedievalTheme.woodDark)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("\(def.planksCost)/\(def.stoneCost)")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(MedievalTheme.wood)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.35))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(MedievalTheme.goldSoft.opacity(0.7), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(def.polishName), wybudowane \(counts.built), w budowie \(counts.constructing)")
    }

    private func countLabel(_ counts: (built: Int, constructing: Int)) -> String {
        if counts.constructing > 0 {
            return "×\(counts.built)+\(counts.constructing)"
        }
        return "×\(counts.built)"
    }

    private func previewName(for kind: BuildingKind) -> String {
        switch kind {
        case .wall: return "wall_15"
        case .gate: return "bld_gate_h"
        default: return "bld_\(kind.rawValue)_r0"
        }
    }
}

struct BuildQueueView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                let queue = session.engine.buildQueue()
                if queue.isEmpty {
                    Text("Kolejka budowy jest pusta.")
                        .foregroundStyle(MedievalTheme.woodDark)
                } else {
                    ForEach(Array(queue.enumerated()), id: \.element.id) { index, building in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("\(index + 1). \(building.kind.polishName)")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(MedievalTheme.woodDark)
                                Spacer()
                                Text(building.phase == .upgrading ? "Ulepszanie" : "Budowa")
                                    .font(.caption)
                                    .foregroundStyle(MedievalTheme.wood)
                            }
                            Text("Materiały: deski \(building.deliveredPlanks)/\(building.neededPlanks), kamień \(building.deliveredStone)/\(building.neededStone)  •  \(Int(building.progress * 100))%")
                                .font(.caption2)
                                .foregroundStyle(MedievalTheme.wood)
                            HStack(spacing: 8) {
                                Button("Góra") {
                                    _ = session.engine.raiseBuildPriority(buildingID: building.id)
                                    session.bump()
                                }
                                .disabled(index == 0)
                                Button("Dół") {
                                    _ = session.engine.lowerBuildPriority(buildingID: building.id)
                                    session.bump()
                                }
                                .disabled(index == queue.count - 1)
                                Button("Wysoki") {
                                    _ = session.engine.setHighBuildPriority(buildingID: building.id)
                                    session.bump()
                                }
                                Button("Na start") {
                                    _ = session.engine.jumpBuildToFront(buildingID: building.id)
                                    session.bump()
                                }
                                Button("Anuluj", role: .destructive) {
                                    session.engine.cancelConstruction(buildingID: building.id)
                                    session.bump()
                                }
                            }
                            .font(.caption.bold())
                            .foregroundStyle(MedievalTheme.gold)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(MedievalSheetBackground())
            .navigationTitle("Kolejka budowy")
            .toolbar { Button("Zamknij") { dismiss() }.foregroundStyle(MedievalTheme.gold) }
        }
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
    }
}

struct WarehouseView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    private let resourceGoods: [Good] = [
        .logs, .planks, .stone, .coal, .ironOre, .goldOre, .iron, .gold,
        .wheat, .flour, .bread, .water, .pig, .meat, .fish,
        .sword, .spear, .bow, .shield, .armor, .lightArmor, .arrows
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    sectionCard("Skarbiec / Surowce") {
                        LazyVGrid(columns: columns, spacing: 10) {
                            IconTile(icon: "icon_coins", title: "Pieniądze", count: session.state.treasury)
                            ForEach(resourceGoods, id: \.self) { good in
                                IconTile(icon: iconName(for: good), title: good.polishName, count: session.state.castleStorage.amount(of: good))
                            }
                        }
                    }

                    sectionCard("Transport / Stajnia") {
                        let donkeyCarriers = session.state.assignedDonkeyPersonIDs.count
                        let footCarriers = max(0, session.state.idleCivilians.count - donkeyCarriers)
                        let haul = footCarriers * Catalog.carrierCapacityFoot + donkeyCarriers * Catalog.carrierCapacityDonkey
                        LazyVGrid(columns: columns, spacing: 10) {
                            IconTile(icon: "icon_donkey", title: "Osły", count: session.state.donkeys)
                            IconTile(icon: "unit_donkey_0", title: "Przy pracy", count: donkeyCarriers)
                            IconTile(icon: "icon_carrier", title: "Tragarze", count: session.state.idleCivilians.count)
                            IconTile(icon: "icon_planks", title: "Udźwig", count: haul)
                        }
                    }

                    sectionCard("Wojsko") {
                        LazyVGrid(columns: columns, spacing: 10) {
                            Button {
                                if let scout = session.state.fieldUnits.first(where: { $0.kind == .scout }) {
                                    session.selectedFieldUnitID = scout.id
                                    session.selectedBuildingID = nil
                                    session.bump()
                                    dismiss()
                                }
                            } label: {
                                IconTile(icon: "unit_scout_0", title: "Zwiadowca", count: session.state.fieldUnits.filter { $0.kind == .scout }.count)
                            }
                            armyTile("Miecznik", session.state.soldiers.filter { $0.kind == .swordsman }.count, "unit_swordsman_0")
                            armyTile("Włócznik", session.state.soldiers.filter { $0.kind == .spearman }.count, "unit_spearman_0")
                            armyTile("Łucznik", session.state.soldiers.filter { $0.kind == .archer }.count, "unit_archer_0")
                        }
                        Button("Otwórz baraki") {
                            dismiss()
                            session.showBarracks = true
                        }
                        .font(.caption.bold())
                        .foregroundStyle(MedievalTheme.gold)
                        .padding(.top, 4)
                    }
                }
                .padding(14)
            }
            .background(MedievalSheetBackground())
            .navigationTitle("Zamek")
            .toolbar { Button("Zamknij") { dismiss() }.foregroundStyle(MedievalTheme.gold) }
        }
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
    }

    private func sectionCard<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(MedievalTheme.gold)
            content()
        }
        .padding(12)
        .medievalPanel(corner: 14)
    }

    private func armyTile(_ title: String, _ count: Int, _ icon: String) -> some View {
        Button {
            dismiss()
            session.showBarracks = true
        } label: {
            IconTile(icon: icon, title: title, count: count)
        }
    }

    private func iconName(for good: Good) -> String {
        switch good {
        case .logs: return "icon_logs"
        case .planks: return "icon_planks"
        case .stone: return "icon_stone"
        case .wheat: return "icon_wheat"
        case .flour: return "icon_flour"
        case .bread: return "icon_bread"
        case .water: return "icon_water"
        case .pig: return "icon_pig"
        case .meat: return "icon_meat"
        case .fish: return "icon_fish"
        case .coal: return "icon_coal"
        case .ironOre: return "icon_ironOre"
        case .goldOre: return "icon_goldOre"
        case .iron: return "icon_iron"
        case .gold: return "icon_gold"
        case .sword: return "icon_sword"
        case .spear: return "icon_spear"
        case .bow: return "icon_bow"
        case .shield: return "icon_shield"
        case .armor: return "icon_armor"
        case .lightArmor: return "icon_lightArmor"
        case .arrows: return "icon_arrows"
        case .coins: return "icon_coins"
        }
    }
}

struct IconTile: View {
    let icon: String
    let title: String
    let count: Int

    var body: some View {
        VStack(spacing: 6) {
            Image(uiImage: MedievalArtCache.shared.uiImage(icon))
                .resizable()
                .scaledToFit()
                .frame(width: 42, height: 42)
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(MedievalTheme.woodDark)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text("\(count)")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(MedievalTheme.gold)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.93, green: 0.84, blue: 0.62), Color(red: 0.82, green: 0.66, blue: 0.40)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(MedievalTheme.gold, lineWidth: 1.6)
                )
                .shadow(color: MedievalTheme.woodDark.opacity(0.28), radius: 3, y: 2)
        )
        .overlay(alignment: .top) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.18))
                .frame(height: 8)
                .padding(.horizontal, 8)
                .padding(.top, 4)
        }
    }
}

struct BarracksView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Limit wojskowy \(session.state.soldiers.count)/\(session.state.militaryCap)") {
                    ForEach(session.state.buildings.filter { $0.kind == .barracks && $0.isOperational }) { barracks in
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Baraki poz. \(barracks.level)")
                                .foregroundStyle(MedievalTheme.woodDark)
                            if let job = session.state.training.first(where: { $0.barracksID == barracks.id }) {
                                Text("Szkolenie \(job.unit.polishName): \(Int(job.remaining)) s")
                                    .font(.caption)
                                    .foregroundStyle(MedievalTheme.parchmentDim)
                            } else {
                                HStack {
                                    trainButton(.swordsman, barracks.id)
                                    trainButton(.spearman, barracks.id)
                                    trainButton(.archer, barracks.id)
                                }
                            }
                        }
                    }
                }
                Section("Wojsko") {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        IconTile(icon: "unit_scout_0", title: "Zwiadowca", count: session.state.fieldUnits.filter { $0.kind == .scout }.count)
                        IconTile(icon: "unit_swordsman_0", title: "Miecznik", count: session.state.soldiers.filter { $0.kind == .swordsman }.count)
                        IconTile(icon: "unit_spearman_0", title: "Włócznik", count: session.state.soldiers.filter { $0.kind == .spearman }.count)
                        IconTile(icon: "unit_archer_0", title: "Łucznik", count: session.state.soldiers.filter { $0.kind == .archer }.count)
                    }
                    .listRowBackground(Color.clear)
                    ForEach(session.state.soldiers) { soldier in
                        HStack {
                            Image(uiImage: MedievalArtCache.shared.uiImage("unit_\(soldier.kind.rawValue)_0"))
                                .resizable()
                                .frame(width: 22, height: 26)
                            Text(soldier.kind.polishName)
                                .foregroundStyle(MedievalTheme.woodDark)
                            Spacer()
                            Text("PD \(Int(soldier.experience))")
                                .foregroundStyle(MedievalTheme.parchmentDim)
                        }
                    }
                }
                Section("Obrona na własnej mapie") {
                    Text("Ustaw mury, bramy i wieże z menu Buduj. Żołnierzy możesz przypisać do wieży.")
                        .font(.caption)
                        .foregroundStyle(MedievalTheme.parchmentDim)
                    ForEach(session.state.soldiers) { soldier in
                        Menu("\(soldier.kind.polishName) #\(soldier.id)") {
                            Button("Brak przydziału") {
                                session.engine.assignDefender(soldierID: soldier.id, buildingID: nil)
                                session.bump()
                            }
                            ForEach(session.state.buildings.filter { $0.kind == .defenseTower || $0.kind == .wall }) { building in
                                Button(building.kind.polishName) {
                                    session.engine.assignDefender(soldierID: soldier.id, buildingID: building.id)
                                    session.bump()
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(MedievalSheetBackground())
            .navigationTitle("Baraki")
            .toolbar { Button("Zamknij") { dismiss() }.foregroundStyle(MedievalTheme.gold) }
        }
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
    }

    private func trainButton(_ unit: UnitKind, _ barracksID: Int) -> some View {
        Button(unit.polishName) {
            if let error = session.engine.startTraining(barracksID: barracksID, unit: unit) {
                session.alertText = error
            }
            session.bump()
        }
        .buttonStyle(.bordered)
        .tint(MedievalTheme.goldSoft)
    }
}

struct BuildingPanel: View {
    @EnvironmentObject var session: GameSession
    let building: Building

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(uiImage: MedievalArtCache.shared.uiImage(building.kind == .wall ? "wall_15" : building.kind == .gate ? "bld_gate_h" : "bld_\(building.kind.rawValue)_r0"))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 36, height: 36)
                Text("\(building.kind.polishName)  •  poz. \(building.level)")
                    .font(.headline)
                    .foregroundStyle(MedievalTheme.gold)
            }
            Text(statusText)
                .font(.caption)
                .foregroundStyle(MedievalTheme.parchment)
            HStack {
                if building.phase == .constructing || building.phase == .upgrading {
                    Button("Anuluj") {
                        session.engine.cancelConstruction(buildingID: building.id)
                        session.bump()
                    }
                }
                if building.phase == .active && building.level < building.definition.maxLevel {
                    Button("Ulepsz") {
                        _ = session.engine.upgrade(buildingID: building.id)
                        session.bump()
                    }
                }
                if building.phase == .active && building.kind != .castle {
                    Button("Wyburz") {
                        _ = session.engine.demolish(buildingID: building.id)
                        session.bump()
                    }
                }
                if building.phase == .constructing || building.phase == .upgrading {
                    Button("Kolejka") { session.showBuildQueue = true }
                }
                if building.kind == .forester && building.phase == .active {
                    Button("Wyznacz obszar sadzenia") {
                        session.beginPlantingDesignation()
                    }
                }
                if building.definition.recipes.count > 1 {
                    ForEach(building.definition.recipes.indices, id: \.self) { index in
                        Button("Receptura \(index + 1)") {
                            session.engine.setRecipe(buildingID: building.id, index: index)
                            session.bump()
                        }
                    }
                }
            }
            .font(.caption.bold())
            .foregroundStyle(MedievalTheme.gold)
        }
        .padding()
        .medievalPanel()
    }

    private var statusText: String {
        switch building.phase {
        case .constructing, .upgrading:
            return "Materiały: deski \(building.deliveredPlanks)/\(building.neededPlanks), kamień \(building.deliveredStone)/\(building.neededStone). Postęp \(Int(building.progress * 100))%."
        case .demolishing:
            return "Wyburzanie \(Int(building.progress * 100))%."
        case .active:
            return "Pracownicy \(building.workerIDs.count). Bufor \(building.inputBuffer.total)/\(building.outputBuffer.total)."
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Button("Zapisz teraz") { session.save() }
                Button("Nowa gra", role: .destructive) { session.newGame() }
                Button("Sterowanie prototypu") { session.showPrototype = true }
            }
            .scrollContentBackground(.hidden)
            .background(MedievalSheetBackground())
            .navigationTitle("Ustawienia")
            .toolbar { Button("Zamknij") { dismiss() }.foregroundStyle(MedievalTheme.gold) }
            .sheet(isPresented: $session.showPrototype) { PrototypeControlsView() }
        }
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
    }
}

struct PrototypeControlsView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Prędkość symulacji") {
                    Picker("Mnożnik", selection: Binding(
                        get: { session.state.simulationSpeed },
                        set: { session.engine.setSimulationSpeed($0); session.bump() }
                    )) {
                        Text("1×").tag(1.0)
                        Text("10×").tag(10.0)
                        Text("60×").tag(60.0)
                    }
                    .pickerStyle(.segmented)
                }
                Section("Skok offline") {
                    Button("+1 h") {
                        session.engine.skipOffline(hours: 1)
                        session.bump()
                    }
                    Button("+24 h") {
                        session.engine.skipOffline(hours: 24)
                        session.bump()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(MedievalSheetBackground())
            .navigationTitle("Prototyp")
            .toolbar { Button("Zamknij") { dismiss() }.foregroundStyle(MedievalTheme.gold) }
        }
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
    }
}
