import Foundation

public struct BattleUnit: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var kind: UnitKind
    public var isAttacker: Bool
    public var x: Double
    public var y: Double
    public var hp: Int
    public var maxHP: Int
    public var targetUnitID: Int?
    public var targetBuildingID: Int?
    public var selected: Bool
    public var attackCooldown: Double
    public var experience: Double
}

public struct BattleBuilding: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var kind: BuildingKind
    public var origin: GridPoint
    public var rotation: Int
    public var hp: Int
    public var maxHP: Int
    public var tiles: [GridPoint]
}

public struct BattleState: Codable, Equatable, Sendable {
    public var map: GameMap
    public var buildings: [BattleBuilding]
    public var units: [BattleUnit]
    public var civiliansHidden: Bool
    public var elapsed: Double
    public var timeLimit: Double
    public var deployZoneMinY: Int
    public var finished: Bool
    public var selectedIDs: [Int]
    public var nextUnitID: Int
    public var remainingArmy: [UnitKind]
    public var initialBuildingHP: Int
    public var initialDefenderHP: Int
    public var scoutReveal: Set<Int>
}

public enum BattleEngine {
    public static func start(player: GameState, opponent: OpponentCastle) -> BattleState {
        let buildings = opponent.buildings.map { building in
            BattleBuilding(
                id: building.id,
                kind: building.kind,
                origin: building.origin,
                rotation: building.rotation,
                hp: building.maxHP,
                maxHP: building.maxHP,
                tiles: building.tiles
            )
        }
        var units: [BattleUnit] = []
        var nextID = 1
        let castle = opponent.buildings.first { $0.kind == .castle }
        let cx = Double(castle?.center.x ?? 50)
        let cy = Double(castle?.center.y ?? 50)
        for defender in opponent.defenders {
            units.append(
                BattleUnit(
                    id: nextID,
                    kind: defender.kind,
                    isAttacker: false,
                    x: cx + Double((nextID % 3) - 1),
                    y: cy + 3 + Double(nextID % 2),
                    hp: defender.maxHP,
                    maxHP: defender.maxHP,
                    targetUnitID: nil,
                    targetBuildingID: nil,
                    selected: false,
                    attackCooldown: 0,
                    experience: defender.experience
                )
            )
            nextID += 1
        }
        let buildingHP = buildings.reduce(0) { $0 + $1.maxHP }
        let defenderHP = units.filter { !$0.isAttacker }.reduce(0) { $0 + $1.maxHP }
        return BattleState(
            map: opponent.map,
            buildings: buildings,
            units: units,
            civiliansHidden: true,
            elapsed: 0,
            timeLimit: 5 * 60,
            deployZoneMinY: min(opponent.map.size - 8, Int(cy) + 12),
            finished: false,
            selectedIDs: [],
            nextUnitID: nextID,
            remainingArmy: player.soldiers.map(\.kind),
            initialBuildingHP: max(1, buildingHP),
            initialDefenderHP: max(1, defenderHP),
            scoutReveal: []
        )
    }

    public static func deploy(state: inout BattleState, kind: UnitKind, at point: GridPoint) -> Bool {
        guard !state.finished else { return false }
        guard let index = state.remainingArmy.firstIndex(of: kind) else { return false }
        guard point.y >= state.deployZoneMinY, state.map.inBounds(point) else { return false }
        if blocked(point, state: state) { return false }
        state.remainingArmy.remove(at: index)
        let hp: Int
        switch kind {
        case .swordsman: hp = 120
        case .spearman: hp = 110
        case .archer: hp = 80
        }
        state.units.append(
            BattleUnit(
                id: state.nextUnitID,
                kind: kind,
                isAttacker: true,
                x: Double(point.x),
                y: Double(point.y),
                hp: hp,
                maxHP: hp,
                targetUnitID: nil,
                targetBuildingID: nil,
                selected: false,
                attackCooldown: 0,
                experience: 0
            )
        )
        state.nextUnitID += 1
        return true
    }

    public static func select(state: inout BattleState, ids: [Int]) {
        state.selectedIDs = ids
        for i in state.units.indices {
            state.units[i].selected = ids.contains(state.units[i].id) && state.units[i].isAttacker
        }
    }

