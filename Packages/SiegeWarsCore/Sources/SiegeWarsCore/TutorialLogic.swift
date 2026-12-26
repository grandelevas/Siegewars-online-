import Foundation

enum TutorialLogic {
    static func refresh(_ state: inout GameState) {
        guard Catalog.tutorialEnabled else {
            state.tutorial.dismissed = true
            state.tutorial.step = .completed
            return
        }
        guard !state.tutorial.dismissed else { return }
        switch state.tutorial.step {
        case .placeCastle:
            if state.mapLocked { state.tutorial.step = .buildWoodcutter }
        case .buildWoodcutter:
            if hasActive(.woodcutter, in: state) { state.tutorial.step = .buildSawmill }
        case .buildSawmill:
            if hasActive(.sawmill, in: state) { state.tutorial.step = .buildQuarry }
        case .buildQuarry:
            if hasActive(.quarry, in: state) { state.tutorial.step = .buildFood }
        case .buildFood:
            if hasActive(.hunter, in: state) || hasActive(.bakery, in: state) || hasActive(.fisher, in: state) {
                state.tutorial.step = .buildHouse
            }
        case .buildHouse:
            if hasActive(.smallHouse, in: state) || hasActive(.mediumHouse, in: state) || hasActive(.largeHouse, in: state) {
                state.tutorial.step = .buildBarracks
            }
        case .buildBarracks:
            if hasActive(.barracks, in: state) { state.tutorial.step = .trainSoldier }
        case .trainSoldier:
            if !state.soldiers.isEmpty { state.tutorial.step = .completed }
        case .completed:
            break
        }
    }

    static func hasActive(_ kind: BuildingKind, in state: GameState) -> Bool {
        state.buildings.contains { $0.kind == kind && ($0.isOperational || $0.phase == .constructing) }
    }
}
