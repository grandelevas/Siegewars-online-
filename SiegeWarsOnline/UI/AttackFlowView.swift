import SwiftUI
import SiegeWarsCore

struct AttackFlowView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss
    @State private var searching = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Dobieranie przeciwnika")
                    .font(.title2.bold())
                Text("Prototyp korzysta z lokalnego zamku piaskownicy przez OnlineMatchmakingService. Prawdziwy serwer można podłączyć później.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let opponent = session.state.pendingOpponent {
                    Text(opponent.name)
                    Text("Budynki: \(opponent.buildings.count)  •  Obrońcy: \(opponent.defenders.count)")
                    Button("Zwiad") {
                        session.engine.beginScout()
                        session.bump()
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Bitwa bez zwiadu") {
                        session.engine.beginBattle()
                        session.bump()
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button(searching ? "Szukanie…" : "Atakuj") {
                        searching = true
                        Task {
                            do {
                                _ = try await session.engine.findOpponent()
                                session.bump()
                            } catch {
                                session.alertText = "Nie znaleziono przeciwnika."
                            }
                            searching = false
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(searching || session.state.soldiers.isEmpty)
                    if session.state.soldiers.isEmpty {
                        Text("Najpierw wyszkol żołnierzy.")
                            .foregroundStyle(.orange)
                    }
                }
                if let result = session.state.lastBattleResult {
                    Divider()
                    Text("Ostatnia bitwa: \(Int(result.destructionPercent))% zniszczenia")
                    Text("Elementy rankingowe: \(result.attackerElements)")
                    Text("Łup: \(result.loot.total) towarów, \(result.lootCoins) pieniędzy")
                    Text("PD \(result.attackerXP)  •  SP \(result.awardedSP)")
                }
                Spacer()
            }
            .padding()
            .navigationTitle("Atakuj")
            .toolbar { Button("Zamknij") { dismiss() } }
        }
        .preferredColorScheme(.dark)
    }
}

struct ScoutScreen: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        VStack(spacing: 12) {
            Text("Zwiad")
                .font(.title.bold())
            Text("Przesuwaj zwiadowcę. Po powrocie otrzymasz częściowy raport.")
                .font(.subheadline)
            HStack {
                Button("←") { move(-2, 0) }
                Button("↑") { move(0, 2) }
                Button("↓") { move(0, -2) }
                Button("→") { move(2, 0) }
            }
            .buttonStyle(.bordered)
            if let scout = session.engine.scout {
                Text("Pozycja \(Int(scout.x)), \(Int(scout.y))  •  Widziane budynki: \(scout.revealed.count)")
            }
            Button("Wróć z raportem") {
                session.engine.finishScout()
                session.bump()
            }
            .buttonStyle(.borderedProminent)
            if let report = session.state.lastScoutReport {
                ForEach(report.notes, id: \.self) { note in
                    Text(note).font(.caption)
                }
            }
            Spacer()
        }
        .padding()
        .foregroundStyle(.white)
        .background(Color(red: 0.08, green: 0.07, blue: 0.06))
    }

    private func move(_ dx: Double, _ dy: Double) {
        guard var scout = session.engine.scout else { return }
        ScoutEngine.move(state: &scout, dx: dx, dy: dy)
        session.engine.scout = scout
        session.bump()
    }
}

struct BattleScreen: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        ZStack(alignment: .top) {
            BattleCanvasView().ignoresSafeArea()
            VStack {
                HStack {
                    Text("Bitwa")
                        .font(.headline)
                    Spacer()
                    if let battle = session.engine.battle {
                        Text("Zniszczenie \(Int(BattleEngine.destructionPercent(battle)))%")
                    }
                }
                .padding()
                .background(Color.black.opacity(0.65))
                Spacer()
                deployBar
            }
            .foregroundStyle(.white)
        }
    }

    private var deployBar: some View {
        VStack(spacing: 8) {
            Text("Wystaw jednostki w niebieskiej strefie, potem zaznacz i wskaż cel.")
                .font(.caption)
            HStack {
                deployButton(.swordsman)
                deployButton(.spearman)
                deployButton(.archer)
                Button("Zakończ") {
                    _ = session.engine.forceFinishBattle()
                    session.bump()
                }
            }
        }
        .padding()
        .background(Color.black.opacity(0.7))
    }

    private func deployButton(_ kind: UnitKind) -> some View {
        let left = session.engine.battle?.remainingArmy.filter { $0 == kind }.count ?? 0
        return Button("\(kind.polishName) (\(left))") {
            let y = session.engine.battle?.deployZoneMinY ?? 80
            _ = session.engine.deploy(kind: kind, at: GridPoint(20 + left, y + 1))
            session.bump()
        }
        .buttonStyle(.bordered)
        .disabled(left == 0)
    }
}
