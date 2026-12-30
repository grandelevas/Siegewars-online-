import Foundation

public protocol OnlineMatchmakingService: Sendable {
    func findOpponent(for state: GameState) async throws -> OpponentCastle
}

public struct SandboxMatchmakingService: OnlineMatchmakingService {
    public init() {}

    public func findOpponent(for state: GameState) async throws -> OpponentCastle {
        Self.generateOpponent(seed: state.map.seed &+ UInt64(state.tick) &+ 17, player: state)
    }

    public static func generateOpponent(seed: UInt64, player: GameState) -> OpponentCastle {
        var rng = SeededRNG(seed: seed)
        let map = MapGenerator.generate(seed: seed)
        var buildings: [Building] = []
        var nextID = 1
        let origin = MapGenerator.firstValidCastleOrigin(on: map, occupied: { _ in false }) ?? GridPoint(40, 40)
        let castle = Building(
            id: nextID,
            kind: .castle,
            origin: origin,
            rotation: 0,
            level: 1,
            phase: .active,
            progress: 1,
            neededPlanks: 0,
            neededStone: 0,
            investedPlanks: 200,
            investedStone: 150,
            buildOrder: 0
        )
        nextID += 1
        buildings.append(castle)

        func occupy(_ extra: [Building]) -> Set<GridPoint> {
            var set = Set(castle.tiles)
            for building in extra {
                for tile in building.tiles { set.insert(tile) }
            }
            return set
        }

        func place(_ kind: BuildingKind, near: GridPoint) -> Building? {
            let occupied = occupy(buildings)
            for radius in 1...18 {
                for dy in -radius...radius {
                    for dx in -radius...radius {
                        let point = GridPoint(near.x + dx, near.y + dy)
                        let tiles = Placement.footprintTiles(kind: kind, origin: point, rotation: 0)
                        let valid = tiles.allSatisfy { tile in
                            map.inBounds(tile) && map.terrain(at: tile) == .plains && !occupied.contains(tile)
                        }
                        if valid {
                            let building = Building(
                                id: nextID,
                                kind: kind,
                                origin: point,
                                rotation: 0,
                                level: 1,
                                phase: .active,
                                progress: 1,
                                neededPlanks: 0,
                                neededStone: 0,
                                investedPlanks: Catalog.definition(for: kind).planksCost,
                                investedStone: Catalog.definition(for: kind).stoneCost,
                                buildOrder: nextID
                            )
                            nextID += 1
                            return building
                        }
                    }
                }
            }
            return nil
        }

        if let house = place(.smallHouse, near: GridPoint(origin.x + 8, origin.y)) {
            buildings.append(house)
        }
        if let barracks = place(.barracks, near: GridPoint(origin.x - 6, origin.y + 2)) {
            buildings.append(barracks)
        }
        if let granary = place(.granary, near: GridPoint(origin.x + 2, origin.y + 8)) {
            buildings.append(granary)
        }

        // Simple wall ring
        let minX = origin.x - 2
        let minY = origin.y - 2
        let maxX = origin.x + 8
        let maxY = origin.y + 8
        for x in minX...maxX {
            for y in [minY, maxY] {
                let point = GridPoint(x, y)
                if map.inBounds(point), map.terrain(at: point) == .plains, !occupy(buildings).contains(point) {
                    if x == origin.x + 3 && y == maxY { continue }
                    buildings.append(Building(id: nextID, kind: .wall, origin: point, rotation: 0, phase: .active, progress: 1, neededPlanks: 0, neededStone: 0, investedPlanks: 0, investedStone: 2, buildOrder: nextID))
                    nextID += 1
                }
            }
        }
        for y in (minY + 1)..<maxY {
            for x in [minX, maxX] {
                let point = GridPoint(x, y)
                if map.inBounds(point), map.terrain(at: point) == .plains, !occupy(buildings).contains(point) {
                    buildings.append(Building(id: nextID, kind: .wall, origin: point, rotation: 0, phase: .active, progress: 1, neededPlanks: 0, neededStone: 0, investedPlanks: 0, investedStone: 2, buildOrder: nextID))
                    nextID += 1
                }
            }
        }
        let gateOrigin = GridPoint(origin.x + 2, maxY)
        if Placement.footprintTiles(kind: .gate, origin: gateOrigin, rotation: 0).allSatisfy({ map.inBounds($0) && map.terrain(at: $0) == .plains }) {
            buildings.removeAll { $0.kind == .wall && $0.origin.y == maxY && (origin.x + 2...origin.x + 4).contains($0.origin.x) }
            buildings.append(Building(id: nextID, kind: .gate, origin: gateOrigin, rotation: 0, phase: .active, progress: 1, neededPlanks: 0, neededStone: 0, investedPlanks: 20, investedStone: 20, buildOrder: nextID))
            nextID += 1
        }
        if let tower = place(.defenseTower, near: GridPoint(maxX - 1, minY + 1)) {
            buildings.append(tower)
        }

        var defenders: [Soldier] = []
        let defenderCount = max(3, min(12, player.soldiers.count + 2))
        for i in 0..<defenderCount {
            let kinds: [UnitKind] = [.swordsman, .spearman, .archer]
            defenders.append(Soldier(id: i + 1, kind: kinds[rng.int(in: 0..<3)]))
        }

        let warehouse = Inventory([
            .planks: 80 + rng.int(in: 0..<40),
            .stone: 60 + rng.int(in: 0..<30),
            .bread: 30,
            .iron: 10,
            .logs: 15
        ])

        return OpponentCastle(
            name: "Zamek przeciwnika",
            map: map,
            buildings: buildings,
            defenders: defenders,
            warehouse: warehouse,
            coins: 120,
            isTraining: false
        )
    }
}
