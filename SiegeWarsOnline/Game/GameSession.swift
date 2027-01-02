import Foundation
import SiegeWarsCore
import SwiftUI

@MainActor
final class GameSession: ObservableObject {
    @Published var revision: Int = 0
    @Published var selectedBuildingID: Int?
    @Published var placingKind: BuildingKind?
    @Published var placingRotation: Int = 0
    /// Live ghost origin. Unpublished so a finger tile move cannot rebuild SwiftUI.
    var previewOrigin: GridPoint?
    var wallLineStart: GridPoint?
    var wallLineEnd: GridPoint?
    var wallLineAwaitingEnd = false
    @Published var layoutEditMode = false
    @Published var relocatingBuildingID: Int?
    @Published var relocatingRotation: Int = 0
    var draggingBuilding = false
    var dragGrabOffset = GridPoint(0, 0)
    @Published var selectedFieldUnitID: Int?
    @Published var selectedHunterID: Int?
    @Published var selectedPersonID: Int?
    @Published var selectedSoldierID: Int?
    @Published var selectedPathTile: GridPoint?
    @Published var waypoint: GridPoint?
    @Published var designatingPlantingZone = false
    @Published var inspectedDeposit: GridPoint?
    @Published var cameraCenterTile = GridPoint(50, 50)
    /// Thumbstick values stay unpublished so scout steering cannot rebuild SwiftUI.
    var scoutStickX: Double = 0
    var scoutStickY: Double = 0
    var scoutCameraYaw: Double = Camera3DMath.defaultYaw
    var cameraPose = Camera3DMath.Pose(focusX: 150, focusZ: 150, distance: Camera3DMath.defaultDistance, yaw: Camera3DMath.defaultYaw, pitchDegrees: Camera3DMath.defaultPitchDegrees)
    var cameraViewSize = CGSize(width: 844, height: 390)
    /// Consumed by the 3D canvas. Kept unpublished so clearing it in `updateUIView`
    /// cannot retrigger SwiftUI and freeze launch on a black first frame.
    var pendingCameraTile: GridPoint?
    var cameraOverrideUntil = Date.distantPast
    @Published var queueScrollActive = false
    private var lastHUDPublish = Date.distantPast
    private var lastQueuePublish = Date.distantPast
    private var lastHUDFingerprint = ""
    @Published var queueRows: [BuildQueueRow] = []
    /// Placement chrome. Unpublished; `placementChromeRevision` notifies SwiftUI
    /// only when confirm validity, hint, or wall summary actually change.
    var placementHint: String?
    @Published var placementChromeRevision: Int = 0
    private var cachedChromeValid: Bool?
    private var cachedChromeHint: String?
    private var cachedChromeSummary = ""
    @Published var showBuildMenu = false
    @Published var showBuildQueue = false
    @Published var showWarehouse = false
    @Published var warehouseShowsStatistics = false
    @Published var showBarracks = false
    @Published var showSettings = false
    @Published var showPrototype = false
    @Published var showAttack = false
    @Published var alertText: String?
    @Published var isCatchingUp = false
    @Published var isSkippingTime = false
    private var didBootstrap = false
    private let saveQueue = DispatchQueue(label: "siegewars.save", qos: .utility)
    private var saveInFlight = false
    private var saveQueued = false
    private var cachedWallOccupancy: Set<GridPoint>?
    private var cachedWallOccupancyBuildingCount = -1
    private var cachedWallLinePlan: WallLine.Plan?
    private var cachedWallLinePlanStart: GridPoint?
    private var cachedWallLinePlanEnd: GridPoint?
    private var cachedWallLinePlanBuildingCount = -1
    private var cachedPlacementOccupancy: Set<GridPoint>?
    private var cachedPlacementOccupancyKey = ""
    private var cachedPlacementExcludeID: Int?
    private var cachedPreviewValid: Bool?
    private var cachedPreviewKey = ""

    let engine = GameEngine()
    private var timer: Timer?
    private var lastTick = Date()

    var state: GameState { engine.state }

    init() {
        load()
        beginCastlePreviewIfNeeded()
        refreshQueueRowsIfNeeded(force: true)
    }

