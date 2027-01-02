import SwiftUI
import SiegeWarsCore
import UIKit

struct BuildMenuView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab = 0

    private let tabs: [(String, [BuildingKind])] = [
        ("Surowce", [.woodcutter, .forester, .hunter, .fisher, .quarry, .coalMine, .ironMine, .goldMine, .wheatFarm, .waterworks, .pigFarm, .donkeyFarm]),
        ("Przetwórstwo", [.sawmill, .mill, .bakery, .butcher, .ironSmelter, .goldSmelter, .mint]),
        ("Wioska", [.granary, .smallHouse, .mediumHouse, .largeHouse]),
        ("Obrona", [.wall, .gate, .defenseTower]),
        ("Wojsko", [.barracks, .weaponsmith, .armorer, .bowyer])
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(tabs.indices, id: \.self) { index in
                    Button {
                        selectedTab = index
                    } label: {
                        Text(tabs[index].0)
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(selectedTab == index ? MedievalTheme.woodDark : MedievalTheme.parchment)
                            .padding(.horizontal, 12)
                            .padding(.vertical, selectedTab == index ? 9 : 7)
                            .background(
                                UnevenRoundedRectangle(
                                    topLeadingRadius: 10,
                                    bottomLeadingRadius: 0,
                                    bottomTrailingRadius: 0,
                                    topTrailingRadius: 10,
                                    style: .continuous
                                )
                                .fill(selectedTab == index ? Color(red: 0.93, green: 0.84, blue: 0.62) : MedievalTheme.woodDark.opacity(0.82))
                            )
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
                MedievalTileButton(title: "Zamknij", systemImage: "xmark", tint: MedievalTheme.wood, compact: true) {
                    dismiss()
                }
                .padding(.bottom, 4)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .background(MedievalTheme.woodDark)

            ScrollView {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6),
                    spacing: 6
                ) {
                    ForEach(tabs[selectedTab].1, id: \.self) { kind in
                        buildingCard(kind)
                    }
                }
                .padding(10)
            }
            .background(Color(red: 0.93, green: 0.84, blue: 0.62))
        }
        .background(MedievalSheetBackground())
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
    }

    private func buildingCard(_ kind: BuildingKind) -> some View {
        let def = Catalog.definition(for: kind)
        let counts = BuildQueue.builtCount(of: kind, in: session.state)
        return Button {
            session.beginPlace(kind)
            dismiss()
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: MedievalArtCache.shared.uiImage(previewName(for: kind)))
                        .resizable()
                        .scaledToFit()
                        .frame(height: 36)
                    Text(countLabel(counts))
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(MedievalTheme.void)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(MedievalTheme.gold))
                }
                Text(def.polishName)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(MedievalTheme.woodDark)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("\(def.planksCost)/\(def.stoneCost)")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(MedievalTheme.wood)
                if let production = BuildingProduction.pickerLine(for: kind) {
                    Text(production)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(MedievalTheme.woodDark)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.35))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(MedievalTheme.goldSoft.opacity(0.7), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(def.polishName), wybudowane \(counts.built), w budowie \(counts.constructing)")
    }

    private func countLabel(_ counts: (built: Int, constructing: Int)) -> String {
        if counts.constructing > 0 {
            return "×\(counts.built)+\(counts.constructing)"
        }
        return "×\(counts.built)"
    }

    private func previewName(for kind: BuildingKind) -> String {
        switch kind {
        case .wall: return "wall_15"
        case .gate: return "bld_gate_h"
        default: return "bld_\(kind.rawValue)_r0"
        }
    }
}

struct BuildQueueView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss
    @State private var pendingCancelID: Int?

    var body: some View {
        NavigationStack {
            let rows = session.queueRows
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if VillageLaborStatus.showsNoFreeCarriersWarning(in: session.state) {
                        Text(VillageLaborStatus.noFreeCarriersWarning)
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(MedievalTheme.crimson.opacity(0.92))
                            )
                    }
                    if rows.isEmpty {
                        Text("Kolejka budowy jest pusta.")
                            .font(.headline)
                            .foregroundStyle(MedievalTheme.woodDark)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(rows) { row in
                                BuildQueueRowView(row: row) {
                                    pendingCancelID = row.id
                                }
                                .equatable()
                            }
                        }
                    }
                }
                .padding(12)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { _ in session.queueScrollActive = true }
                    .onEnded { _ in
                        session.queueScrollActive = false
                        session.refreshQueueRowsIfNeeded(force: true)
                    }
            )
            .background(MedievalSheetBackground())
            .navigationTitle("Kolejka budowy")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    MedievalTileButton(title: "Zamknij", systemImage: "xmark", tint: MedievalTheme.wood, compact: true) {
                        dismiss()
                    }
                }
            }
            .confirmationDialog(
                "Anulować budowę?",
                isPresented: Binding(
                    get: { pendingCancelID != nil },
                    set: { if !$0 { pendingCancelID = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Anuluj budowę", role: .destructive) {
                    if let id = pendingCancelID {
                        session.engine.cancelConstruction(buildingID: id)
                        session.bump()
                    }
                    pendingCancelID = nil
                }
                Button("Wróć", role: .cancel) {
                    pendingCancelID = nil
                }
            } message: {
                Text("Doniesione materiały wrócą do magazynu, a plac zniknie z mapy.")
            }
        }
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
        .onAppear {
            session.refreshQueueRowsIfNeeded(force: true)
        }
    }
}

