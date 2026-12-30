import Foundation

public enum TrainingGrounds {
    /// Snapshot of the player's current village used as a solo defender map.
    /// The returned castle is a value copy; the live `GameState` is not mutated.
    public static func snapshotVillage(_ state: GameState) -> OpponentCastle {
        let buildings = state.buildings.filter { $0.phase != .demolishing }
        return OpponentCastle(
            name: Catalog.trainingOpponentName,
            map: state.map,
            buildings: buildings,
            defenders: state.soldiers,
            warehouse: state.castleStorage,
            coins: state.treasury,
            isTraining: true
        )
    }

    public static func intel(from scout: ScoutState) -> ScoutIntel? {
        guard !scout.caught else { return nil }
        return ScoutIntel(
            targetKey: ScoutIntel.key(for: scout.opponent),
            fog: scout.fog.remembered(),
            revealedBuildingIDs: Array(scout.revealed).sorted()
        )
    }
}
