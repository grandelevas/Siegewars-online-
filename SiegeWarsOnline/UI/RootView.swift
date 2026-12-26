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
                    .clashText()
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
                } else if session.layoutEditMode {
                    LayoutEditBar()
                } else if session.placingKind != nil {
                    PlacementBar()
                }
                Spacer()
                if let id = session.selectedBuildingID, let building = session.state.building(id: id), !session.layoutEditMode {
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
                if state.phase != .mapSelect {
                    Button(session.layoutEditMode ? "Gotowe" : "Układ") {
                        session.toggleLayoutEdit()
                    }
                    .font(.caption.bold())
                    .foregroundStyle(session.layoutEditMode ? MedievalTheme.void : MedievalTheme.gold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(session.layoutEditMode ? MedievalTheme.gold : MedievalTheme.woodDark.opacity(0.55))
                    )
                    .accessibilityLabel(session.layoutEditMode ? "Zakończ edycję układu" : "Edytuj układ wioski")
                }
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
            .clashText()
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
                Text(title).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                Text("\(value)").font(.caption2.bold()).foregroundStyle(.white)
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
                .clashText()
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
                .clashText()
            Spacer()
            Button("Obróć 90°") { session.rotatePlacement() }
                .font(.caption.bold())
                .foregroundStyle(MedievalTheme.gold)
        }
        .padding(10)
        .medievalPanel(corner: 10)
    }
}

struct LayoutEditBar: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(hint)
                .font(.caption.bold())
                .clashText()
            HStack(spacing: 10) {
                if session.relocatingBuildingID != nil {
                    Button("Obróć 90°") { session.rotatePlacement() }
                    Button("Postaw") { session.confirmRelocation() }
                    Button("Anuluj") { session.cancelRelocation() }
                }
                Spacer()
                Button("Zakończ edycję") { session.toggleLayoutEdit() }
            }
            .font(.caption.bold())
            .foregroundStyle(MedievalTheme.gold)
        }
        .padding(10)
        .medievalPanel(corner: 10)
    }

    private var hint: String {
        if let building = session.relocatingBuilding {
            return "Przesuń: \(building.kind.polishName). Wskaż albo przeciągnij nowe miejsce."
        }
        return "Wybierz zamek, budynek albo mur, potem wskaż nowe miejsce."
    }
}

struct BottomBar: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        HStack(spacing: 6) {
            barButton("Buduj", tint: MedievalTheme.moss) { session.showBuildMenu = true }
            barButton(session.layoutEditMode ? "Gotowe" : "Układ", tint: MedievalTheme.goldSoft) { session.toggleLayoutEdit() }
            barButton("Magazyn", tint: MedievalTheme.goldSoft) { session.showWarehouse = true }
            barButton("Baraki", tint: MedievalTheme.royal) { session.showBarracks = true }
            barButton("Atakuj", tint: MedievalTheme.crimson) { session.showAttack = true }
            barButton("Opcje", tint: MedievalTheme.wood) { session.showSettings = true }
        }
        .padding(.bottom, 10)
        .disabled(session.state.phase == .mapSelect)
    }

    private func barButton(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title) }
            .buttonStyle(MedievalBarButtonStyle(tint: tint))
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
                    .clashText()
                HStack {
                    if session.placingKind != nil || session.relocatingBuildingID != nil {
                        Button("Obróć 90°") { session.rotatePlacement() }
                            .foregroundStyle(MedievalTheme.gold)
                    }
                    if session.state.phase != .mapSelect {
                        Button(session.layoutEditMode ? "Zakończ edycję" : "Układ") {
                            session.toggleLayoutEdit()
                        }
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
