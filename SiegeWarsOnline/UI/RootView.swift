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
            VStack(spacing: 6) {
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
                Spacer(minLength: 0)
                if let unitID = session.selectedFieldUnitID, let unit = session.state.fieldUnit(id: unitID), session.placingKind == nil, !session.layoutEditMode {
                    UnitCommandBar(unit: unit)
                }
                if let id = session.selectedBuildingID, let building = session.state.building(id: id), !session.layoutEditMode, session.placingKind == nil {
                    BuildingPanel(building: building)
                }
                BottomBar()
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 2)
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    MinimapView(mode: .village)
                        .padding(.trailing, 14)
                        .padding(.bottom, 78)
                }
            }
            .allowsHitTesting(true)
            if Catalog.tutorialEnabled && !session.state.tutorial.dismissed {
                TutorialOverlay()
            }
        }
        .sheet(isPresented: $session.showBuildMenu) { BuildMenuView() }
        .sheet(isPresented: $session.showBuildQueue) { BuildQueueView() }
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
        HStack(alignment: .center, spacing: 10) {
            Text("SiegeWars")
                .font(.subheadline.bold())
                .foregroundStyle(MedievalTheme.gold)
                .lineLimit(1)
            chip("Deski", state.castleStorage.amount(of: .planks), icon: "icon_planks")
            chip("Kamień", state.castleStorage.amount(of: .stone), icon: "icon_stone")
            chip("Chleb", state.castleStorage.amount(of: .bread), icon: "icon_bread")
            chip("Mięso", state.castleStorage.amount(of: .meat), icon: "icon_meat")
            chip("Ryby", state.castleStorage.amount(of: .fish), icon: "icon_fish")
            VStack(alignment: .leading, spacing: 1) {
                Text("Ludzie \(state.people.count)/\(max(state.civilianCap, state.people.count))  Wojsko \(state.soldiers.count)/\(state.militaryCap)")
                Text("Sakiewka \(state.treasury)  Poz. \(state.progress.level)  SP \(state.progress.sp)")
            }
            .font(.caption2)
            .clashText()
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            Spacer(minLength: 4)
            if state.phase != .mapSelect {
                MedievalTileButton(
                    title: session.layoutEditMode ? "Gotowe" : "Układ",
                    systemImage: session.layoutEditMode ? "checkmark.circle.fill" : "arrow.up.and.down.and.arrow.left.and.right",
                    tint: session.layoutEditMode ? MedievalTheme.moss : MedievalTheme.royal,
                    selected: session.layoutEditMode,
                    compact: true
                ) {
                    session.toggleLayoutEdit()
                }
                .accessibilityLabel(session.layoutEditMode ? "Zakończ edycję układu" : "Edycja układu")
            }
            RankingBadgeView(ranking: state.progress.ranking)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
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
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct MapSelectBar: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        HStack(spacing: 10) {
            MedievalTileButton(title: "Losuj mapę", systemImage: "dice.fill", tint: MedievalTheme.goldSoft, compact: true) {
                session.reroll()
            }
            Spacer()
            Text("Złap zamek palcem, przesuń, obróć i zatwierdź miejsce 6×6")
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
                Text(session.placementPreviewIsValid ? "Miejsce wolne — złap cień i przesuń" : "Niedozwolone miejsce")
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
            MedievalTileButton(title: "Obróć", systemImage: "rotate.right", tint: MedievalTheme.goldSoft, fillsWidth: true) {
                session.rotatePlacement()
            }
            MedievalTileButton(title: confirmTitle, systemImage: "checkmark", tint: MedievalTheme.moss, enabled: session.placementPreviewIsValid, fillsWidth: true) {
                session.confirmPlacement()
            }
            MedievalTileButton(title: "Anuluj", systemImage: "xmark", tint: MedievalTheme.crimson, fillsWidth: true) {
                session.cancelPlacement()
            }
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
                    MedievalTileButton(
                        title: unit.stealth ? "Wstań" : "Skradanie",
                        systemImage: unit.stealth ? "eye" : "eye.slash",
                        tint: MedievalTheme.royal,
                        fillsWidth: true
                    ) {
                        session.toggleScoutStealth()
                    }
                }
                MedievalTileButton(title: "Odznacz", systemImage: "xmark.circle", tint: MedievalTheme.wood, fillsWidth: true) {
                    session.selectedFieldUnitID = nil
                    session.waypoint = nil
                    session.bump()
                }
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
        }
        .padding(10)
        .medievalPanel(corner: 10)
    }

    private var hint: String {
        if let building = session.relocatingBuilding {
            return "Przesuń: \(building.kind.polishName). Złap zielony cień palcem, obróć i zatwierdź."
        }
        return "Złap zamek, budynek albo mur palcem i przesuń. Pusty teren przesuwa kamerę."
    }
}