    func bootstrapIfNeeded() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        isCatchingUp = true
        let snapshot = engine.state
        let now = Date()
        let updated = await Task.detached(priority: .userInitiated) {
            let worker = GameEngine(state: snapshot)
            worker.applyOfflineCatchUp(now: now)
            return worker.state
        }.value
        engine.replaceState(updated)
        isCatchingUp = false
        save()
        startLoop()
    }

    func skipHours(_ hours: Double) {
        guard !isCatchingUp, !isSkippingTime else { return }
        isSkippingTime = true
        isCatchingUp = true
        timer?.invalidate()
        timer = nil
        let snapshot = engine.state
        Task { @MainActor in
            let updated = await Task.detached(priority: .userInitiated) {
                let worker = GameEngine(state: snapshot)
                worker.skipOffline(hours: hours)
                return worker.state
            }.value
            self.engine.replaceState(updated)
            self.isSkippingTime = false
            self.isCatchingUp = false
            self.bump()
            self.startLoop()
        }
    }

    func startLoop() {
        timer?.invalidate()
        lastTick = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }

    func tick() {
        guard !isCatchingUp, !isSkippingTime else { return }
        let now = Date()
        let delta = now.timeIntervalSince(lastTick)
        lastTick = now
        engine.tick(realDelta: min(delta, 1.0))
        if engine.battle?.finished == true {
            _ = engine.finishBattleIfNeeded()
        }
        clearWaypointIfArrived()
        if layoutEditMode, engine.isEnemyWaveActive {
            exitLayoutEdit()
            alertText = "Nie można przesuwać budynków podczas ataku wroga."
        }
        let nowStamp = Date()
        if nowStamp.timeIntervalSince(lastHUDPublish) >= 0.33 {
            lastHUDPublish = nowStamp
            publishHUDIfChanged()
        }
        refreshQueueRowsIfNeeded(force: false)
        if engine.state.tick % 20 == 0 {
            save()
        }
    }

    func openCastlePanel(statistics: Bool = false) {
        warehouseShowsStatistics = statistics
        showWarehouse = true
    }

    func bump() {
        invalidatePlacementCache()
        invalidateWallLineCache()
        revision += 1
        lastHUDPublish = Date()
        lastHUDFingerprint = hudFingerprint()
        refreshQueueRowsIfNeeded(force: true)
        save()
    }

    private func publishHUDIfChanged() {
        let fingerprint = hudFingerprint()
        guard fingerprint != lastHUDFingerprint else { return }
        lastHUDFingerprint = fingerprint
        revision += 1
    }

    /// HUD / inspector / scout-battle chrome. Unit world positions stay out so
    /// walking villagers cannot rebuild SwiftUI; the minimap uses TimelineView.
    private func hudFingerprint() -> String {
        let state = engine.state
        var parts: [String] = [
            DayNightCycle.clockText(gameTime: state.gameTime),
            DayNightCycle.villageDayText(ageSeconds: state.villageAgeSeconds),
            "\(state.castleStorage.amount(of: .planks))",
            "\(state.castleStorage.amount(of: .stone))",
            "\(state.castleStorage.amount(of: .bread))",
            "\(state.castleStorage.amount(of: .meat))",
            "\(state.castleStorage.amount(of: .fish))",
            "\(state.assignedWorkerCount)/\(state.people.count)",
            "\(state.soldiers.count)/\(state.militaryCap)",
            "\(state.treasury)",
            "\(state.progress.level)",
            "\(state.progress.sp)",
            "\(state.phase.rawValue)",
            "warn:\(VillageLaborStatus.showsNoFreeCarriersWarning(in: state))",
            "tut:\(state.tutorial.dismissed):\(state.tutorial.step)",
            "layout:\(layoutEditMode)",
            "selB:\(selectedBuildingID ?? -1)",
            "selU:\(selectedFieldUnitID ?? -1):\(selectedHunterID ?? -1):\(selectedPersonID ?? -1):\(selectedSoldierID ?? -1)"
        ]
        if let id = selectedBuildingID, let building = state.building(id: id) {
            parts.append("b:\(building.phase.rawValue):\(building.level):\(Int(building.progress * 20)):\(building.deliveredPlanks):\(building.deliveredStone):\(building.isPaused):\(building.recipeIndex):\(building.workerIDs.count)")
        }
        if let scout = engine.scout {
            parts.append("scout:\(scout.revealed.count):\(scout.fog.exploredCount):\(scout.hiddenInForest):\(scout.caught):\(scout.stealth):\(Int(scout.reconCooldown * 4)):\(Int(scout.dashCooldown * 4))")
        }
        if let battle = engine.battle {
            parts.append("battle:\(Int(BattleEngine.destructionPercent(battle))):\(battle.finished):\(battle.selectedIDs.count)")
        }
        return parts.joined(separator: "|")
    }

    func refreshQueueRowsIfNeeded(force: Bool) {
        if queueScrollActive && !force { return }
        let nowStamp = Date()
        if !force, nowStamp.timeIntervalSince(lastQueuePublish) < 0.35 { return }
        lastQueuePublish = nowStamp
        let queue = engine.buildQueue()
        let rows = queue.enumerated().map { index, building in
            BuildQueueRow(
                id: building.id,
                index: index,
                kind: building.kind,
                phase: building.phase,
                deliveredPlanks: building.deliveredPlanks,
                neededPlanks: building.neededPlanks,
                deliveredStone: building.deliveredStone,
                neededStone: building.neededStone,
                progress: building.progress,
                isFirst: index == 0,
                isLast: index + 1 == queue.count,
                waitLabel: BuildingMapStatus.constructionWait(for: building, in: engine.state)?.polishLabel
            )
        }
        if rows != queueRows {
            queueRows = rows
        }
    }

    func jumpCamera(to tile: GridPoint) {
        pendingCameraTile = tile
        cameraCenterTile = tile
        cameraOverrideUntil = Date().addingTimeInterval(2.4)
        revision += 1
    }

    func consumeCameraJump() -> GridPoint? {
        guard let tile = pendingCameraTile else { return nil }
        pendingCameraTile = nil
        return tile
    }

    func reroll() {
        engine.rerollMap()
        bump()
    }

    func tapTile(_ point: GridPoint) {
        if state.phase == .mapSelect {
            if previewOrigin == nil {
                previewOrigin = point
            }
            placingKind = .castle
            publishPlacementChromeIfNeeded(force: true)
            return
        }

        if designatingPlantingZone, let buildingID = selectedBuildingID {
            if engine.setPlantingZone(buildingID: buildingID, center: point) {
                designatingPlantingZone = false
                bump()
            } else {
                alertText = state.building(id: buildingID)?.kind == .wheatFarm
                    ? "Wskaż pole, na którym rolnik ma siać pszenicę."
                    : "Wskaż pole, na którym leśniczy ma sadzić las."
            }
            return
        }

        if layoutEditMode {
            handleLayoutTap(point)
            return
        }

        if placingKind == .wall {
            tapWallLine(point)
            return
        }

        if placingKind != nil {
            return
        }

        let target = VillageSelection.resolve(tile: point, state: state)

        if case .fieldUnit(let id) = target {
            selectFieldUnit(id)
            bump()
            return
        }

        if case .hunter(let id) = target {
            selectHunter(id)
            bump()
            return
        }

        if let unitID = selectedFieldUnitID {
            if let resolved = engine.commandFieldUnit(id: unitID, to: point) {
                waypoint = resolved
                bump()
                return
            }
        }

        if let hunterID = selectedHunterID {
            if let resolved = engine.commandHunter(id: hunterID, to: point) {
                waypoint = resolved
                bump()
                return
            }
        }

        switch target {
        case .person(let id):
            selectPerson(id)
            bump()
            return
        case .soldier(let id):
            selectSoldier(id)
            bump()
            return
        default:
            break
        }

        if let deposit = engine.state.map.terrain(at: point).depositKind {
            inspectedDeposit = point
            placementHint = "\(deposit.polishName)"
            publishPlacementChromeIfNeeded(force: true)
        } else {
            inspectedDeposit = nil
        }

        switch target {
        case .building(let id):
            selectedBuildingID = id
            selectedPathTile = nil
            deselectUnits(keepWaypoint: false)
        case .path(let pathTile):
            selectedPathTile = pathTile
            selectedBuildingID = nil
            deselectUnits(keepWaypoint: false)
        default:
            selectedBuildingID = nil
            selectedPathTile = nil
            if !hasSelectedMovableUnit {
                deselectUnits(keepWaypoint: false)
            }
        }
        bump()
    }

    var selectedPathInspection: PathInspection? {
        guard let tile = selectedPathTile else { return nil }
        return engine.inspectPath(at: tile)
    }

    func deselectPath() {
        selectedPathTile = nil
    }

    func upgradeSelectedPath() {
        guard let tile = selectedPathTile else { return }
        _ = engine.upgradePath(at: tile)
        if engine.inspectPath(at: tile) == nil {
            selectedPathTile = nil
        }
        bump()
    }

    var hasSelectedUnit: Bool {
        selectedFieldUnitID != nil || selectedHunterID != nil || selectedPersonID != nil || selectedSoldierID != nil
    }

    var hasSelectedMovableUnit: Bool {
        selectedFieldUnitID != nil || selectedHunterID != nil
    }

    var selectedUnitInspection: UnitInspection? {
        if let id = selectedFieldUnitID, let unit = state.fieldUnit(id: id) {
            return UnitInspectionBuilder.fieldUnit(unit, hiddenInForest: engine.scoutIsHidden(unit))
        }
        if let id = selectedHunterID ?? selectedPersonID, let person = state.people.first(where: { $0.id == id }) {
            return UnitInspectionBuilder.person(person, state: state)
        }
        if let id = selectedSoldierID, let soldier = state.soldiers.first(where: { $0.id == id }) {
            return UnitInspectionBuilder.soldier(soldier)
        }
        return nil
    }

    func deselectUnits(keepWaypoint: Bool = false) {
        selectedFieldUnitID = nil
        selectedHunterID = nil
        selectedPersonID = nil
        selectedSoldierID = nil
        if !keepWaypoint {
            waypoint = nil
        }
    }

    private func selectFieldUnit(_ id: Int) {
        selectedFieldUnitID = id
        selectedHunterID = nil
        selectedPersonID = nil
        selectedSoldierID = nil
        selectedBuildingID = nil
        selectedPathTile = nil
        waypoint = nil
    }

    private func selectHunter(_ id: Int) {
        selectedHunterID = id
        selectedPersonID = id
        selectedFieldUnitID = nil
        selectedSoldierID = nil
        selectedBuildingID = nil
        selectedPathTile = nil
        waypoint = nil
    }

    private func selectPerson(_ id: Int) {
        selectedPersonID = id
        selectedHunterID = nil
        selectedFieldUnitID = nil
        selectedSoldierID = nil
        selectedBuildingID = nil
        selectedPathTile = nil
        waypoint = nil
    }

    private func selectSoldier(_ id: Int) {
        selectedSoldierID = id
        selectedFieldUnitID = nil
        selectedHunterID = nil
        selectedPersonID = nil
        selectedBuildingID = nil
        selectedPathTile = nil
        waypoint = nil
    }

    private func clearWaypointIfArrived() {
        guard let waypoint else { return }
        if let id = selectedFieldUnitID, let unit = state.fieldUnit(id: id) {
            if unit.destination == nil, hypot(unit.x - Double(waypoint.x), unit.y - Double(waypoint.y)) <= 0.9 {
                self.waypoint = nil
            }
            return
        }
        if let id = selectedHunterID, let hunter = state.people.first(where: { $0.id == id }) {
            if state.hunterOrders[id] == nil, hypot(hunter.x - Double(waypoint.x), hunter.y - Double(waypoint.y)) <= 0.9 {
                self.waypoint = nil
            }
            return
        }
        if !hasSelectedMovableUnit {
            self.waypoint = nil
        }
    }

    func fieldUnit(near point: GridPoint) -> FieldUnit? {
        state.fieldUnits.min { lhs, rhs in
            hypot(lhs.x - Double(point.x), lhs.y - Double(point.y))
                < hypot(rhs.x - Double(point.x), rhs.y - Double(point.y))
        }.flatMap { unit in
            hypot(unit.x - Double(point.x), unit.y - Double(point.y)) <= 1.35 ? unit : nil
        }
    }

    func person(near point: GridPoint) -> Person? {
        let visible = state.people.filter { person in
            person.buildingID != nil
                || person.profession == .hunter
                || state.carrierTasks.contains { $0.personID == person.id }
        }
        return visible.min { lhs, rhs in
            hypot(lhs.x - Double(point.x), lhs.y - Double(point.y))
                < hypot(rhs.x - Double(point.x), rhs.y - Double(point.y))
        }.flatMap { person in
            hypot(person.x - Double(point.x), person.y - Double(point.y)) <= 1.35 ? person : nil
        }
    }

    func soldier(near point: GridPoint) -> Soldier? {
        guard let castle = state.castle else { return nil }
        return state.soldiers.enumerated().compactMap { index, soldier -> (Soldier, Double)? in
            let gx: Double
            let gy: Double
            if let defenseID = soldier.assignedDefenseBuildingID, let defense = state.building(id: defenseID) {
                gx = Double(defense.origin.x)
                gy = Double(defense.origin.y)
            } else {
                let col = index % 6
                let row = index / 6
                gx = Double(castle.origin.x + 1 + col)
                gy = Double(castle.origin.y - 1 - row)
            }
            let distance = hypot(gx - Double(point.x), gy - Double(point.y))
            return distance <= 1.45 ? (soldier, distance) : nil
        }.min { $0.1 < $1.1 }?.0
    }

    func hunter(near point: GridPoint) -> Person? {
        state.people.filter { $0.profession == .hunter }.min { lhs, rhs in
            hypot(lhs.x - Double(point.x), lhs.y - Double(point.y))
                < hypot(rhs.x - Double(point.x), rhs.y - Double(point.y))
        }.flatMap { hunter in
            hypot(hunter.x - Double(point.x), hunter.y - Double(point.y)) <= 1.45 ? hunter : nil
        }
    }

    func updatePreview(_ point: GridPoint) {
        previewOrigin = point
        publishPlacementChromeIfNeeded()
    }

    func rotatePlacement() {
        if layoutEditMode, relocatingBuildingID != nil {
            relocatingRotation = (relocatingRotation + 1) % 4
        } else {
            placingRotation = (placingRotation + 1) % 4
        }
        publishPlacementChromeIfNeeded(force: true)
    }

    func beginPlace(_ kind: BuildingKind) {
        exitLayoutEdit()
        placingKind = kind
        placingRotation = 0
        showBuildMenu = false
        deselectUnits()
        wallLineStart = nil
        wallLineEnd = nil
        wallLineAwaitingEnd = false
        let draft = PlacementFlow.beginConstruct(kind: kind, cameraTile: cameraCenterTile, state: state)
        previewOrigin = draft.origin
        if kind == .wall {
            wallLineStart = draft.origin
            wallLineEnd = draft.origin
            wallLineAwaitingEnd = true
            invalidateWallLineCache()
            placementHint = "Wskaż początek muru, potem koniec. Możesz też przeciągnąć linię."
        } else if let deposit = DepositKind.matching(building: kind) {
            let tiles = Deposits.highlightTiles(for: kind, on: state.map)
            if tiles.isEmpty {
                placementHint = "Brak złóż: \(deposit.polishName)."
            } else if let hint = Deposits.directionHint(of: deposit, from: cameraCenterTile, on: state.map) {
                placementHint = hint
            }
        } else {
            placementHint = nil
        }
        publishPlacementChromeIfNeeded(force: true)
    }

    var wallLinePlan: WallLine.Plan? {
        guard placingKind == .wall, let start = wallLineStart ?? previewOrigin else { return nil }
        let end = wallLineEnd ?? start
        if let cached = cachedWallLinePlan,
           cachedWallLinePlanStart == start,
           cachedWallLinePlanEnd == end,
           cachedWallLinePlanBuildingCount == state.buildings.count {
            return cached
        }
        let plan = WallLine.plan(from: start, to: end, state: state, occupied: wallOccupancy())
        cachedWallLinePlan = plan
        cachedWallLinePlanStart = start
        cachedWallLinePlanEnd = end
        cachedWallLinePlanBuildingCount = state.buildings.count
        return plan
    }

    func tapWallLine(_ point: GridPoint) {
        if wallLineStart == nil || !wallLineAwaitingEnd {
            wallLineStart = point
            wallLineEnd = point
            previewOrigin = point
            wallLineAwaitingEnd = true
            placementHint = "Wskaż koniec muru albo przeciągnij linię."
        } else if wallLineEnd == point {
            wallLineAwaitingEnd = false
            return
        } else {
            wallLineEnd = point
            previewOrigin = wallLineStart
            wallLineAwaitingEnd = false
            placementHint = wallLineSummary
        }
        publishPlacementChromeIfNeeded()
    }

    func beginWallLineDrag(at point: GridPoint) {
        if wallLineStart == point, wallLineEnd == point, wallLineAwaitingEnd {
            draggingBuilding = true
            return
        }
        wallLineStart = point
        wallLineEnd = point
        previewOrigin = point
        wallLineAwaitingEnd = true
        placementHint = "Przeciągnij do końca muru."
        publishPlacementChromeIfNeeded()
    }

    func dragWallLine(to point: GridPoint) {
        guard placingKind == .wall else { return }
        if wallLineStart == nil {
            beginWallLineDrag(at: point)
            return
        }
        if wallLineEnd == point { return }
        wallLineEnd = point
        previewOrigin = wallLineStart
        wallLineAwaitingEnd = true
        placementHint = wallLineSummary
        publishPlacementChromeIfNeeded()
    }

    func endWallLineDrag() {
        wallLineAwaitingEnd = false
        placementHint = wallLineSummary
        publishPlacementChromeIfNeeded()
    }

    var wallLineSummary: String {
        guard let plan = wallLinePlan else { return "Wskaż początek i koniec muru." }
        if plan.segmentCount == 0 {
            return "Brak wolnych pól na tej linii."
        }
        var parts = ["\(plan.segmentCount) odc. muru"]
        if plan.neededStone > 0 {
            parts.append("\(plan.neededStone) kamienia")
        }
        if plan.neededPlanks > 0 {
            parts.append("\(plan.neededPlanks) desek")
        }
        if !plan.blockedTiles.isEmpty {
            parts.append("\(plan.blockedTiles.count) zajętych")
        }
        if !plan.hasEnoughStone(in: state) {
            parts.append("za mało kamienia")
        }
        return parts.joined(separator: " · ")
    }

    func beginCastlePreviewIfNeeded() {
        guard state.phase == .mapSelect else { return }
        placingKind = .castle
        placingRotation = 0
        if previewOrigin == nil {
            previewOrigin = PlacementFlow.beginConstruct(kind: .castle, cameraTile: cameraCenterTile, state: state).origin
        }
        publishPlacementChromeIfNeeded()
    }

    var placementPreviewIsValid: Bool {
        guard let origin = previewOrigin else { return false }
        let previewKey = [
            state.occupancySignature,
            "\(origin.x),\(origin.y)",
            "\(placingKind?.rawValue ?? "-")",
            "\(placingRotation)",
            "\(relocatingBuildingID ?? -1)",
            "\(relocatingRotation)",
            "\(layoutEditMode)",
            "\(state.phase == .mapSelect)"
        ].joined(separator: "|")
        if cachedPreviewKey == previewKey, let cachedPreviewValid {
            return cachedPreviewValid
        }
        let valid: Bool
        if layoutEditMode, let building = relocatingBuilding {
            valid = Relocation.validate(
                building: building,
                origin: origin,
                rotation: relocatingRotation,
                state: state,
                occupied: placementOccupancy(excluding: building.id)
            ) == nil && engine.canEditVillageLayout()
        } else {
            let kind = placingKind ?? (state.phase == .mapSelect ? .castle : nil)
            guard let kind else { return false }
            if kind == .wall {
                valid = wallLinePlan?.canConfirm(in: state) == true
            } else {
                valid = Placement.validate(
                    kind: kind,
                    origin: origin,
                    rotation: kind == .castle ? 0 : placingRotation,
                    state: state,
                    occupied: placementOccupancy()
                ) == nil
            }
        }
        cachedPreviewKey = previewKey
        cachedPreviewValid = valid
        return valid
    }

    /// Publishes HUD chrome only when confirm validity, hint, or wall cost text change.
    func publishPlacementChromeIfNeeded(force: Bool = false) {
        let active = placingKind != nil || relocatingBuildingID != nil || state.phase == .mapSelect
        let valid = active ? placementPreviewIsValid : false
        let summary = placingKind == .wall ? wallLineSummary : ""
        if !force,
           cachedChromeValid == valid,
           cachedChromeHint == placementHint,
           cachedChromeSummary == summary {
            return
        }
        cachedChromeValid = valid
        cachedChromeHint = placementHint
        cachedChromeSummary = summary
        placementChromeRevision += 1
    }

    func confirmPlacement() {
        if state.phase == .mapSelect {
            guard let origin = previewOrigin else { return }
            if engine.placeCastle(at: origin) == nil {
                placingKind = nil
                previewOrigin = nil
                bump()
            } else {
                alertText = "Tu nie można postawić zamku. Wybierz równinę 6×6."
            }
            return
        }
        if layoutEditMode {
            confirmRelocation()
            return
        }
        guard let kind = placingKind, let origin = previewOrigin else { return }
        if kind == .wall {
            let start = wallLineStart ?? origin
            let end = wallLineEnd ?? start
            if let error = engine.placeWallLine(from: start, to: end) {
                alertText = polish(error)
                publishPlacementChromeIfNeeded(force: true)
            } else {
                clearPlacement()
                bump()
            }
            return
        }
        if let error = engine.placeBuilding(kind: kind, origin: origin, rotation: placingRotation) {
            alertText = polish(error)
            publishPlacementChromeIfNeeded(force: true)
        } else {
            clearPlacement()
            bump()
        }
    }

    private func clearPlacement() {
        placingKind = nil
        previewOrigin = nil
        placementHint = nil
        wallLineStart = nil
        wallLineEnd = nil
        wallLineAwaitingEnd = false
        draggingBuilding = false
        invalidateWallLineCache()
        invalidatePlacementCache()
        cachedChromeValid = nil
        cachedChromeHint = nil
        cachedChromeSummary = ""
        placementChromeRevision += 1
    }

    private func wallOccupancy() -> Set<GridPoint> {
        if let cachedWallOccupancy, cachedWallOccupancyBuildingCount == state.buildings.count {
            return cachedWallOccupancy
        }
        let occupied = state.occupiedTiles()
        cachedWallOccupancy = occupied
        cachedWallOccupancyBuildingCount = state.buildings.count
        return occupied
    }

    private func invalidateWallLineCache() {
        cachedWallOccupancy = nil
        cachedWallOccupancyBuildingCount = -1
        cachedWallLinePlan = nil
        cachedWallLinePlanStart = nil
        cachedWallLinePlanEnd = nil
        cachedWallLinePlanBuildingCount = -1
    }

    private func placementOccupancy(excluding buildingID: Int? = nil) -> Set<GridPoint> {
        let key = state.occupancySignature
        if cachedPlacementOccupancyKey == key,
           cachedPlacementExcludeID == buildingID,
           let cachedPlacementOccupancy {
            return cachedPlacementOccupancy
        }
        let occupied = state.occupiedTiles(excludingBuildingID: buildingID)
        cachedPlacementOccupancy = occupied
        cachedPlacementOccupancyKey = key
        cachedPlacementExcludeID = buildingID
        return occupied
    }

    private func invalidatePlacementCache() {
        cachedPlacementOccupancy = nil
        cachedPlacementOccupancyKey = ""
        cachedPlacementExcludeID = nil
        cachedPreviewValid = nil
        cachedPreviewKey = ""
    }

    func cancelPlacement() {
        if layoutEditMode {
            cancelRelocation()
            return
        }
        if state.phase == .mapSelect {
            previewOrigin = PlacementFlow.beginConstruct(kind: .castle, cameraTile: cameraCenterTile, state: state).origin
            publishPlacementChromeIfNeeded(force: true)
            return
        }
        clearPlacement()
        revision += 1
    }

    func toggleScoutStealth() {
        guard let id = selectedFieldUnitID else { return }
        engine.toggleScoutStealth(id: id)
        bump()
    }

    func beginPlantingDesignation() {
        guard let id = selectedBuildingID, let kind = state.building(id: id)?.kind, kind == .forester || kind == .wheatFarm else { return }
        designatingPlantingZone = true
        placementHint = kind == .wheatFarm ? "Wskaż środek pola pszenicy." : "Wskaż środek obszaru sadzenia."
        publishPlacementChromeIfNeeded(force: true)
        revision += 1
    }

    func toggleLayoutEdit() {
        if layoutEditMode {
            exitLayoutEdit()
            bump()
            return
        }
        if let reason = engine.layoutEditBlockReason() {
            alertText = reason
            return
        }
        clearPlacement()
        selectedBuildingID = nil
        relocatingBuildingID = nil
        draggingBuilding = false
        layoutEditMode = true
        bump()
    }

    func exitLayoutEdit() {
        layoutEditMode = false
        relocatingBuildingID = nil
        relocatingRotation = 0
        previewOrigin = nil
        selectedBuildingID = nil
        draggingBuilding = false
    }

    func cancelRelocation() {
        relocatingBuildingID = nil
        relocatingRotation = 0
        previewOrigin = nil
        selectedBuildingID = nil
        draggingBuilding = false
        publishPlacementChromeIfNeeded(force: true)
    }

    func beginRelocate(_ buildingID: Int) {
        if let reason = engine.layoutEditBlockReason() {
            alertText = reason
            return
        }
        guard let building = state.building(id: buildingID) else { return }
        placingKind = nil
        layoutEditMode = true
        relocatingBuildingID = buildingID
        relocatingRotation = building.rotation
        previewOrigin = building.origin
        selectedBuildingID = buildingID
        bump()
    }

    func confirmRelocation() {
        guard layoutEditMode, let buildingID = relocatingBuildingID, let origin = previewOrigin else { return }
        if let error = engine.moveBuilding(id: buildingID, to: origin, rotation: relocatingRotation) {
            alertText = polish(error)
            publishPlacementChromeIfNeeded(force: true)
            return
        }
        relocatingBuildingID = nil
        relocatingRotation = 0
        previewOrigin = nil
        selectedBuildingID = nil
        draggingBuilding = false
        bump()
    }

    var relocatingBuilding: Building? {
        guard let relocatingBuildingID else { return nil }
        return state.building(id: relocatingBuildingID)
    }

    var relocationPreviewIsValid: Bool {
        placementPreviewIsValid
    }

    private func handleLayoutTap(_ point: GridPoint) {
        if let reason = engine.layoutEditBlockReason() {
            alertText = reason
            exitLayoutEdit()
            bump()
            return
        }

        if relocatingBuildingID != nil {
            return
        }

        if let building = state.building(at: point) {
            relocatingBuildingID = building.id
            relocatingRotation = building.rotation
            previewOrigin = building.origin
            selectedBuildingID = building.id
        } else {
            selectedBuildingID = nil
        }
        bump()
    }

    func beginBuildingDrag(fingerTile: GridPoint, hitBuildingID: Int?) {
        if placingKind == .wall {
            beginWallLineDrag(at: fingerTile)
            draggingBuilding = true
            return
        }
        if layoutEditMode, relocatingBuildingID == nil, let hitBuildingID {
            beginRelocate(hitBuildingID)
        }
        guard let origin = previewOrigin, ghostIsMovable else { return }
        draggingBuilding = true
        dragGrabOffset = PlacementFlow.grabOffset(origin: origin, finger: fingerTile)
        publishPlacementChromeIfNeeded()
    }

    func dragBuilding(to fingerTile: GridPoint) {
        if placingKind == .wall {
            dragWallLine(to: fingerTile)
            return
        }
        guard draggingBuilding, ghostIsMovable else { return }
        let origin = PlacementFlow.origin(finger: fingerTile, grabOffset: dragGrabOffset)
        if previewOrigin == origin { return }
        previewOrigin = origin
        publishPlacementChromeIfNeeded()
    }

    func endBuildingDrag() {
        if placingKind == .wall {
            draggingBuilding = false
            endWallLineDrag()
            return
        }
        draggingBuilding = false
        publishPlacementChromeIfNeeded()
    }

    var ghostIsMovable: Bool {
        placingKind != nil || state.phase == .mapSelect || relocatingBuildingID != nil
    }

    func ghostContains(tile: GridPoint) -> Bool {
        guard let origin = previewOrigin else { return false }
        if layoutEditMode, let building = relocatingBuilding {
            return PlacementFlow.footprintContains(
                kind: building.kind,
                origin: origin,
                rotation: relocatingRotation,
                tile: tile
            )
        }
        let kind = placingKind ?? (state.phase == .mapSelect ? .castle : nil)
        guard let kind else { return false }
        if kind == .wall, let plan = wallLinePlan {
            return plan.tiles.contains(tile)
        }
        return PlacementFlow.footprintContains(
            kind: kind,
            origin: origin,
            rotation: kind == .castle ? 0 : placingRotation,
            tile: tile
        )
    }

    func save() {
        if saveInFlight {
            saveQueued = true
            return
        }
        saveInFlight = true
        let snapshot = engine.state
        let url = saveURL()
        saveQueue.async { [weak self] in
            do {
                let data = try Persistence.encode(snapshot)
                try data.write(to: url, options: .atomic)
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.engine.markSaved()
                    self.saveInFlight = false
                    if self.saveQueued {
                        self.saveQueued = false
                        self.save()
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self?.alertText = "Nie udało się zapisać gry."
                    self?.saveInFlight = false
                }
            }
        }
    }

    func load() {
        let url = saveURL()
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let data = try Data(contentsOf: url)
            try engine.importJSON(data)
        } catch {
            alertText = "Nie udało się wczytać zapisu. Nowa gra."
        }
    }

    func newGame() {
        engine.replaceState(.newGame())
        exitLayoutEdit()
        clearPlacement()
        deselectUnits()
        selectedPathTile = nil
        waypoint = nil
        designatingPlantingZone = false
        beginCastlePreviewIfNeeded()
        bump()
    }

    private func saveURL() -> URL {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return folder.appendingPathComponent("siegewars-save.json")
    }

    private func polish(_ error: PlacementError) -> String {
        switch error {
        case .outOfBounds: return "Poza mapą."
        case .occupied: return "Pole zajęte."
        case .invalidTerrain: return "Zły teren lub brak źródła surowca w pobliżu."
        case .castleAlreadyPlaced: return "Zamek już stoi."
        case .castleRequired: return "Najpierw postaw zamek."
        case .uniqueBuilding: return "Ten budynek już istnieje."
        case .insufficientResources: return "Za mało surowców."
        case .unknownBuilding: return "Nieznany budynek."
        }
    }

    func moveQueueItemUp(_ buildingID: Int) {
        _ = engine.moveBuildUp(buildingID: buildingID)
        bump()
    }

    func moveQueueItemDown(_ buildingID: Int) {
        _ = engine.moveBuildDown(buildingID: buildingID)
        bump()
    }

    func jumpQueueItemToFront(_ buildingID: Int) {
        _ = engine.jumpBuildToFront(buildingID: buildingID)
        bump()
    }

    func toggleWorkplacePaused(_ buildingID: Int) {
        guard let building = engine.state.building(id: buildingID) else { return }
        _ = engine.setWorkplacePaused(buildingID: buildingID, paused: !building.isPaused)
        bump()
    }

    private func polish(_ error: RelocationError) -> String {
        switch error {
        case .unknownBuilding: return "Nieznany budynek."
        case .castleRequired: return "Najpierw postaw zamek."
        case .outOfBounds: return "Poza mapą."
        case .occupied: return "Pole zajęte."
        case .invalidTerrain: return "Zły teren lub brak źródła surowca w pobliżu."
        case .combatActive: return "Nie można przesuwać budynków podczas ataku wroga."
        }
    }
}

struct BuildQueueRow: Equatable, Identifiable {
    var id: Int
    var index: Int
    var kind: BuildingKind
    var phase: BuildingPhase
    var deliveredPlanks: Int
    var neededPlanks: Int
    var deliveredStone: Int
    var neededStone: Int
    var progress: Double
    var isFirst: Bool
    var isLast: Bool
    var waitLabel: String?
}
