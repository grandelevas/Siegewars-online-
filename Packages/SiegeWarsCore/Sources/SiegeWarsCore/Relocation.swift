import Foundation

public enum Relocation {
    public static func normalizedRotation(_ rotation: Int) -> Int {
        ((rotation % 4) + 4) % 4
    }

    public static func validate(
        building: Building,
        origin: GridPoint,
        rotation: Int,
        state: GameState,
        occupied: Set<GridPoint>? = nil
    ) -> RelocationError? {
        guard state.mapLocked, state.castle != nil else { return .castleRequired }

        let tiles = Placement.footprintTiles(kind: building.kind, origin: origin, rotation: rotation)
        let occupied = occupied ?? state.occupiedTiles(excludingBuildingID: building.id)
        for tile in tiles {
            if !state.map.inBounds(tile) { return .outOfBounds }
            if occupied.contains(tile) { return .occupied }
            if state.map.terrain(at: tile) != .plains { return .invalidTerrain }
        }

        if Placement.needsNearbySource(kind: building.kind)
            && !Placement.hasNearbySource(kind: building.kind, tiles: tiles, map: state.map) {
            return .invalidTerrain
        }
        if building.kind != .wall && building.kind != .gate
            && !Placement.hasCarrierAccess(tiles: tiles, occupied: occupied, map: state.map) {
            return .invalidTerrain
        }
        return nil
    }
}

/// Compact layout-mode status copy. When a building is selected, the HUD
/// shows only its Polish catalog name.
public enum LayoutEditStatus {
    public static func selectedBuildingName(_ kind: BuildingKind?) -> String? {
        kind?.polishName
    }
}
