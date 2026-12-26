import SwiftUI
import SiegeWarsCore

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
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(def.polishName).foregroundStyle(.white)
                                        Text("\(def.footprint.width)×\(def.footprint.height)  •  \(def.planksCost) desek, \(def.stoneCost) kamienia")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.10, green: 0.08, blue: 0.07))
            .navigationTitle("Budowa")
            .toolbar { Button("Zamknij") { dismiss() } }
        }
        .preferredColorScheme(.dark)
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
                            Spacer()
                            Text("\(session.state.castleStorage.amount(of: good))")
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
            .navigationTitle("Spichlerz i zamek")
            .toolbar { Button("Zamknij") { dismiss() } }
        }
        .preferredColorScheme(.dark)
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
                            if let job = session.state.training.first(where: { $0.barracksID == barracks.id }) {
                                Text("Szkolenie \(job.unit.polishName): \(Int(job.remaining)) s")
                                    .font(.caption)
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
                            Text(soldier.kind.polishName)
                            Spacer()
                            Text("PD \(Int(soldier.experience))")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Obrona na własnej mapie") {
                    Text("Ustaw mury, bramy i wieże z menu Buduj. Żołnierzy możesz przypisać do wieży.")
                        .font(.caption)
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
            .navigationTitle("Baraki")
            .toolbar { Button("Zamknij") { dismiss() } }
        }
        .preferredColorScheme(.dark)
    }

    private func trainButton(_ unit: UnitKind, _ barracksID: Int) -> some View {
        Button(unit.polishName) {
            if let error = session.engine.startTraining(barracksID: barracksID, unit: unit) {
                session.alertText = error
            }
            session.bump()
        }
        .buttonStyle(.bordered)
    }
}

struct BuildingPanel: View {
    @EnvironmentObject var session: GameSession
    let building: Building

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(building.kind.polishName)  •  poz. \(building.level)")
                .font(.headline)
            Text(statusText)
                .font(.caption)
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
        }
        .padding()
        .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 14))
        .foregroundStyle(.white)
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
            .navigationTitle("Ustawienia")
            .toolbar { Button("Zamknij") { dismiss() } }
            .sheet(isPresented: $session.showPrototype) { PrototypeControlsView() }
        }
        .preferredColorScheme(.dark)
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
            .navigationTitle("Prototyp")
            .toolbar { Button("Zamknij") { dismiss() } }
        }
        .preferredColorScheme(.dark)
    }
}