private struct BuildQueueRowView: View, Equatable {
    let row: BuildQueueRow
    var onCancel: () -> Void
    @EnvironmentObject var session: GameSession

    static func == (lhs: BuildQueueRowView, rhs: BuildQueueRowView) -> Bool {
        lhs.row == rhs.row
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                Image(uiImage: MedievalArtCache.shared.uiImage(previewName(for: row.kind)))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 52, height: 52)
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.28))
                    )
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text("\(row.index + 1). \(row.kind.polishName)")
                            .font(.headline)
                            .foregroundStyle(MedievalTheme.woodDark)
                        Text(row.phase == .upgrading ? "Ulepszanie" : "Budowa")
                            .font(.caption.bold())
                            .foregroundStyle(MedievalTheme.wood)
                    }
                    Text("Deski \(row.deliveredPlanks)/\(row.neededPlanks)   Kamień \(row.deliveredStone)/\(row.neededStone)")
                        .font(.caption)
                        .foregroundStyle(MedievalTheme.wood)
                    if let waitLabel = row.waitLabel {
                        Text(waitLabel)
                            .font(.caption.bold())
                            .foregroundStyle(MedievalTheme.crimson)
                    }
                    ProgressView(value: min(max(row.progress, 0), 1))
                        .tint(MedievalTheme.moss)
                    Text("Postęp \(Int(row.progress * 100))%")
                        .font(.caption2.bold())
                        .foregroundStyle(MedievalTheme.woodDark)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                QueueActionButton(title: "Na start", systemImage: "arrow.up.to.line", tint: MedievalTheme.royal, enabled: !row.isFirst) {
                    session.jumpQueueItemToFront(row.id)
                }
                QueueActionButton(title: "Góra", systemImage: "chevron.up", tint: MedievalTheme.goldSoft, enabled: !row.isFirst) {
                    session.moveQueueItemUp(row.id)
                }
                QueueActionButton(title: "Dół", systemImage: "chevron.down", tint: MedievalTheme.goldSoft, enabled: !row.isLast) {
                    session.moveQueueItemDown(row.id)
                }
                QueueActionButton(title: "Anuluj", systemImage: "trash", tint: MedievalTheme.crimson, enabled: true) {
                    onCancel()
                }
                .padding(.leading, 10)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(red: 0.93, green: 0.84, blue: 0.62).opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(MedievalTheme.goldSoft.opacity(0.8), lineWidth: 1.4)
                )
        )
    }

    private func previewName(for kind: BuildingKind) -> String {
        switch kind {
        case .wall: return "wall_15"
        case .gate: return "bld_gate_h"
        default: return "bld_\(kind.rawValue)_r0"
        }
    }
}

private struct QueueActionButton: View {
    var title: String
    var systemImage: String
    var tint: Color
    var enabled: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .bold))
                Text(title)
                    .font(.system(size: 10, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .frame(minWidth: 56, minHeight: 50)
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tint.opacity(0.92))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(MedievalTheme.gold.opacity(0.9), lineWidth: 1.4)
                    )
            )
            .opacity(enabled ? 1 : 0.42)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(title)
    }
}

