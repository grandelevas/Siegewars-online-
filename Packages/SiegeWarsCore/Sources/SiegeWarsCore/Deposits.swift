import Foundation

public enum Deposits {
    private static let cacheLock = NSLock()
    private static var cachedSeed: UInt64?
    private static var cachedKind: DepositKind?
    private static var cachedTiles: [GridPoint] = []

    public static func tiles(of kind: DepositKind, on map: GameMap) -> [GridPoint] {
        cacheLock.lock()
        if cachedSeed == map.seed, cachedKind == kind {
            let hit = cachedTiles
            cacheLock.unlock()
            return hit
        }
        cacheLock.unlock()

        var result: [GridPoint] = []
        for terrain in kind.matchingTerrains {
            result.append(contentsOf: map.points(of: terrain))
        }

        cacheLock.lock()
        cachedSeed = map.seed
        cachedKind = kind
        cachedTiles = result
        cacheLock.unlock()
        return result
    }

    public static func kind(at point: GridPoint, on map: GameMap) -> DepositKind? {
        guard map.inBounds(point) else { return nil }
        return map.terrain(at: point).depositKind
    }

    public static func highlightTiles(for building: BuildingKind, on map: GameMap) -> [GridPoint] {
        guard let kind = DepositKind.matching(building: building) else { return [] }
        return tiles(of: kind, on: map)
    }

    public static func nearestDeposit(
        of kind: DepositKind,
        from origin: GridPoint,
        on map: GameMap
    ) -> GridPoint? {
        map.nearestPoint(from: origin, matching: { _ in true }, candidates: tiles(of: kind, on: map))
    }

    public static func directionHint(
        of kind: DepositKind,
        from origin: GridPoint,
        on map: GameMap
    ) -> String? {
        guard let nearest = nearestDeposit(of: kind, from: origin, on: map) else {
            return "Brak złóż: \(kind.polishName)."
        }
        let dx = nearest.x - origin.x
        let dy = nearest.y - origin.y
        let horizontal: String
        if dx > 4 { horizontal = "wschód" }
        else if dx < -4 { horizontal = "zachód" }
        else { horizontal = "" }
        let vertical: String
        if dy > 4 { vertical = "południe" }
        else if dy < -4 { vertical = "północ" }
        else { vertical = "" }
        let parts = [vertical, horizontal].filter { !$0.isEmpty }
        if parts.isEmpty {
            return "Złoże \(kind.polishName) jest w pobliżu."
        }
        return "Najbliższe złoże \(kind.polishName): \(parts.joined(separator: "-"))."
    }

    public static func quarryPlacementIsValid(origin: GridPoint, rotation: Int, state: GameState) -> Bool {
        Placement.validate(kind: .quarry, origin: origin, rotation: rotation, state: state) == nil
    }
}