struct BottomBar: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        HStack(spacing: 6) {
            MedievalTileButton(title: "Buduj", systemImage: "hammer.fill", tint: MedievalTheme.moss, compact: true, fillsWidth: true) {
                session.showBuildMenu = true
            }
            MedievalTileButton(title: "Kolejka", systemImage: "list.number", tint: MedievalTheme.goldSoft, compact: true, fillsWidth: true) {
                session.showBuildQueue = true
            }
            MedievalTileButton(title: "Zamek", systemImage: "building.columns.fill", tint: MedievalTheme.goldSoft, compact: true, fillsWidth: true) {
                session.showWarehouse = true
            }
            MedievalTileButton(title: "Wojsko", systemImage: "shield.lefthalf.filled", tint: MedievalTheme.royal, compact: true, fillsWidth: true) {
                session.showBarracks = true
            }
            MedievalTileButton(title: "Atakuj", systemImage: "flag.fill", tint: MedievalTheme.crimson, compact: true, fillsWidth: true) {
                session.showAttack = true
            }
            MedievalTileButton(title: "Opcje", systemImage: "gearshape.fill", tint: MedievalTheme.wood, compact: true, fillsWidth: true) {
                session.showSettings = true
            }
        }
        .padding(.bottom, 4)
        .disabled(session.state.phase == .mapSelect)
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
                HStack(spacing: 8) {
                    if session.placingKind != nil || session.relocatingBuildingID != nil {
                        MedievalTileButton(title: "Obróć 90°", systemImage: "rotate.right", tint: MedievalTheme.goldSoft, compact: true) {
                            session.rotatePlacement()
                        }
                    }
                    Spacer()
                    MedievalTileButton(title: "Pomiń", systemImage: "forward.end.fill", tint: MedievalTheme.wood, compact: true) {
                        session.engine.dismissTutorial()
                        session.bump()
                    }
                }
            }
            .padding()
            .medievalPanel(corner: 14)
            .padding(.bottom, 52)
            .padding(.horizontal, 12)
        }
        .allowsHitTesting(true)
    }
}

struct RankingBadgeView: View {
    let ranking: RankingState

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: ranking.completedEmblems > 0 ? "crown.fill" : "shield.fill")
                .font(.system(size: 14, weight: .bold))
            VStack(alignment: .leading, spacing: 0) {
                Text("Ranking \(ranking.completedEmblems)")
                    .font(.caption.bold())
                Text(elementLabel)
                    .font(.system(size: 9, weight: .semibold))
                    .opacity(0.9)
            }
        }
        .foregroundStyle(MedievalTheme.gold)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.28))
                .overlay(Capsule().stroke(MedievalTheme.gold.opacity(0.85), lineWidth: 1.2))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ranking: \(ranking.completedEmblems) znaków, \(ranking.currentElements) z 3 elementów następnego znaku")
        .help("Pełny znak rankingowy to miecz i dwa wieńce. Zebrane elementy: \(ranking.currentElements)/3.")
    }

    private var elementLabel: String {
        switch ranking.currentElements {
        case 1: return "Miecz 1/3"
        case 2: return "Wieniec 2/3"
        case 3: return "Znak pełny"
        default: return "Elementy 0/3"
        }
    }
}
