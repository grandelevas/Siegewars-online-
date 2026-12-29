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
            Map3DCanvasView()
                .ignoresSafeArea()
            VStack(spacing: 8) {
                HUDBar()
                if session.state.phase == .mapSelect {
                    MapSelectBar()
                    PlacementConfirmBar(confirmTitle: "Zatwierdź")
                } else if session.layoutEditMode {
                    LayoutEditBar()
                    if session.relocatingBuildingID != nil {
                        PlacementConfirmBar(confirmTitle: "Zatwierdź")
                    }
                } else if session.placingKind != nil {
                    PlacementBar()
                    PlacementConfirmBar(confirmTitle: "Buduj")
                }
                Spacer()
                if let unitID = session.selectedFieldUnitID, let unit = session.state.fieldUnit(id: unitID), session.placingKind == nil, !session.layoutEditMode {
                    UnitCommandBar(unit: unit)
                }
                if let id = session.selectedBuildingID, let building = session.state.building(id: id), !session.layoutEditMode, session.placingKind == nil {
                    BuildingPanel(building: building)
                }
                BottomBar()
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            if Catalog.tutorialEnabled && !session.state.tutorial.dismissed {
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
                .scaledToFit()
                .frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.88))
                Text("\(value)").font(.caption.bold()).foregroundStyle(.white)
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
            Text("Przesuń zamek, obróć i zatwierdź miejsce 6×6")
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
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(session.placingKind?.polishName ?? "Budowa")
                    .font(.caption.bold())
                    .clashText()
                Spacer()
                Text(session.placementPreviewIsValid ? "Miejsce wolne" : "Niedozwolone miejsce")
                    .font(.caption2.bold())
                    .foregroundStyle(session.placementPreviewIsValid ? MedievalTheme.moss : MedievalTheme.crimson)
            }
            if let hint = session.placementHint {
                Text(hint)
                    .font(.caption2)
                    .clashText()
            }
        }
        .padding(10)
        .medievalPanel(corner: 10)
    }
}

struct PlacementConfirmBar: View {
    @EnvironmentObject var session: GameSession
    var confirmTitle: String

    var body: some View {
        HStack(spacing: 10) {
            Button("Obróć") { session.rotatePlacement() }
                .buttonStyle(MedievalBarButtonStyle(tint: MedievalTheme.goldSoft))
            Button(confirmTitle) { session.confirmPlacement() }
                .buttonStyle(MedievalBarButtonStyle(tint: MedievalTheme.moss))
                .disabled(!session.placementPreviewIsValid)
                .opacity(session.placementPreviewIsValid ? 1 : 0.45)
            Button("Anuluj") { session.cancelPlacement() }
                .buttonStyle(MedievalBarButtonStyle(tint: MedievalTheme.crimson))
        }
        .padding(.horizontal, 4)
    }
}

struct UnitCommandBar: View {
    @EnvironmentObject var session: GameSession
    let unit: FieldUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(unit.kind.polishName)\(unit.stealth ? "  •  Skradanie" : "")\(session.engine.scoutIsHidden(unit) && unit.kind == .scout ? "  •  Ukrycie w lesie" : "")")
                .font(.caption.bold())
                .foregroundStyle(MedievalTheme.gold)
            Text("Wskaż pole, aby wydać rozkaz ruchu.")
                .font(.caption2)
                .clashText()
            HStack(spacing: 8) {
                if unit.kind == .scout {
                    Button(unit.stealth ? "Wstań" : "Skradanie") { session.toggleScoutStealth() }
                        .buttonStyle(MedievalBarButtonStyle(tint: MedievalTheme.royal))
                }
                Button("Odznacz") {
                    session.selectedFieldUnitID = nil
                    session.waypoint = nil
                    session.bump()
                }
                .buttonStyle(MedievalBarButtonStyle(tint: MedievalTheme.wood))
            }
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
            return "Przesuń: \(building.kind.polishName). Przeciągnij podgląd, obróć i zatwierdź."
        }
        return "Wybierz zamek, budynek albo mur. Podgląd pojawi się od razu."
    }
}

struct BottomBar: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        HStack(spacing: 6) {
            barButton("Buduj", tint: MedievalTheme.moss) { session.showBuildMenu = true }
            barButton(session.layoutEditMode ? "Gotowe" : "Układ", tint: MedievalTheme.goldSoft) { session.toggleLayoutEdit() }
            barButton("Zamek", tint: MedievalTheme.goldSoft) { session.showWarehouse = true }
            barButton("Wojsko", tint: MedievalTheme.royal) { session.showBarracks = true }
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
