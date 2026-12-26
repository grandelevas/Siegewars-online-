import SwiftUI
import SiegeWarsCore

struct RootView: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        ZStack {
            Color(red: 0.08, green: 0.07, blue: 0.06).ignoresSafeArea()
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
                    .foregroundStyle(.white)
                    .padding()
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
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
                    .foregroundStyle(Color(red: 0.86, green: 0.72, blue: 0.38))
                Spacer()
                RankingEmblemView(ranking: state.progress.ranking)
            }
            HStack(spacing: 10) {
                chip("Deski", state.castleStorage.amount(of: .planks))
                chip("Kamień", state.castleStorage.amount(of: .stone))
                chip("Chleb", state.castleStorage.amount(of: .bread))
                chip("Mięso", state.castleStorage.amount(of: .meat))
                chip("Ryby", state.castleStorage.amount(of: .fish))
            }
            HStack {
                Text("Ludzie \(state.people.count)/\(max(state.civilianCap, state.people.count))")
                Text("Wojsko \(state.soldiers.count)/\(state.militaryCap)")
                Text("Sakiewka \(state.treasury)")
                Spacer()
                Text("Poz. \(state.progress.level)  SP \(state.progress.sp)")
            }
            .font(.caption)
            .foregroundStyle(.white.opacity(0.9))
        }
        .padding(10)
        .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 14))
    }

    private func chip(_ title: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.white.opacity(0.7))
            Text("\(value)").font(.caption.bold()).foregroundStyle(.white)
        }
    }
}

struct MapSelectBar: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        HStack {
            Button("Losuj mapę") { session.reroll() }
            Spacer()
            Text("Wskaż miejsce zamku 6×6")
                .font(.caption)
        }
        .padding(10)
        .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        .foregroundStyle(.white)
    }
}

struct BottomBar: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        HStack(spacing: 8) {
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
        Button(action: action) {
            Text(title)
                .font(.caption.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color(red: 0.28, green: 0.20, blue: 0.12), in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(Color(red: 0.93, green: 0.84, blue: 0.62))
        }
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
                    .foregroundStyle(Color(red: 0.90, green: 0.76, blue: 0.40))
                Text(session.state.tutorial.step.polishBody)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                HStack {
                    if session.placingKind != nil {
                        Button("Obróć 90°") { session.rotatePlacement() }
                    }
                    Spacer()
                    Button("Pomiń samouczek") {
                        session.engine.dismissTutorial()
                        session.bump()
                    }
                }
                .font(.caption.bold())
            }
            .padding()
            .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 16))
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
        .foregroundStyle(Color(red: 0.90, green: 0.76, blue: 0.40))
        .accessibilityLabel("Ranking: miecz i dwa wieńce, \(ranking.completedEmblems) znaków")
    }
}
