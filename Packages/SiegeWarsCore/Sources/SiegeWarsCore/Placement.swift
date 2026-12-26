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
        state: GameState
    ) -> PlacementError? {
        if kind == .castle {
            if state.mapLocked { return .castleAlreadyPlaced }
        } else if !state.mapLocked {
            return .castleRequired
        }

        let tiles = footprintTiles(kind: kind, origin: origin, rotation: rotation)
        let occupied = state.occupiedTiles()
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
        return nil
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
        let candidates: [GridPoint]
        if building.kind == .woodcutter {
            candidates = map.treeEntities.filter { $0.stage == .mature }.map(\.tile)
        } else if building.kind == .hunter {
            candidates = map.treePoints()
        } else {
            candidates = wanted.flatMap { map.points(of: $0) }
        }
        if let nearest = map.nearestPoint(from: building.center, matching: { _ in true }, candidates: candidates) {
            return building.center.manhattan(to: nearest)
        }
        return 40
    }
}