    public static func command(state: inout BattleState, target: GridPoint) {
        let building = state.buildings.first { $0.tiles.contains(target) && $0.hp > 0 }
        let unit = state.units.first { !$0.isAttacker && $0.hp > 0 && Int($0.x.rounded()) == target.x && Int($0.y.rounded()) == target.y }
        for i in state.units.indices where state.units[i].selected && state.units[i].hp > 0 {
            if let building {
                state.units[i].targetBuildingID = building.id
                state.units[i].targetUnitID = nil
            } else if let unit {
                state.units[i].targetUnitID = unit.id
                state.units[i].targetBuildingID = nil
            } else {
                state.units[i].targetBuildingID = nil
                state.units[i].targetUnitID = nil
                state.units[i].x = Double(target.x)
                state.units[i].y = Double(target.y)
            }
        }
    }

    public static func tick(state: inout BattleState, dt: Double) {
        guard !state.finished else { return }
        state.elapsed += dt
        for i in state.units.indices where state.units[i].hp > 0 {
            state.units[i].attackCooldown = max(0, state.units[i].attackCooldown - dt)
            if state.units[i].isAttacker {
                actAttacker(&state, index: i, dt: dt)
            } else {
                actDefender(&state, index: i, dt: dt)
            }
        }
        towerFire(&state, dt: dt)
        state.units.removeAll { $0.hp <= 0 && $0.isAttacker }
        if shouldFinish(state) {
            state.finished = true
        }
    }

    public static func destructionPercent(_ state: BattleState) -> Double {
        let buildingDamage = Double(state.initialBuildingHP - state.buildings.reduce(0) { $0 + max(0, $1.hp) })
        let defenderHP = state.units.filter { !$0.isAttacker }.reduce(0) { $0 + max(0, $1.hp) }
        let unitDamage = Double(state.initialDefenderHP - defenderHP)
        return Ranking.destructionPercent(
            buildingDamage: buildingDamage,
            buildingMax: Double(state.initialBuildingHP),
            unitDamage: unitDamage,
            unitMax: Double(state.initialDefenderHP)
        )
    }

    public static func makeResult(state: BattleState, opponent: OpponentCastle, player: inout GameState) -> BattleResult {
        let destruction = destructionPercent(state)
        let attackerElements = Ranking.attackerElements(destructionPercent: destruction)
        let defenderElements = Ranking.defenderElements(destructionPercent: destruction)
        let fraction = Ranking.lootFraction(destructionPercent: destruction)
        var loot = Inventory()
        for good in Good.warehouseGoods {
            let amount = Int((Double(opponent.warehouse.amount(of: good)) * fraction).rounded(.down))
            if amount > 0 { loot.add(good, amount) }
        }
        let lootCoins = Int((Double(opponent.coins) * fraction).rounded(.down))
        let xp = Int(destruction * 2) + 20
        player.progress.addXP(xp)
        var awardedSP = 0
        if attackerElements == 3 {
            player.progress.sp += 1
            awardedSP += 1
        }
        player.progress.ranking.add(elements: attackerElements)
        for good in Good.warehouseGoods {
            player.castleStorage.add(good, loot.amount(of: good))
        }
        player.treasury += lootCoins
        for i in player.soldiers.indices {
            player.soldiers[i].hp = player.soldiers[i].maxHP
            player.soldiers[i].experience += destruction / 10
        }
        for i in player.buildings.indices {
            player.buildings[i].hp = player.buildings[i].maxHP
        }
        player.lastSideWasAttack = true
        return BattleResult(
            destructionPercent: destruction,
            attackerElements: attackerElements,
            defenderElements: defenderElements,
            loot: loot,
            lootCoins: lootCoins,
            attackerXP: xp,
            defenderXP: Int((100 - destruction) * 1.5) + 10,
            awardedSP: awardedSP,
            victory: destruction >= 50
        )
    }