struct WarehouseView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: CastleStockTab = .materials

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                castleTabStrip
                if selectedTab == .statistics {
                    ProductionStatisticsView()
                } else {
                    castleTabContent
                }
            }
            .background(MedievalSheetBackground())
            .navigationTitle("Zamek")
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
        .onAppear {
            selectedTab = session.warehouseShowsStatistics ? .statistics : .materials
        }
        .onChange(of: session.warehouseShowsStatistics) { _, showsStatistics in
            if showsStatistics {
                selectedTab = .statistics
            } else if selectedTab == .statistics {
                selectedTab = .materials
            }
        }
    }

    private var castleTabStrip: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(CastleStockTab.allCases, id: \.self) { tab in
                Button {
                    selectedTab = tab
                    session.warehouseShowsStatistics = tab == .statistics
                } label: {
                    Text(tab.polishName)
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(selectedTab == tab ? MedievalTheme.woodDark : MedievalTheme.parchment)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 10)
                        .padding(.vertical, selectedTab == tab ? 9 : 7)
                        .background(
                            UnevenRoundedRectangle(
                                topLeadingRadius: 10,
                                bottomLeadingRadius: 0,
                                bottomTrailingRadius: 0,
                                topTrailingRadius: 10,
                                style: .continuous
                            )
                            .fill(selectedTab == tab ? Color(red: 0.93, green: 0.84, blue: 0.62) : MedievalTheme.woodDark.opacity(0.82))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.polishName)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .background(MedievalTheme.woodDark)
    }

    private var castleTabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch selectedTab {
                case .materials:
                    castleOverviewCard
                    goodsGrid(CastleStockTab.materials.goods, includeTreasury: true)
                case .food:
                    goodsGrid(CastleStockTab.food.goods, includeTreasury: false)
                case .transport:
                    transportGrid
                case .military:
                    goodsGrid(CastleStockTab.military.goods, includeTreasury: false)
                    armyOverview
                case .statistics:
                    EmptyView()
                }
            }
            .padding(14)
        }
        .background(Color(red: 0.93, green: 0.84, blue: 0.62))
    }

    private var castleOverviewCard: some View {
        Group {
            if let castle = session.state.castle {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Zamek · poz. \(castle.level)")
                            .font(.subheadline.bold())
                            .foregroundStyle(MedievalTheme.gold)
                        Text("Magazyn \(Catalog.warehouseCapacity(for: .castle, level: castle.level)) · Miejsca \(Catalog.housing(for: .castle, level: castle.level))")
                            .font(.caption)
                            .foregroundStyle(MedievalTheme.parchment)
                    }
                    Spacer(minLength: 8)
                    if castle.phase == .active, castle.level < castle.definition.maxLevel {
                        MedievalTileButton(title: "Ulepsz", systemImage: "arrow.up.circle.fill", tint: MedievalTheme.moss, compact: true) {
                            _ = session.engine.upgrade(buildingID: castle.id)
                            session.bump()
                        }
                    }
                }
                .padding(12)
                .medievalPanel(corner: 14)
            }
        }
    }

    private func goodsGrid(_ goods: [Good], includeTreasury: Bool) -> some View {
        LazyVGrid(columns: columns, spacing: 10) {
            if includeTreasury {
                IconTile(icon: "icon_coins", title: "Pieniądze", count: session.state.treasury)
            }
            ForEach(goods, id: \.self) { good in
                IconTile(
                    icon: iconName(for: good),
                    title: good.polishName,
                    count: session.state.castleStorage.amount(of: good)
                )
            }
        }
    }

    private var transportGrid: some View {
        let donkeyCarriers = session.state.assignedDonkeyPersonIDs.count
        let footCarriers = max(0, session.state.idleCivilians.count - donkeyCarriers)
        let haul = footCarriers * Catalog.carrierCapacityFoot + donkeyCarriers * Catalog.carrierCapacityDonkey
        return LazyVGrid(columns: columns, spacing: 10) {
            IconTile(icon: "icon_donkey", title: "Osły", count: session.state.donkeys)
            IconTile(icon: "unit_donkey_0", title: "Przy pracy", count: donkeyCarriers)
            IconTile(icon: "icon_carrier", title: "Tragarze", count: session.state.idleCivilians.count)
            IconTile(icon: "icon_planks", title: "Udźwig", count: haul)
        }
    }

    private var armyOverview: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: columns, spacing: 10) {
                Button {
                    if let scout = session.state.fieldUnits.first(where: { $0.kind == .scout }) {
                        session.selectedFieldUnitID = scout.id
                        session.selectedBuildingID = nil
                        session.bump()
                        dismiss()
                    }
                } label: {
                    IconTile(icon: "unit_scout_0", title: "Zwiadowca", count: session.state.fieldUnits.filter { $0.kind == .scout }.count)
                }
                .buttonStyle(.plain)
                armyTile("Miecznik", session.state.soldiers.filter { $0.kind == .swordsman }.count, "unit_swordsman_0")
                armyTile("Włócznik", session.state.soldiers.filter { $0.kind == .spearman }.count, "unit_spearman_0")
                armyTile("Łucznik", session.state.soldiers.filter { $0.kind == .archer }.count, "unit_archer_0")
            }
            MedievalTileButton(title: "Otwórz baraki", systemImage: "shield.lefthalf.filled", tint: MedievalTheme.royal, fillsWidth: true) {
                dismiss()
                session.showBarracks = true
            }
        }
    }

    private func armyTile(_ title: String, _ count: Int, _ icon: String) -> some View {
        Button {
            dismiss()
            session.showBarracks = true
        } label: {
            IconTile(icon: icon, title: title, count: count)
        }
        .buttonStyle(.plain)
    }

    private func iconName(for good: Good) -> String {
        switch good {
        case .logs: return "icon_logs"
        case .planks: return "icon_planks"
        case .stone: return "icon_stone"
        case .wheat: return "icon_wheat"
        case .flour: return "icon_flour"
        case .bread: return "icon_bread"
        case .water: return "icon_water"
        case .pig: return "icon_pig"
        case .meat: return "icon_meat"
        case .fish: return "icon_fish"
        case .coal: return "icon_coal"
        case .ironOre: return "icon_ironOre"
        case .goldOre: return "icon_goldOre"
        case .iron: return "icon_iron"
        case .gold: return "icon_gold"
        case .sword: return "icon_sword"
        case .spear: return "icon_spear"
        case .bow: return "icon_bow"
        case .shield: return "icon_shield"
        case .armor: return "icon_armor"
        case .lightArmor: return "icon_lightArmor"
        case .arrows: return "icon_arrows"
        case .coins: return "icon_coins"
        }
    }
}

