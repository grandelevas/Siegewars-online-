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
                    .foregroundStyle(MedievalTheme.gold)
                Text("Prototyp korzysta z lokalnego zamku piaskownicy przez OnlineMatchmakingService. Prawdziwy serwer można podłączyć później.")
                    .font(.subheadline)
                    .foregroundStyle(MedievalTheme.parchmentDim)
                if let opponent = session.state.pendingOpponent {
                    Text(opponent.name)
                        .foregroundStyle(MedievalTheme.parchment)
                    Text("Budynki: \(opponent.buildings.count)  •  Obrońcy: \(opponent.defenders.count)")
                        .foregroundStyle(MedievalTheme.parchmentDim)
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
                            .foregroundStyle(MedievalTheme.crimson)
                    }
                }
                if let result = session.state.lastBattleResult {
                    Divider().overlay(MedievalTheme.goldSoft)
                    Text("Ostatnia bitwa: \(Int(result.destructionPercent))% zniszczenia")
                    Text("Elementy rankingowe: \(result.attackerElements)")
                    Text("Łup: \(result.loot.total) towarów, \(result.lootCoins) pieniędzy")
                    Text("PD \(result.attackerXP)  •  SP \(result.awardedSP)")
                }
                Spacer()
            }
            .padding()
            .foregroundStyle(MedievalTheme.woodDark)
            .background(MedievalSheetBackground())
            .navigationTitle("Atakuj")
            .toolbar { Button("Zamknij") { dismiss() }.foregroundStyle(MedievalTheme.gold) }
        }
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
    }
}

struct ScoutScreen: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        VStack(spacing: 12) {
            Text("Zwiad")
                .font(.title.bold())
                .foregroundStyle(MedievalTheme.gold)
            Text("Przesuwaj zwiadowcę. Po powrocie otrzymasz częściowy raport.")
                .font(.subheadline)
                .clashText()
            HStack {
                Button("←") { move(-2, 0) }
                Button("↑") { move(0, 2) }
                Button("↓") { move(0, -2) }
                Button("→") { move(2, 0) }
            }
            .buttonStyle(.bordered)
            .tint(MedievalTheme.gold)
            Button(session.engine.scout?.stealth == true ? "Wstań" : "Skradanie") {
                guard var scout = session.engine.scout else { return }
                ScoutEngine.toggleStealth(state: &scout)
                session.engine.scout = scout
                session.bump()
            }
            .buttonStyle(.borderedProminent)
            .tint(MedievalTheme.royal)
            if let scout = session.engine.scout {
                Text("Pozycja \(Int(scout.x)), \(Int(scout.y))  •  Widziane budynki: \(scout.revealed.count)")
                    .foregroundStyle(MedievalTheme.parchment)
                if scout.hiddenInForest {
                    Text("Ukrycie w lesie — wróg zobaczy zwiadowcę tylko z bliska.")
                        .font(.caption)
                        .foregroundStyle(MedievalTheme.parchmentDim)
                }
            }
            Button("Wróć z raportem") {
                session.engine.finishScout()
                session.bump()
            }
            .buttonStyle(.borderedProminent)
            .tint(MedievalTheme.goldSoft)
            if let report = session.state.lastScoutReport {
                ForEach(report.notes, id: \.self) { note in
                    Text(note).font(.caption).foregroundStyle(MedievalTheme.parchmentDim)
                }
            }
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MedievalTheme.void)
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
            Battle3DCanvasView().ignoresSafeArea()
            VStack(spacing: 6) {
                HStack {
                    Text("Bitwa")
                        .font(.headline)
                        .foregroundStyle(MedievalTheme.gold)
                    Spacer()
                    if let battle = session.engine.battle {
                        Text("Zniszczenie \(Int(BattleEngine.destructionPercent(battle)))%")
                            .foregroundStyle(MedievalTheme.parchment)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .medievalPanel(corner: 10)
                Spacer()
                deployBar
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 2)
        }
    }

    private var deployBar: some View {
        VStack(spacing: 8) {
            Text("Wystaw jednostki w niebieskiej strefie, potem zaznacz i wskaż cel.")
                .font(.caption)
                .foregroundStyle(MedievalTheme.parchment)
            HStack {
                deployButton(.swordsman)
                deployButton(.spearman)
                deployButton(.archer)
                Button("Zakończ") {
                    _ = session.engine.forceFinishBattle()
                    session.bump()
                }
                .buttonStyle(MedievalBarButtonStyle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .medievalPanel(corner: 10)
    }

    private func deployButton(_ kind: UnitKind) -> some View {
        let left = session.engine.battle?.remainingArmy.filter { $0 == kind }.count ?? 0
        return Button("\(kind.polishName) (\(left))") {
            let y = session.engine.battle?.deployZoneMinY ?? 80
            _ = session.engine.deploy(kind: kind, at: GridPoint(20 + left, y + 1))
            session.bump()
        }
        .buttonStyle(MedievalBarButtonStyle())
        .disabled(left == 0)
    }
}
