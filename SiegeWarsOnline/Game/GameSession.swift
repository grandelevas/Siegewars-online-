import Foundation
import SiegeWarsCore
import SwiftUI

@MainActor
final class GameSession: ObservableObject {
    @Published var revision: Int = 0
    @Published var selectedBuildingID: Int?
    @Published var placingKind: BuildingKind?
    @Published var placingRotation: Int = 0
    @Published var previewOrigin: GridPoint?
    @Published var showBuildMenu = false
    @Published var showWarehouse = false
    @Published var showBarracks = false
    @Published var showSettings = false
    @Published var showPrototype = false
    @Published var showAttack = false
    @Published var alertText: String?
    @Published var isCatchingUp = false

    let engine = GameEngine()
    private var timer: Timer?
    private var lastTick = Date()

    var state: GameState { engine.state }

    init() {
        load()
        isCatchingUp = true
        engine.applyOfflineCatchUp()
        isCatchingUp = false
        save()
        startLoop()
    }

    func startLoop() {
        timer?.invalidate()
        lastTick = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }

    func tick() {
        let now = Date()
        let delta = now.timeIntervalSince(lastTick)
        lastTick = now
        engine.tick(realDelta: min(delta, 1.0))
        if engine.battle?.finished == true {
            _ = engine.finishBattleIfNeeded()
        }
        revision += 1
        if engine.state.tick % 20 == 0 {
            save()
        }
    }

    func bump() {
        revision += 1
        save()
    }

    func reroll() {
        engine.rerollMap()
        bump()
    }

    func tapTile(_ point: GridPoint) {
        if state.phase == .mapSelect {
            previewOrigin = point
            if engine.placeCastle(at: point) == nil {
                placingKind = nil
                bump()
            } else {
                alertText = "Tu nie można postawić zamku. Wybierz równinę 6×6."
            }
            return
        }

        if let kind = placingKind, let origin = previewOrigin ?? Optional(point) {
            if let error = engine.placeBuilding(kind: kind, origin: origin, rotation: placingRotation) {
                alertText = polish(error)
            } else {
                placingKind = nil
                previewOrigin = nil
                bump()
            }
            return
        }

        if let building = state.building(at: point) {
            selectedBuildingID = building.id
        } else {
            selectedBuildingID = nil
        }
        bump()
    }

    func updatePreview(_ point: GridPoint) {
        previewOrigin = point
        revision += 1
    }

    func rotatePlacement() {
        placingRotation = (placingRotation + 1) % 4
        revision += 1
    }

    func beginPlace(_ kind: BuildingKind) {
        placingKind = kind
        placingRotation = 0
        showBuildMenu = false
        revision += 1
    }

    func save() {
        do {
            let data = try engine.exportJSON()
            try data.write(to: saveURL(), options: .atomic)
            engine.markSaved()
        } catch {
            alertText = "Nie udało się zapisać gry."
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
}