struct ProductionStatisticsView: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        let report = ProductionStatistics.report(for: session.state)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                workforceCard(report)
                ForEach(ProductionStatistics.Group.allCases, id: \.self) { group in
                    statisticsGroup(group, report: report)
                }
            }
            .padding(14)
        }
    }

    private func workforceCard(_ report: ProductionStatistics.Report) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Siła robocza")
                .font(.headline)
                .foregroundStyle(MedievalTheme.gold)
            Text("Ludność \(report.workforce.population) · Pracownicy \(report.workforce.assignedWorkers) · Wolni tragarze \(report.workforce.freeCarriers)")
                .font(.caption.bold())
                .foregroundStyle(MedievalTheme.parchment)
            Text("Warsztaty czynne \(report.workforce.activeWorkplaces) · Wstrzymane \(report.workforce.pausedWorkplaces)")
                .font(.caption)
                .foregroundStyle(MedievalTheme.parchment)
            if report.workforce.donkeyProductionPerHour > 0.05 {
                Text("Osły \(ProductionStatistics.formatSignedRate(report.workforce.donkeyProductionPerHour)) \(report.unitLabel)")
                    .font(.caption)
                    .foregroundStyle(MedievalTheme.parchment)
            }
            Text(ProductionStatistics.workHoursNote)
                .font(.caption2)
                .foregroundStyle(MedievalTheme.parchmentDim)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .medievalPanel(corner: 14)
    }

    private func statisticsGroup(_ group: ProductionStatistics.Group, report: ProductionStatistics.Report) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(group.polishName)
                .font(.headline)
                .foregroundStyle(MedievalTheme.gold)
            HStack {
                Text("Surowiec").frame(maxWidth: .infinity, alignment: .leading)
                Text("Stan").frame(width: 44, alignment: .trailing)
                Text("Prod.").frame(width: 58, alignment: .trailing)
                Text("Zuż.").frame(width: 58, alignment: .trailing)
                Text("Bilans").frame(width: 64, alignment: .trailing)
            }
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(MedievalTheme.parchmentDim)
            ForEach(report.rows(in: group)) { row in
                statisticsRow(row, unit: report.unitLabel)
            }
        }
        .padding(12)
        .medievalPanel(corner: 14)
    }

    private func statisticsRow(_ row: ProductionStatistics.ResourceRow, unit: String) -> some View {
        HStack(spacing: 6) {
            Image(uiImage: MedievalArtCache.shared.uiImage(iconName(for: row.good)))
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
            Text(row.good.polishName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(MedievalTheme.parchment)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(row.stock)")
                .frame(width: 44, alignment: .trailing)
            Text(ProductionStatistics.formatSignedRate(row.productionPerHour))
                .foregroundStyle(MedievalTheme.moss)
                .frame(width: 58, alignment: .trailing)
            Text(row.consumptionPerHour < 0.05 ? "0" : "-\(ProductionStatistics.formatRate(row.consumptionPerHour))")
                .foregroundStyle(MedievalTheme.goldSoft)
                .frame(width: 58, alignment: .trailing)
            Text(ProductionStatistics.formatSignedRate(row.netPerHour))
                .foregroundStyle(netColor(row.netPerHour))
                .frame(width: 64, alignment: .trailing)
        }
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(MedievalTheme.parchment)
        .accessibilityLabel("\(row.good.polishName), stan \(row.stock), produkcja \(ProductionStatistics.formatSignedRate(row.productionPerHour)) \(unit), zużycie \(ProductionStatistics.formatRate(row.consumptionPerHour)) \(unit)")
    }

    private func netColor(_ value: Double) -> Color {
        if value > 0.05 { return MedievalTheme.moss }
        if value < -0.05 { return MedievalTheme.crimson }
        return MedievalTheme.parchmentDim
    }

    private func iconName(for good: Good) -> String {
        "icon_\(good.rawValue)"
    }
}

struct IconTile: View {
    let icon: String
    let title: String
    let count: Int

