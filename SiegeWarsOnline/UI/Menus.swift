import SwiftUI
import SiegeWarsCore
import UIKit

struct BuildMenuView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss

    private let groups: [(String, [BuildingKind])] = [
        ("Gospodarka", [.granary, .smallHouse, .mediumHouse, .largeHouse, .barracks, .forester, .woodcutter, .sawmill, .hunter, .quarry]),
        ("Kopalnie i żywność", [.coalMine, .ironMine, .goldMine, .wheatFarm, .mill, .bakery, .waterworks, .pigFarm, .butcher, .fisher]),
        ("Rzemiosło", [.ironSmelter, .goldSmelter, .mint, .weaponsmith, .armorer, .bowyer, .donkeyFarm]),
        ("Obrona", [.wall, .gate, .defenseTower])
    ]

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups, id: \.0) { group in
                    Section(group.0) {
                        ForEach(group.1, id: \.self) { kind in
                            let def = Catalog.definition(for: kind)
                            Button {
                                session.beginPlace(kind)
                                dismiss()
                            } label: {
                                HStack(spacing: 10) {
                                    Image(uiImage: MedievalArtCache.shared.uiImage(previewName(for: kind)))
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 42, height: 42)
                                    VStack(alignment: .leading) {
                                        Text(def.polishName).foregroundStyle(MedievalTheme.woodDark)
                                        Text("\(def.footprint.width)×\(def.footprint.height)  •  \(def.planksCost) desek, \(def.stoneCost) kamienia")
                                            .font(.caption)
                                            .foregroundStyle(MedievalTheme.wood)
                                    }
                                    Spacer()
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(MedievalSheetBackground())
            .navigationTitle("Budowa")
            .toolbar { Button("Zamknij") { dismiss() }.foregroundStyle(MedievalTheme.gold) }
        }
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
    }

    private func previewName(for kind: BuildingKind) -> String {
        switch kind {
        case .wall: return "wall_15"
        case .gate: return "bld_gate_h"
        default: return "bld_\(kind.rawValue)_r0"
        }
    }
}

struct WarehouseView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Pojemność \(session.state.castleStorage.total)/\(session.state.warehouseCapacity)") {
                    ForEach(Good.warehouseGoods, id: \.self) { good in
                        HStack {
                            Text(good.polishName)
                                .foregroundStyle(MedievalTheme.woodDark)
                            Spacer()
                            Text("\(session.state.castleStorage.amount(of: good))")
                                .foregroundStyle(MedievalTheme.gold)
                        }
                    }
                }
                Section("Skarbiec") {
                    HStack {
                        Text("Pieniądze")
                        Spacer()
                        Text("\(session.state.treasury)")
                    }
                    HStack {
                        Text("Osły")
                        Spacer()
                        Text("\(session.state.donkeys)")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(MedievalSheetBackground())
            .navigationTitle("Spichlerz i zamek")
            .toolbar { Button("Zamknij") { dismiss() }.foregroundStyle(MedievalTheme.gold) }
        }
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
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
                Section("Armia") {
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
                Button("Przesuń") {
                    session.beginRelocate(building.id)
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
