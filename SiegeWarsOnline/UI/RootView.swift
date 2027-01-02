import SwiftUI
import SiegeWarsCore
import UIKit

struct RootView: View {
    @EnvironmentObject var session: GameSession
    @State private var showLoading = true
    @State private var loadingProgress = 0.08
    @State private var loadingStarted = Date()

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
            if session.isCatchingUp && !showLoading {
                Color.black.opacity(0.45).ignoresSafeArea()
                Text(session.isSkippingTime ? "Przewijanie czasu…" : "Nadrabianie offline…")
                    .clashText()
                    .padding()
                    .medievalPanel()
            }
            if showLoading {
                LoadingScreenView(progress: loadingProgress)
                    .transition(.opacity)
                    .zIndex(20)
            }
        }
        .task {
            await runLaunchSequence()
        }
        .alert("SiegeWars", isPresented: Binding(get: { session.alertText != nil }, set: { if !$0 { session.alertText = nil } })) {
            Button("OK", role: .cancel) { session.alertText = nil }
        } message: {
            Text(session.alertText ?? "")
        }
    }

    @MainActor
    private func runLaunchSequence() async {
        loadingStarted = Date()
        loadingProgress = 0.18
        Task { @MainActor in
            await session.bootstrapIfNeeded()
        }
        let progressTask = Task { @MainActor in
            while !Task.isCancelled && showLoading {
                let elapsed = Date().timeIntervalSince(loadingStarted)
                loadingProgress = min(0.92, 0.18 + elapsed / 2.0 * 0.7)
                try? await Task.sleep(nanoseconds: 80_000_000)
            }
        }
        let deadline = loadingStarted.addingTimeInterval(3.2)
        while Date() < deadline {
            let elapsed = Date().timeIntervalSince(loadingStarted)
            if elapsed >= 1.6 && !session.isCatchingUp { break }
            try? await Task.sleep(nanoseconds: 80_000_000)
        }
        loadingProgress = 1
        progressTask.cancel()
        withAnimation(.easeOut(duration: 0.45)) {
            showLoading = false
        }
    }
}

struct PlayScreen: View {
    @EnvironmentObject var session: GameSession

    /// Keep inspectors and command bars clear of the leading menu rail.
    private var villageRailClearance: CGFloat {
        session.state.phase == .mapSelect ? 0 : 80
    }

    /// Keep placement chrome clear of the top-right village minimap.
    private var villageMinimapClearance: CGFloat {
        session.state.phase == .mapSelect ? 0 : 108
    }