    var body: some View {
        VStack(spacing: 6) {
            Image(uiImage: MedievalArtCache.shared.uiImage(icon))
                .resizable()
                .scaledToFit()
                .frame(width: 42, height: 42)
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(MedievalTheme.woodDark)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text("\(count)")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(MedievalTheme.gold)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.93, green: 0.84, blue: 0.62), Color(red: 0.82, green: 0.66, blue: 0.40)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(MedievalTheme.gold, lineWidth: 1.6)
                )
                .shadow(color: MedievalTheme.woodDark.opacity(0.28), radius: 3, y: 2)
        )
        .overlay(alignment: .top) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.18))
                .frame(height: 8)
                .padding(.horizontal, 8)
                .padding(.top, 4)
        }
    }
}

struct BarracksView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    sectionCard("Limit wojskowy \(session.state.soldiers.count)/\(session.state.militaryCap)") {
                        let barracksList = session.state.buildings.filter { $0.kind == .barracks && $0.isOperational }
                        if barracksList.isEmpty {
                            Text("Najpierw wybuduj baraki.")
                                .font(.caption)
                                .foregroundStyle(MedievalTheme.parchment)
                        }
                        ForEach(barracksList) { barracks in
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Baraki poz. \(barracks.level)")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(MedievalTheme.gold)
                                if let job = session.state.training.first(where: { $0.barracksID == barracks.id }) {
                                    Text("Szkolenie \(job.unit.polishName): \(Int(job.remaining)) s")
                                        .font(.caption)
                                        .foregroundStyle(MedievalTheme.parchment)
                                } else {
                                    HStack(spacing: 8) {
                                        trainTile(.swordsman, barracks.id, icon: "shield.fill")
                                        trainTile(.spearman, barracks.id, icon: "arrow.up.forward")
                                        trainTile(.archer, barracks.id, icon: "scope")
                                    }
                                }
                            }
                        }
                    }

                    sectionCard("Wojsko") {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            IconTile(icon: "unit_scout_0", title: "Zwiadowca", count: session.state.fieldUnits.filter { $0.kind == .scout }.count)
                            IconTile(icon: "unit_swordsman_0", title: "Miecznik", count: session.state.soldiers.filter { $0.kind == .swordsman }.count)
                            IconTile(icon: "unit_spearman_0", title: "Włócznik", count: session.state.soldiers.filter { $0.kind == .spearman }.count)
                            IconTile(icon: "unit_archer_0", title: "Łucznik", count: session.state.soldiers.filter { $0.kind == .archer }.count)
                        }
                        ForEach(session.state.soldiers) { soldier in
                            HStack {
                                Image(uiImage: MedievalArtCache.shared.uiImage("unit_\(soldier.kind.rawValue)_0"))
                                    .resizable()
                                    .frame(width: 22, height: 26)
                                Text(soldier.kind.polishName)
                                    .foregroundStyle(MedievalTheme.parchment)
                                Spacer()
                                Text("PD \(Int(soldier.experience))")
                                    .foregroundStyle(MedievalTheme.parchmentDim)
                            }
                        }
                    }

                    sectionCard("Obrona na własnej mapie") {
                        Text("Ustaw mury, bramy i wieże z menu Buduj. Żołnierzy możesz przypisać do wieży.")
                            .font(.caption)
                            .foregroundStyle(MedievalTheme.parchmentDim)
                        ForEach(session.state.soldiers) { soldier in
                            Menu {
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
                            } label: {
                                HStack {
                                    Image(systemName: "shield")
                                    Text("\(soldier.kind.polishName) #\(soldier.id)")
                                        .font(.caption.bold())
                                    Spacer()
                                    Image(systemName: "chevron.down")
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(MedievalTheme.royal.opacity(0.88))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(MedievalTheme.gold, lineWidth: 1.4)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
            }
            .background(MedievalSheetBackground())
            .navigationTitle("Baraki")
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

    private func sectionCard<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(MedievalTheme.gold)
            content()
        }
        .padding(12)
        .medievalPanel(corner: 14)
    }

    private func trainTile(_ unit: UnitKind, _ barracksID: Int, icon: String) -> some View {
        MedievalTileButton(title: unit.polishName, systemImage: icon, tint: MedievalTheme.goldSoft, fillsWidth: true) {
            if let error = session.engine.startTraining(barracksID: barracksID, unit: unit) {
                session.alertText = error
            }
            session.bump()
        }
    }
}