    private static func shouldFinish(_ state: BattleState) -> Bool {
        if state.elapsed >= state.timeLimit { return true }
        if state.buildings.allSatisfy({ $0.hp <= 0 }) { return true }
        if state.remainingArmy.isEmpty && state.units.filter({ $0.isAttacker && $0.hp > 0 }).isEmpty && state.elapsed > 2 {
            return true
        }
        return false
    }

    private static func actAttacker(_ state: inout BattleState, index: Int, dt: Double) {
        if let targetID = state.units[index].targetUnitID, let target = state.units.first(where: { $0.id == targetID && $0.hp > 0 }) {
            moveToward(&state, index: index, x: target.x, y: target.y, dt: dt)
            tryAttackUnit(&state, attackerIndex: index, targetID: targetID)
            return
        }
        if let buildingID = state.units[index].targetBuildingID, let building = state.buildings.first(where: { $0.id == buildingID && $0.hp > 0 }) {
            moveToward(&state, index: index, x: Double(building.origin.x), y: Double(building.origin.y), dt: dt)
            tryAttackBuilding(&state, attackerIndex: index, buildingID: buildingID)
            return
        }
        if let nearest = nearestEnemy(state: state, from: state.units[index]) {
            state.units[index].targetUnitID = nearest.id
        } else if let building = state.buildings.filter({ $0.hp > 0 }).min(by: {
            hypot(Double($0.origin.x) - state.units[index].x, Double($0.origin.y) - state.units[index].y)
                < hypot(Double($1.origin.x) - state.units[index].x, Double($1.origin.y) - state.units[index].y)
        }) {
            state.units[index].targetBuildingID = building.id
        }
    }

    private static func actDefender(_ state: inout BattleState, index: Int, dt: Double) {
        if let attacker = state.units.filter({ $0.isAttacker && $0.hp > 0 }).min(by: {
            hypot($0.x - state.units[index].x, $0.y - state.units[index].y) < hypot($1.x - state.units[index].x, $1.y - state.units[index].y)
        }) {
            moveToward(&state, index: index, x: attacker.x, y: attacker.y, dt: dt)
            tryAttackUnit(&state, attackerIndex: index, targetID: attacker.id)
        }
    }

    private static func towerFire(_ state: inout BattleState, dt: Double) {
        _ = dt
        let towers = state.buildings.filter { $0.kind == .defenseTower && $0.hp > 0 }
        for tower in towers {
            if let attackerIndex = state.units.indices.filter({ state.units[$0].isAttacker && state.units[$0].hp > 0 }).min(by: {
                hypot(state.units[$0].x - Double(tower.origin.x), state.units[$0].y - Double(tower.origin.y))
                    < hypot(state.units[$1].x - Double(tower.origin.x), state.units[$1].y - Double(tower.origin.y))
            }) {
                let dist = hypot(state.units[attackerIndex].x - Double(tower.origin.x), state.units[attackerIndex].y - Double(tower.origin.y))
                if dist <= 8 {
                    state.units[attackerIndex].hp -= 4
                }
            }
        }
    }

    private static func tryAttackUnit(_ state: inout BattleState, attackerIndex: Int, targetID: Int) {
        guard let targetIndex = state.units.firstIndex(where: { $0.id == targetID }) else { return }
        let range = state.units[attackerIndex].kind == .archer ? 6.0 : 1.4
        let dist = hypot(state.units[attackerIndex].x - state.units[targetIndex].x, state.units[attackerIndex].y - state.units[targetIndex].y)
        guard dist <= range, state.units[attackerIndex].attackCooldown <= 0 else { return }
        let damage = state.units[attackerIndex].kind == .archer ? 10 : 14
        state.units[targetIndex].hp -= damage
        state.units[attackerIndex].attackCooldown = 0.8
        state.units[attackerIndex].experience += 1
    }

    private static func tryAttackBuilding(_ state: inout BattleState, attackerIndex: Int, buildingID: Int) {
        guard let bIndex = state.buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        let range = state.units[attackerIndex].kind == .archer ? 6.0 : 1.6
        let dist = hypot(state.units[attackerIndex].x - Double(state.buildings[bIndex].origin.x), state.units[attackerIndex].y - Double(state.buildings[bIndex].origin.y))
        guard dist <= range, state.units[attackerIndex].attackCooldown <= 0 else { return }
        let damage = state.units[attackerIndex].kind == .spearman ? 12 : 10
        state.buildings[bIndex].hp -= damage
        state.units[attackerIndex].attackCooldown = 0.9
    }