    var body: some View {
        ZStack(alignment: .top) {
            Map3DCanvasView()
                .ignoresSafeArea()
            VStack(spacing: 4) {
                HUDBar()
                if VillageLaborStatus.showsNoFreeCarriersWarning(in: session.state) {
                    CarrierShortageBanner()
                }
                if session.state.phase == .mapSelect {
                    MapSelectBar()
                    PlacementConfirmBar(confirmTitle: "Zatwierdź")
                } else if session.layoutEditMode {
                    LayoutEditBar()
                        .padding(.leading, villageRailClearance)
                        .padding(.trailing, villageMinimapClearance)
                    if session.relocatingBuildingID != nil {
                        PlacementConfirmBar(confirmTitle: "Zatwierdź")
                            .padding(.leading, villageRailClearance)
                            .padding(.trailing, villageMinimapClearance)
                    }
                } else if session.placingKind != nil {
                    PlacementBar()
                        .padding(.leading, villageRailClearance)
                        .padding(.trailing, villageMinimapClearance)
                    PlacementConfirmBar(confirmTitle: "Buduj")
                        .padding(.leading, villageRailClearance)
                        .padding(.trailing, villageMinimapClearance)
                }
                Spacer(minLength: 0)
                if session.hasSelectedUnit, session.placingKind == nil, !session.layoutEditMode {
                    UnitCommandBar()
                        .padding(.leading, villageRailClearance)
                }
                if let id = session.selectedBuildingID, let building = session.state.building(id: id), !session.layoutEditMode, session.placingKind == nil {
                    BuildingPanel(building: building, minimapClearance: villageMinimapClearance)
                        .padding(.leading, villageRailClearance)
                }
                if session.selectedPathInspection != nil, session.selectedBuildingID == nil, !session.hasSelectedUnit, session.placingKind == nil, !session.layoutEditMode {
                    PathPanel()
                        .padding(.leading, villageRailClearance)
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 2)
            .padding(.bottom, 4)
            if Catalog.tutorialEnabled && !session.state.tutorial.dismissed {
                TutorialOverlay()
            }
        }
        .overlay(alignment: .leading) {
            if session.state.phase != .mapSelect {
                SideMenuRail()
                    .padding(.leading, 8)
                    .padding(.vertical, 10)
            }
        }
        .overlay(alignment: .topTrailing) {
            MinimapView(session: session, mode: .village, side: 92)
                .padding(.trailing, 8)
                .padding(.top, VillageLaborStatus.showsNoFreeCarriersWarning(in: session.state) ? 78 : 42)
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
        HStack(alignment: .center, spacing: 7) {
            clockChip(state)
            Button {
                session.openCastlePanel(statistics: true)
            } label: {
                HStack(alignment: .center, spacing: 7) {
                    chip("Deski", state.castleStorage.amount(of: .planks), icon: "icon_planks")
                    chip("Kamień", state.castleStorage.amount(of: .stone), icon: "icon_stone")
                    chip("Chleb", state.castleStorage.amount(of: .bread), icon: "icon_bread")
                    chip("Mięso", state.castleStorage.amount(of: .meat), icon: "icon_meat")
                    chip("Ryby", state.castleStorage.amount(of: .fish), icon: "icon_fish")
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Statystyki produkcji i zużycia")
            .disabled(state.phase == .mapSelect)
            VStack(alignment: .leading, spacing: 0) {
                Text("Ludzie \(state.assignedWorkerCount)/\(state.people.count)  Wojsko \(state.soldiers.count)/\(state.militaryCap)")
                Text("Sakiewka \(state.treasury)  Poz. \(state.progress.level)  SP \(state.progress.sp)")
            }
            .font(.system(size: 9, weight: .semibold))
            .clashText()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            if state.phase != .mapSelect {
                hudIconButton(
                    title: session.layoutEditMode ? "Gotowe" : "Układ",
                    systemImage: session.layoutEditMode ? "checkmark.circle.fill" : "arrow.up.and.down.and.arrow.left.and.right",
                    fill: session.layoutEditMode ? MedievalTheme.moss : MedievalTheme.royal,
                    accessibility: session.layoutEditMode ? "Zakończ edycję układu" : "Edycja układu"
                ) {
                    session.toggleLayoutEdit()
                }
                hudIconButton(
                    title: "Opcje",
                    systemImage: "gearshape.fill",
                    fill: MedievalTheme.wood,
                    accessibility: "Opcje"
                ) {
                    session.showSettings = true
                }
            }
            RankingEmblemView(ranking: state.progress.ranking, showsCount: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .medievalPanel(corner: 10)
    }

    private func hudIconButton(title: String, systemImage: String, fill: Color, accessibility: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .bold))
                Text(title)
                    .font(.system(size: 8, weight: .heavy))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(fill)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibility)
    }

    private func clockChip(_ state: GameState) -> some View {
        let phase = DayNightCycle.phase(at: state.gameTime)
        return HStack(spacing: 5) {
            Image(systemName: phase == .day ? "sun.max.fill" : "moon.stars.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(phase == .day ? MedievalTheme.gold : Color(red: 0.72, green: 0.82, blue: 1.0))
            VStack(alignment: .leading, spacing: 0) {
                Text("\(DayNightCycle.phaseLabel(gameTime: state.gameTime)) \(DayNightCycle.clockText(gameTime: state.gameTime))")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(.white)
                Text(DayNightCycle.villageDayText(ageSeconds: state.villageAgeSeconds))
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("\(DayNightCycle.phaseLabel(gameTime: state.gameTime)) \(DayNightCycle.clockText(gameTime: state.gameTime)), \(DayNightCycle.villageDayText(ageSeconds: state.villageAgeSeconds))")
    }

    private func chip(_ title: String, _ value: Int, icon: String) -> some View {
        HStack(spacing: 3) {
            Image(uiImage: MedievalArtCache.shared.uiImage(icon))
                .resizable()
                .scaledToFit()
                .frame(width: 14, height: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 8, weight: .semibold)).foregroundStyle(.white.opacity(0.88))
                Text("\(value)").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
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
        let _ = session.placementChromeRevision
        if session.placingKind == .wall {
            wallLineStatusPill
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(session.placingKind?.polishName ?? "Budowa")
                        .font(.caption.bold())
                        .clashText()
                    Spacer()
                    Text(placementStatusText)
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

    private var wallLineStatusPill: some View {
        HStack {
            Spacer(minLength: 0)
            Text(session.wallLineSummary)
                .font(.system(size: 12, weight: .heavy))
                .clashText()
                .foregroundStyle(session.placementPreviewIsValid ? Color.white : MedievalTheme.crimson)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .medievalPanel(corner: 14)
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: 420)
                .accessibilityLabel(session.wallLineSummary)
            Spacer(minLength: 0)
        }
    }

    private var placementStatusText: String {
        session.placementPreviewIsValid ? "Miejsce wolne — złap cień i przesuń" : "Niedozwolone miejsce"
    }
}

struct PlacementConfirmBar: View {
    @EnvironmentObject var session: GameSession
    var confirmTitle: String

    var body: some View {
        let _ = session.placementChromeRevision
        HStack(spacing: 6) {
            if session.placingKind != .wall {
                MedievalTileButton(title: "Obróć", systemImage: "rotate.right", tint: MedievalTheme.goldSoft, compact: true) {
                    session.rotatePlacement()
                }
            }
            MedievalTileButton(title: confirmTitle, systemImage: "checkmark", tint: MedievalTheme.moss, enabled: session.placementPreviewIsValid, compact: true) {
                session.confirmPlacement()
            }
            .accessibilityHint(session.placingKind == .wall ? session.wallLineSummary : confirmTitle)
            MedievalTileButton(title: "Anuluj", systemImage: "xmark", tint: MedievalTheme.crimson, compact: true) {
                session.cancelPlacement()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }
}

struct UnitCommandBar: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        let inspection = session.selectedUnitInspection
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(inspection?.roleName ?? "Jednostka")
                        .font(.caption.bold())
                        .foregroundStyle(MedievalTheme.gold)
                    Text(inspection?.status ?? "Zaznaczona")
                        .font(.caption2)
                        .clashText()
                }
                Spacer(minLength: 8)
                MedievalTileButton(title: "Zamknij", systemImage: "xmark", tint: MedievalTheme.crimson, compact: true, iconOnly: true) {
                    session.deselectUnits()
                    session.bump()
                }
            }
            if inspection?.canIssueMove == true {
                Text("Wskaż pole, aby wydać rozkaz ruchu.")
                    .font(.caption2)
                    .clashText()
            }
            if let unitID = session.selectedFieldUnitID, let unit = session.state.fieldUnit(id: unitID), unit.kind == .scout {
                MedievalTileButton(
                    title: unit.stealth ? "Wstań" : "Skradanie",
                    systemImage: unit.stealth ? "eye" : "eye.slash",
                    tint: MedievalTheme.royal,
                    fillsWidth: true
                ) {
                    session.toggleScoutStealth()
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
        if let name = selectedBuildingName {
            selectedBuildingStatusPill(name)
        } else {
            idleLayoutHint
        }
    }

    /// Prefer the building being moved; fall back to the current layout selection.
    private var selectedBuildingName: String? {
        if let building = session.relocatingBuilding {
            return LayoutEditStatus.selectedBuildingName(building.kind)
        }
        if let id = session.selectedBuildingID, let building = session.state.building(id: id) {
            return LayoutEditStatus.selectedBuildingName(building.kind)
        }
        return nil
    }

    private func selectedBuildingStatusPill(_ name: String) -> some View {
        HStack {
            Spacer(minLength: 0)
            Text(name)
                .font(.system(size: 13, weight: .heavy))
                .clashText()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .medievalPanel(corner: 14)
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: 420)
                .accessibilityLabel(name)
            Spacer(minLength: 0)
        }
    }

    private var idleLayoutHint: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Złap zamek, budynek albo mur palcem i przesuń. Pusty teren przesuwa kamerę.")
                .font(.caption.bold())
                .clashText()
        }
        .padding(10)
        .medievalPanel(corner: 10)
    }
}

struct CarrierShortageBanner: View {
    var body: some View {
        Text(VillageLaborStatus.noFreeCarriersWarning)
            .font(.system(size: 11, weight: .heavy))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(MedievalTheme.crimson.opacity(0.92))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(MedievalTheme.gold.opacity(0.9), lineWidth: 1.2)
                    )
            )
            .accessibilityLabel(VillageLaborStatus.noFreeCarriersWarning)
    }
}

struct SideMenuRail: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        VStack(spacing: 4) {
            MedievalTileButton(title: "Buduj", systemImage: "hammer.fill", tint: MedievalTheme.moss, compact: true) {
                session.showBuildMenu = true
            }
            MedievalTileButton(title: "Kolejka", systemImage: "list.number", tint: MedievalTheme.goldSoft, compact: true) {
                session.showBuildQueue = true
            }
            MedievalTileButton(title: "Zamek", systemImage: "building.columns.fill", tint: MedievalTheme.goldSoft, compact: true) {
                session.openCastlePanel(statistics: false)
            }
            MedievalTileButton(title: "Wojsko", systemImage: "shield.lefthalf.filled", tint: MedievalTheme.royal, compact: true) {
                session.showBarracks = true
            }
            MedievalTileButton(title: "Atakuj", systemImage: "flag.fill", tint: MedievalTheme.crimson, compact: true) {
                session.showAttack = true
            }
        }
        .padding(4)
        .medievalPanel(corner: 10)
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