struct BuildingPanel: View {
    @EnvironmentObject var session: GameSession
    let building: Building
    var minimapClearance: CGFloat = 108
    @State private var confirmCancel = false
    @State private var confirmDemolish = false
    @State private var showInfo = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showInfo {
                infoDrawer
                    .padding(.trailing, minimapClearance)
            }
            compactBar
        }
        .confirmationDialog("Anulować budowę?", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("Anuluj budowę", role: .destructive) {
                session.engine.cancelConstruction(buildingID: building.id)
                session.bump()
            }
            Button("Wróć", role: .cancel) {}
        }
        .confirmationDialog("Wyburzyć budynek?", isPresented: $confirmDemolish, titleVisibility: .visible) {
            Button("Wyburz", role: .destructive) {
                _ = session.engine.demolish(buildingID: building.id)
                session.bump()
            }
            Button("Wróć", role: .cancel) {}
        }
        .onChange(of: building.id) { _, _ in
            showInfo = false
        }
        .id(building.id)
    }

    private var compactBar: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(uiImage: MedievalArtCache.shared.uiImage(building.kind == .wall ? "wall_15" : building.kind == .gate ? "bld_gate_h" : "bld_\(building.kind.rawValue)_r0"))
                .resizable()
                .scaledToFit()
                .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(building.kind.polishName) · poz. \(building.level)")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(MedievalTheme.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(summaryLine)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(MedievalTheme.parchment)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(minWidth: 92, maxWidth: 168, alignment: .leading)
            ScrollView(.horizontal, showsIndicators: false) {
                actionTiles
            }
            MedievalTileButton(title: "Zamknij", systemImage: "xmark", tint: MedievalTheme.crimson, compact: true, iconOnly: true) {
                session.selectedBuildingID = nil
                session.bump()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: 84, alignment: .leading)
        .medievalPanel(corner: 12)
    }

    private var infoDrawer: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text(detailStatusText)
                    .font(.caption)
                    .foregroundStyle(MedievalTheme.parchment)
                if building.phase == .active, let production = BuildingProduction.summary(for: building) {
                    Text(production.producesLine)
                    Text(production.needsLine)
                    Text(production.stockLine)
                    if let waiting = BuildingProduction.missingInputLine(for: building) {
                        Text(waiting)
                            .foregroundStyle(MedievalTheme.goldSoft)
                    }
                }
                if building.kind == .barracks, building.phase == .active {
                    barracksTrainingDetails
                }
                if let preview = Catalog.upgradePreview(for: building.kind, fromLevel: building.level), building.phase == .active {
                    Text("Ulepszenie na poziom \(preview.nextLevel)")
                        .font(.caption.bold())
                        .foregroundStyle(MedievalTheme.goldSoft)
                    ForEach(preview.lines, id: \.self) { line in
                        Text(line)
                    }
                }
            }
            .font(.caption2)
            .foregroundStyle(MedievalTheme.parchment)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 148)
        .padding(10)
        .medievalPanel(corner: 12)
    }

    private var actionTiles: some View {
        HStack(spacing: 6) {
            MedievalTileButton(
                title: "Info",
                systemImage: "info.circle.fill",
                tint: MedievalTheme.slate,
                selected: showInfo,
                compact: true
            ) {
                showInfo.toggle()
            }
            if building.phase == .constructing || building.phase == .upgrading {
                MedievalTileButton(title: "Kolejka", systemImage: "list.number", tint: MedievalTheme.goldSoft, compact: true) {
                    session.showBuildQueue = true
                }
                MedievalTileButton(title: "Anuluj", systemImage: "trash", tint: MedievalTheme.crimson, compact: true) {
                    confirmCancel = true
                }
            }
            if building.phase == .active && building.level < building.definition.maxLevel {
                MedievalTileButton(title: "Ulepsz", systemImage: "arrow.up.circle.fill", tint: MedievalTheme.moss, compact: true) {
                    _ = session.engine.upgrade(buildingID: building.id)
                    session.bump()
                }
            }
            if building.phase == .active && building.isWorkplace {
                MedievalTileButton(
                    title: building.isPaused ? "Wznów" : "Wstrzymaj",
                    systemImage: building.isPaused ? "play.fill" : "pause.fill",
                    tint: building.isPaused ? MedievalTheme.moss : MedievalTheme.wood,
                    compact: true
                ) {
                    session.toggleWorkplacePaused(building.id)
                }
            }
            if building.phase == .active && building.kind != .castle {
                MedievalTileButton(title: "Przesuń", systemImage: "arrow.up.and.down.and.arrow.left.and.right", tint: MedievalTheme.royal, compact: true) {
                    session.beginRelocate(building.id)
                }
            }
            if building.kind == .forester && building.phase == .active {
                MedievalTileButton(title: "Sadzenie", systemImage: "leaf.fill", tint: MedievalTheme.moss, compact: true) {
                    session.beginPlantingDesignation()
                }
            }
            if building.kind == .wheatFarm && building.phase == .active {
                MedievalTileButton(title: "Pole", systemImage: "leaf.fill", tint: MedievalTheme.goldSoft, compact: true) {
                    session.beginPlantingDesignation()
                }
            }
            if building.definition.recipes.count > 1 {
                ForEach(building.definition.recipes.indices, id: \.self) { index in
                    let recipe = building.definition.recipes[index]
                    let good = Catalog.recipeOutputGood(recipe)
                    MedievalTileButton(
                        title: Catalog.recipeButtonTitle(recipe),
                        systemImage: recipeSymbol(for: good),
                        assetIcon: good.map(recipeAssetIcon(for:)),
                        tint: MedievalTheme.goldSoft,
                        selected: building.recipeIndex == index,
                        compact: true
                    ) {
                        session.engine.setRecipe(buildingID: building.id, index: index)
                        session.bump()
                    }
                }
            }
            if building.kind == .barracks && building.phase == .active {
                barracksTrainTiles
            }
            if building.phase == .active && building.kind != .castle {
                MedievalTileButton(title: "Wyburz", systemImage: "hammer", tint: MedievalTheme.crimson, compact: true) {
                    confirmDemolish = true
                }
            }
        }
    }

    @ViewBuilder
    private var barracksTrainTiles: some View {
        if session.state.training.contains(where: { $0.barracksID == building.id }) {
            EmptyView()
        } else {
            MedievalTileButton(title: "Miecznik", systemImage: "shield.fill", tint: MedievalTheme.goldSoft, compact: true) {
                train(.swordsman)
            }
            MedievalTileButton(title: "Włócznik", systemImage: "arrow.up.forward", tint: MedievalTheme.goldSoft, compact: true) {
                train(.spearman)
            }
            MedievalTileButton(title: "Łucznik", systemImage: "scope", tint: MedievalTheme.goldSoft, compact: true) {
                train(.archer)
            }
        }
    }

    @ViewBuilder
    private var barracksTrainingDetails: some View {
        if let job = session.state.training.first(where: { $0.barracksID == building.id }) {
            Text("Szkolenie \(job.unit.polishName): \(Int(job.remaining)) s")
        } else {
            Text("Szkolenie: wybierz Miecznik, Włócznik albo Łucznik na pasku.")
        }
        Text("Limit wojskowy \(session.state.soldiers.count)/\(session.state.militaryCap)")
    }

    private func train(_ unit: UnitKind) {
        if let error = session.engine.startTraining(barracksID: building.id, unit: unit) {
            session.alertText = error
        }
        session.bump()
    }

    private var summaryLine: String {
        switch building.phase {
        case .constructing, .upgrading:
            if let wait = BuildingMapStatus.constructionWait(for: building, in: session.state) {
                return wait.polishLabel
            }
            return "Budowa \(Int(building.progress * 100))%"
        case .demolishing:
            return "Wyburzanie \(Int(building.progress * 100))%"
        case .active:
            if building.isPaused && building.isWorkplace {
                return "Wstrzymano · \(building.workerIDs.count) prac."
            }
            if building.kind == .barracks, let job = session.state.training.first(where: { $0.barracksID == building.id }) {
                return "Szkolenie \(job.unit.polishName)"
            }
            if let waiting = BuildingProduction.missingInputLine(for: building) {
                return waiting
            }
            return "\(building.workerIDs.count) prac. · Stan: \(building.inputBuffer.total + building.outputBuffer.total)"
        }
    }

    private var detailStatusText: String {
        switch building.phase {
        case .constructing, .upgrading:
            if let wait = BuildingMapStatus.constructionWait(for: building, in: session.state) {
                return "\(wait.polishLabel). Materiały: deski \(building.deliveredPlanks)/\(building.neededPlanks), kamień \(building.deliveredStone)/\(building.neededStone)."
            }
            return "Materiały: deski \(building.deliveredPlanks)/\(building.neededPlanks), kamień \(building.deliveredStone)/\(building.neededStone). Postęp \(Int(building.progress * 100))%."
        case .demolishing:
            return "Wyburzanie \(Int(building.progress * 100))%."
        case .active:
            if building.isPaused && building.isWorkplace {
                return "Wstrzymano. Pracownicy zwolnieni. Bufor \(building.inputBuffer.total)/\(building.outputBuffer.total)."
            }
            return "Pracownicy \(building.workerIDs.count). Bufor \(building.inputBuffer.total)/\(building.outputBuffer.total)."
        }
    }

    private func recipeAssetIcon(for good: Good) -> String {
        switch good {
        case .sword: return "icon_sword"
        case .spear: return "icon_spear"
        case .bow: return "icon_bow"
        case .arrows: return "icon_arrows"
        case .shield: return "icon_shield"
        case .armor: return "icon_armor"
        case .lightArmor: return "icon_lightArmor"
        default: return "icon_\(good.rawValue)"
        }
    }

    private func recipeSymbol(for good: Good?) -> String {
        switch good {
        case .sword: return "shield.lefthalf.filled"
        case .spear: return "line.diagonal"
        case .bow: return "arrow.up.right"
        case .arrows: return "arrow.up.forward"
        case .shield: return "shield.fill"
        case .armor: return "shield.checkered"
        case .lightArmor: return "shield"
        default: return "hammer.fill"
        }
    }
}

