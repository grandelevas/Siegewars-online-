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
                Text("Wybierz bazę testową AI albo trenuj na kopii własnej wioski. Trening nie zmienia prawdziwego zamku.")
                    .font(.subheadline)
                    .foregroundStyle(MedievalTheme.parchmentDim)
                if let opponent = session.state.pendingOpponent {
                    Text(opponent.name)
                        .foregroundStyle(MedievalTheme.parchment)
                    Text("Budynki: \(opponent.buildings.count)  •  Obrońcy: \(opponent.defenders.count)")
                        .foregroundStyle(MedievalTheme.parchmentDim)
                    if session.state.scoutIntel[ScoutIntel.key(for: opponent)] != nil {
                        Text("Zwiad zapisany: odkryte budynki pojawią się w bitwie jako zbadana mgła.")
                            .font(.caption)
                            .foregroundStyle(MedievalTheme.parchmentDim)
                    }
                    HStack(spacing: 10) {
                        MedievalTileButton(title: "Zwiad", systemImage: "binoculars", tint: MedievalTheme.royal, fillsWidth: true) {
                            session.engine.beginScout()
                            session.bump()
                            dismiss()
                        }
                        MedievalTileButton(
                            title: opponent.isTraining ? "Atak" : "Bitwa",
                            systemImage: "flag.fill",
                            tint: MedievalTheme.crimson,
                            enabled: !session.state.soldiers.isEmpty,
                            fillsWidth: true
                        ) {
                            session.engine.beginBattle()
                            session.bump()
                            dismiss()
                        }
                    }
                    MedievalTileButton(title: "Inny cel", systemImage: "arrow.uturn.backward", tint: MedievalTheme.wood, compact: true) {
                        session.engine.clearPendingOpponent()
                        session.bump()
                    }
                } else {
                    MedievalTileButton(
                        title: searching ? "Szukanie…" : "Baza AI",
                        systemImage: "flag.fill",
                        tint: MedievalTheme.crimson,
                        enabled: !(searching || session.state.soldiers.isEmpty),
                        fillsWidth: true
                    ) {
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
                    MedievalTileButton(
                        title: "Trening — Własna baza",
                        systemImage: "house.fill",
                        tint: MedievalTheme.royal,
                        enabled: session.state.castle != nil,
                        fillsWidth: true
                    ) {
                        _ = session.engine.prepareTrainingOpponent()
                        session.bump()
                    }
                    if session.state.soldiers.isEmpty {
                        Text("Zwiad własnej bazy działa bez wojska. Do ataku najpierw wyszkol żołnierzy.")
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
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    MedievalTileButton(title: "Zamknij", systemImage: "xmark", tint: MedievalTheme.wood, compact: true) {
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
    }
}

struct ScoutScreen: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        ZStack {
            Scout3DCanvasView()
                .ignoresSafeArea()
            VStack {
                HStack(alignment: .top) {
                    scoutHUD
                    Spacer()
                }
                Spacer()
                HStack(alignment: .bottom) {
                    VirtualThumbstick { stick in
                        session.scoutStickX = Double(stick.width)
                        session.scoutStickY = Double(stick.height)
                    }
                    .padding(.leading, 18)
                    .padding(.bottom, 16)
                    Spacer()
                    actionCluster
                        .padding(.trailing, 16)
                        .padding(.bottom, 16)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            MinimapView(session: session, mode: .scout, side: 92)
                .padding(.trailing, 10)
                .padding(.top, 8)
        }
        .onDisappear {
            session.scoutStickX = 0
            session.scoutStickY = 0
        }
    }

    private var scoutHUD: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Zwiad")
                    .font(.headline)
                    .foregroundStyle(MedievalTheme.gold)
                if let scout = session.engine.scout {
                    Text("Widziane budynki: \(scout.revealed.count)  •  Mgła: \(scout.fog.exploredCount)/\(max(scout.fog.cells.count, 1))")
                        .font(.caption)
                        .foregroundStyle(MedievalTheme.parchment)
                    if scout.hiddenInForest {
                        Text("Ukrycie w lesie")
                            .font(.caption2)
                            .foregroundStyle(MedievalTheme.parchmentDim)
                    }
                    if scout.caught {
                        Text("Zwiadowca schwytany")
                            .font(.caption.bold())
                            .foregroundStyle(MedievalTheme.crimson)
                    }
                }
            }
            .padding(10)
            .medievalPanel(corner: 10)
            Spacer()
        }
        .padding(.leading, 12)
        .padding(.top, 6)
    }

    private var actionCluster: some View {
        let scout = session.engine.scout
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                WildRiftActionButton(
                    title: scout?.stealth == true ? "Wstań" : "Skradanie",
                    systemImage: scout?.stealth == true ? "eye" : "eye.slash",
                    tint: MedievalTheme.royal
                ) {
                    session.engine.toggleScoutStealth()
                    session.bump()
                }
                WildRiftActionButton(
                    title: "Zwiad",
                    systemImage: "binoculars",
                    tint: MedievalTheme.goldSoft,
                    enabled: (scout?.reconCooldown ?? 1) <= 0 && scout?.caught != true
                ) {
                    session.engine.reconScout()
                    session.bump()
                }
            }
            HStack(spacing: 10) {
                WildRiftActionButton(
                    title: "Sprint",
                    systemImage: "hare",
                    tint: MedievalTheme.moss,
                    enabled: (scout?.dashCooldown ?? 1) <= 0 && scout?.stealth != true && scout?.caught != true
                ) {
                    session.engine.dashScout()
                    session.bump()
                }
                WildRiftActionButton(
                    title: "Powrót",
                    systemImage: "flag.checkered",
                    tint: MedievalTheme.crimson
                ) {
                    session.engine.finishScout()
                    session.bump()
                }
            }
        }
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
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .medievalPanel(corner: 10)
                Spacer()
                deployBar
            }
            .padding(.horizontal, 8)
            .padding(.top, 2)
            .padding(.bottom, 1)
        }
        .overlay(alignment: .topTrailing) {
            MinimapView(session: session, mode: .battle, side: 92)
                .padding(.trailing, 10)
                .padding(.top, 46)
        }
    }

    private var deployBar: some View {
        VStack(spacing: 8) {
            Text("Wystaw jednostki w niebieskiej strefie, potem zaznacz i wskaż cel.")
                .font(.caption)
                .foregroundStyle(MedievalTheme.parchment)
            HStack(spacing: 8) {
                deployButton(.swordsman, icon: "shield.fill")
                deployButton(.spearman, icon: "arrow.up.forward")
                deployButton(.archer, icon: "scope")
                MedievalTileButton(title: "Zakończ", systemImage: "flag.checkered", tint: MedievalTheme.crimson, compact: true, fillsWidth: true) {
                    _ = session.engine.forceFinishBattle()
                    session.bump()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .medievalPanel(corner: 10)
    }

    private func deployButton(_ kind: UnitKind, icon: String) -> some View {
        let left = session.engine.battle?.remainingArmy.filter { $0 == kind }.count ?? 0
        return MedievalTileButton(
            title: "\(kind.polishName) (\(left))",
            systemImage: icon,
            tint: MedievalTheme.royal,
            enabled: left > 0,
            compact: true,
            fillsWidth: true
        ) {
            let y = session.engine.battle?.deployZoneMinY ?? 80
            _ = session.engine.deploy(kind: kind, at: GridPoint(20 + left, y + 1))
            session.bump()
        }
    }
}
