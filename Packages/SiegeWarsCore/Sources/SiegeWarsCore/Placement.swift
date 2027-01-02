import Foundation

public enum Placement {
    public static func footprintTiles(kind: BuildingKind, origin: GridPoint, rotation: Int) -> [GridPoint] {
        let size = Catalog.definition(for: kind).footprint.rotated(rotation)
        var tiles: [GridPoint] = []
        for dy in 0..<size.height {
            for dx in 0..<size.width {
                tiles.append(GridPoint(origin.x + dx, origin.y + dy))
            }
        }
        return tiles
    }

    public static func validate(
        kind: BuildingKind,
        origin: GridPoint,
        rotation: Int,
        state: GameState,
        occupied: Set<GridPoint>? = nil
    ) -> PlacementError? {
        if kind == .castle {
            if state.mapLocked { return .castleAlreadyPlaced }
        } else if !state.mapLocked {
            return .castleRequired
        }

        let tiles = footprintTiles(kind: kind, origin: origin, rotation: rotation)
        let occupied = occupied ?? state.occupiedTiles()
        for tile in tiles {
            if !state.map.inBounds(tile) { return .outOfBounds }
            if occupied.contains(tile) { return .occupied }
            if state.map.terrain(at: tile) != .plains { return .invalidTerrain }
        }

        if kind != .castle && kind != .wall && kind != .gate && kind != .defenseTower
            && kind != .smallHouse && kind != .mediumHouse && kind != .largeHouse
            && kind != .granary && kind != .barracks {
            let def = Catalog.definition(for: kind)
            if !def.gatherTerrain.isEmpty && def.recipes.contains(where: { $0.outputs.isEmpty && !$0.producesDonkey }) == false {
                if needsNearbySource(kind: kind) && !hasNearbySource(kind: kind, tiles: tiles, map: state.map) {
                    return .invalidTerrain
                }
            }
        }
        if kind != .wall && kind != .gate && !hasCarrierAccess(tiles: tiles, occupied: occupied, map: state.map) {
            return .invalidTerrain
        }
        return nil
    }

    /// Carriers walk plains only. A mine tucked against cliffs still needs one free plains tile on its rim.
    public static func hasCarrierAccess(tiles: [GridPoint], occupied: Set<GridPoint>, map: GameMap) -> Bool {
        let footprint = Set(tiles)
        for tile in tiles {
            for neighbor in tile.neighbors4 {
                guard map.inBounds(neighbor), !footprint.contains(neighbor) else { continue }
                if occupied.contains(neighbor) { continue }
                if map.terrain(at: neighbor).isWalkableForCarrier {
                    return true
                }
            }
        }
        return false
    }

    public static func needsNearbySource(kind: BuildingKind) -> Bool {
        switch kind {
        case .woodcutter, .forester, .hunter, .quarry, .coalMine, .ironMine, .goldMine, .fisher, .waterworks:
            return true
        default:
            return false
        }
    }

    public static func hasNearbySource(kind: BuildingKind, tiles: [GridPoint], map: GameMap) -> Bool {
        let wanted = Catalog.definition(for: kind).gatherTerrain
        if wanted.isEmpty { return true }
        for tile in tiles {
            for neighbor in tile.neighbors8 + [tile] {
                guard map.inBounds(neighbor) else { continue }
                if wanted.contains(map.terrain(at: neighbor)) {
                    if kind == .woodcutter || kind == .forester || kind == .hunter {
                        if map.terrain(at: neighbor) == .forest || map.hasTree(at: neighbor) || kind == .forester {
                            return true
                        }
                    } else {
                        return true
                    }
                }
            }
        }
        if kind == .forester { return true }
        return false
    }

    public static func nearestSourceDistance(building: Building, map: GameMap) -> Int {
        let wanted = Catalog.definition(for: building.kind).gatherTerrain
        guard !wanted.isEmpty else { return 0 }
        if let target = VillageLife.workTarget(building: building, map: map) {
            return building.center.manhattan(to: target)
        }
        return 40
    }
}