struct PathPanel: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        let inspection = session.selectedPathInspection
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(inspection?.polishName ?? "Ścieżka")
                        .font(.caption.bold())
                        .foregroundStyle(MedievalTheme.gold)
                    Text(speedText(inspection))
                        .font(.caption2)
                        .clashText()
                    if let inspection, inspection.canUpgrade {
                        Text("Ulepszenie: \(inspection.segmentTiles.count) pól · \(inspection.stoneCost) kamienia")
                            .font(.caption2)
                            .clashText()
                    } else if inspection?.surface == .stone {
                        Text("Ulepszanie zamku i budynków brukuje pobliskie ścieżki.")
                            .font(.caption2)
                            .clashText()
                    }
                }
                Spacer(minLength: 8)
                if inspection?.canUpgrade == true {
                    MedievalTileButton(title: "Ulepsz ścieżkę", systemImage: "arrow.up.circle.fill", tint: MedievalTheme.moss, compact: true) {
                        session.upgradeSelectedPath()
                    }
                }
                MedievalTileButton(title: "Zamknij", systemImage: "xmark", tint: MedievalTheme.crimson, compact: true, iconOnly: true) {
                    session.deselectPath()
                    session.bump()
                }
            }
        }
        .padding(10)
        .medievalPanel()
    }

    private func speedText(_ inspection: PathInspection?) -> String {
        guard let inspection else { return "Zaznaczona ścieżka" }
        if inspection.speedBonusPercent > 0 {
            return "Premia ruchu +\(inspection.speedBonusPercent)%"
        }
        return "Brak premii ruchu"
    }
}