    private static func moveToward(_ state: inout BattleState, index: Int, x: Double, y: Double, dt: Double) {
        let speed = state.units[index].kind == .archer ? 2.4 : 2.0
        let dx = x - state.units[index].x
        let dy = y - state.units[index].y
        let dist = hypot(dx, dy)
        guard dist > 0.15 else { return }
        let step = min(dist, speed * dt)
        let nx = state.units[index].x + dx / dist * step
        let ny = state.units[index].y + dy / dist * step
        let point = GridPoint(Int(nx.rounded()), Int(ny.rounded()))
        if !blocked(point, state: state) || state.units[index].kind == .archer {
            state.units[index].x = nx
            state.units[index].y = ny
        }
    }

    private static func nearestEnemy(state: BattleState, from unit: BattleUnit) -> BattleUnit? {
        state.units.filter { $0.isAttacker != unit.isAttacker && $0.hp > 0 }.min {
            hypot($0.x - unit.x, $0.y - unit.y) < hypot($1.x - unit.x, $1.y - unit.y)
        }
    }

    public static func blocked(_ point: GridPoint, state: BattleState) -> Bool {
        guard state.map.inBounds(point) else { return true }
        if state.buildings.contains(where: { $0.hp > 0 && $0.kind != .gate && $0.tiles.contains(point) }) {
            return true
        }
        return !state.map.terrain(at: point).isWalkableForCarrier && state.map.terrain(at: point) != .plains
    }
}

public struct ScoutState: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var revealed: Set<Int>
    public var returning: Bool
    public var caught: Bool
    public var elapsed: Double
    public var opponent: OpponentCastle
}

public enum ScoutEngine {
    public static func start(opponent: OpponentCastle) -> ScoutState {
        ScoutState(
            x: 50,
            y: Double(opponent.map.size - 3),
            revealed: [],
            returning: false,
            caught: false,
            elapsed: 0,
            opponent: opponent
        )
    }

    public static func move(state: inout ScoutState, dx: Double, dy: Double) {
        guard !state.caught else { return }
        state.x = min(Double(state.opponent.map.size - 1), max(0, state.x + dx))
        state.y = min(Double(state.opponent.map.size - 1), max(0, state.y + dy))
        reveal(&state)
    }

    public static func tick(state: inout ScoutState, dt: Double) {
        state.elapsed += dt
        reveal(&state)
        let castle = state.opponent.buildings.first { $0.kind == .castle }
        if let castle {
            let dist = hypot(state.x - Double(castle.center.x), state.y - Double(castle.center.y))
            if dist < 3.5 && Int(state.elapsed) % 7 == 0 && state.elapsed > 4 {
                state.caught = true
            }
        }
        if state.returning && state.y >= Double(state.opponent.map.size - 4) {
            // report ready
        }
    }

    public static func report(state: ScoutState) -> ScoutReport {
        if state.caught {
            return ScoutReport(seenBuildingIDs: [], seenUnitCount: 0, partial: true, notes: ["Zwiadowca schwytany. Raport utracony."])
        }
        let seen = state.opponent.buildings.filter { state.revealed.contains($0.id) }
        let notes = seen.map { "\($0.kind.polishName) na (\($0.origin.x), \($0.origin.y))" }
        return ScoutReport(
            seenBuildingIDs: seen.map(\.id),
            seenUnitCount: seen.isEmpty ? 0 : max(1, state.opponent.defenders.count / 2),
            partial: true,
            notes: notes.isEmpty ? ["Brak potwierdzonych budynków."] : notes
        )
    }

    private static func reveal(_ state: inout ScoutState) {
        let origin = GridPoint(Int(state.x.rounded()), Int(state.y.rounded()))
        for building in state.opponent.buildings {
            if building.center.manhattan(to: origin) <= 8 {
                state.revealed.insert(building.id)
            }
        }
    }
}
