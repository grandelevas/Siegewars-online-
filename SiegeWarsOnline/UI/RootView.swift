import SwiftUI
import SiegeWarsCore
import UIKit

struct RootView: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        ZStack {
            MedievalTheme.void.ignoresSafeArea()
            if session.state.phase == .battling {
                BattleScreen()
            } else if session.state.phase == .scouting {
                ScoutScreen()
            } else {
                PlayScreen()
            }
            if session.isCatchingUp {
                Color.black.opacity(0.55).ignoresSafeArea()
                Text("Nadrabianie offline…")
                    .foregroundStyle(MedievalTheme.parchment)
                    .padding()
                    .medievalPanel()
            }
        }
        .alert("SiegeWars", isPresented: Binding(get: { session.alertText != nil }, set: { if !$0 { session.alertText = nil } })) {
            Button("OK", role: .cancel) { session.alertText = nil }
        } message: {
            Text(session.alertText ?? "")
        }
    }
}

struct PlayScreen: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        ZStack(alignment: .top) {
            MapCanvasView()
                .ignoresSafeArea()
            VStack(spacing: 8) {
                HUDBar()
                if session.state.phase == .mapSelect {
                    MapSelectBar()
                } else if session.placingKind != nil {
                    PlacementBar()
                }
                Spacer()
                if let id = session.selectedBuildingID, let building = session.state.building(id: id) {
                    BuildingPanel(building: building)
                }
                BottomBar()
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            if !session.state.tutorial.dismissed {
                TutorialOverlay()
            }
        }
        .sheet(isPresented: $session.showBuildMenu) { BuildMenuView() }
        .sheet(isPresented: $session.showWarehouse) { WarehouseView() }
        .sheet(isPresented: $session.showBarracks) { BarracksView() }
        .sheet(isPresented: $session.showSettings) { SettingsView() }
        .sheet(isPresented: $session.showAttack) { AttackFlowView() }
    }
}

struct HUDBar: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        let state = session.state
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("SiegeWars Online")
                    .font(.headline)
                    .foregroundStyle(MedievalTheme.gold)
                Spacer()
                RankingEmblemView(ranking: state.progress.ranking)
            }
            HStack(spacing: 8) {
                chip("Deski", state.castleStorage.amount(of: .planks), icon: "icon_planks")
                chip("Kamień", state.castleStorage.amount(of: .stone), icon: "icon_stone")
                chip("Chleb", state.castleStorage.amount(of: .bread), icon: "icon_bread")
                chip("Mięso", state.castleStorage.amount(of: .meat), icon: "icon_meat")
                chip("Ryby", state.castleStorage.amount(of: .fish), icon: "icon_fish")
            }
            HStack {
                Text("Ludzie \(state.people.count)/\(max(state.civilianCap, state.people.count))")
                Text("Wojsko \(state.soldiers.count)/\(state.militaryCap)")
                Text("Sakiewka \(state.treasury)")
                Spacer()
                Text("Poz. \(state.progress.level)  SP \(state.progress.sp)")
            }
            .font(.caption2)
            .foregroundStyle(MedievalTheme.parchment.opacity(0.92))
        }
        .padding(10)
        .medievalPanel()
    }

    private func chip(_ title: String, _ value: Int, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(uiImage: MedievalArtCache.shared.uiImage(icon))
                .resizable()
                .frame(width: 16, height: 16)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 9)).foregroundStyle(MedievalTheme.parchmentDim)
                Text("\(value)").font(.caption2.bold()).foregroundStyle(MedievalTheme.parchment)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MapSelectBar: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        HStack {
            Button("Losuj mapę") { session.reroll() }
                .font(.caption.bold())
                .foregroundStyle(MedievalTheme.gold)
            Spacer()
            Text("Wskaż miejsce zamku 6×6")
                .font(.caption)
                .foregroundStyle(MedievalTheme.parchment)
        }
        .padding(10)
        .medievalPanel(corner: 10)
    }
}

struct PlacementBar: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        HStack {
            Text(session.placingKind?.polishName ?? "Budowa")
                .font(.caption.bold())
                .foregroundStyle(MedievalTheme.parchment)
            Spacer()
            Button("Obróć 90°") { session.rotatePlacement() }
                .font(.caption.bold())
                .foregroundStyle(MedievalTheme.gold)
        }
        .padding(10)
        .medievalPanel(corner: 10)
    }
}

struct BottomBar: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        HStack(spacing: 6) {
            barButton("Buduj") { session.showBuildMenu = true }
            barButton("Magazyn") { session.showWarehouse = true }
            barButton("Baraki") { session.showBarracks = true }
            barButton("Atakuj") { session.showAttack = true }
            barButton("Opcje") { session.showSettings = true }
        }
        .padding(.bottom, 10)
        .disabled(session.state.phase == .mapSelect)
    }

    private func barButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title) }
            .buttonStyle(MedievalBarButtonStyle())
    }
}

struct TutorialOverlay: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 8) {
                Text(session.state.tutorial.step.polishTitle)
                    .font(.headline)
                    .foregroundStyle(MedievalTheme.gold)
                Text(session.state.tutorial.step.polishBody)
                    .font(.subheadline)
                    .foregroundStyle(MedievalTheme.parchment)
                HStack {
                    if session.placingKind != nil {
                        Button("Obróć 90°") { session.rotatePlacement() }
                            .foregroundStyle(MedievalTheme.gold)
                    }
                    Spacer()
                    Button("Pomiń samouczek") {
                        session.engine.dismissTutorial()
                        session.bump()
                    }
                    .foregroundStyle(MedievalTheme.parchmentDim)
                }
                .font(.caption.bold())
            }
            .padding()
            .medievalPanel(corner: 14)
            .padding(.bottom, 78)
            .padding(.horizontal, 12)
        }
        .allowsHitTesting(true)
    }
}

struct RankingEmblemView: View {
    let ranking: RankingState

    var body: some View {
        HStack(spacing: 3) {
            Text(ranking.currentElements >= 1 ? "⚔" : "·")
            Text(ranking.currentElements >= 2 ? "❧" : "·")
            Text(ranking.currentElements >= 3 ? "❧" : "·")
            Text("\(ranking.completedEmblems)")
                .font(.caption2.bold())
        }
        .foregroundStyle(MedievalTheme.gold)
        .accessibilityLabel("Ranking: miecz i dwa wieńce, \(ranking.completedEmblems) znaków")
    }
}