struct SettingsView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss
    @State private var confirmNewGame = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    MedievalTileButton(title: "Zapisz teraz", systemImage: "square.and.arrow.down", tint: MedievalTheme.moss, fillsWidth: true) {
                        session.save()
                    }
                    MedievalTileButton(title: "Sterowanie prototypu", systemImage: "slider.horizontal.3", tint: MedievalTheme.royal, fillsWidth: true) {
                        session.showPrototype = true
                    }
                    MedievalTileButton(title: "Nowa gra", systemImage: "arrow.counterclockwise", tint: MedievalTheme.crimson, fillsWidth: true) {
                        confirmNewGame = true
                    }
                }
                .padding(16)
            }
            .background(MedievalSheetBackground())
            .navigationTitle("Ustawienia")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    MedievalTileButton(title: "Zamknij", systemImage: "xmark", tint: MedievalTheme.wood, compact: true) {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $session.showPrototype) { PrototypeControlsView() }
            .confirmationDialog("Zacząć nową grę?", isPresented: $confirmNewGame, titleVisibility: .visible) {
                Button("Nowa gra", role: .destructive) { session.newGame() }
                Button("Wróć", role: .cancel) {}
            }
        }
        .preferredColorScheme(.light)
        .tint(MedievalTheme.gold)
    }
}

struct PrototypeControlsView: View {
    @EnvironmentObject var session: GameSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Prędkość symulacji")
                        .font(.headline)
                        .foregroundStyle(MedievalTheme.gold)
                    HStack(spacing: 8) {
                        speedTile("1×", 1)
                        speedTile("10×", 10)
                        speedTile("60×", 60)
                    }
                    Text("Skok offline")
                        .font(.headline)
                        .foregroundStyle(MedievalTheme.gold)
                    HStack(spacing: 8) {
                        MedievalTileButton(title: "+1 h", systemImage: "clock", tint: MedievalTheme.goldSoft, fillsWidth: true) {
                            session.skipHours(1)
                        }
                        MedievalTileButton(title: "+6 h", systemImage: "sun.max.fill", tint: MedievalTheme.goldSoft, fillsWidth: true) {
                            session.skipHours(6)
                        }
                        MedievalTileButton(title: "+24 h", systemImage: "clock.arrow.circlepath", tint: MedievalTheme.royal, fillsWidth: true) {
                            session.skipHours(24)
                        }
                    }
                    .disabled(session.isCatchingUp || session.isSkippingTime)
                }
                .padding(16)
            }
            .background(MedievalSheetBackground())
            .navigationTitle("Prototyp")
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

    private func speedTile(_ title: String, _ speed: Double) -> some View {
        MedievalTileButton(
            title: title,
            systemImage: "gauge.with.dots.needle.67percent",
            tint: MedievalTheme.goldSoft,
            selected: session.state.simulationSpeed == speed,
            fillsWidth: true
        ) {
            session.engine.setSimulationSpeed(speed)
            session.bump()
        }
    }
}
