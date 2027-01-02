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
    public var facing: Double
    public var destX: Double?
    public var destY: Double?
    public var lastAspect: AttackAspect
    public var ambushReady: Bool
    public var lastAmbush: Bool
}

public struct BattleBuilding: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var kind: BuildingKind
    public var origin: GridPoint
    public var rotation: Int
    public var hp: Int
    public var maxHP: Int
    public var tiles: [GridPoint]
    public var level: Int

    public init(
        id: Int,
        kind: BuildingKind,
        origin: GridPoint,
        rotation: Int,
        hp: Int,
        maxHP: Int,
        tiles: [GridPoint],
        level: Int = 1
    ) {
        self.id = id
        self.kind = kind
        self.origin = origin
        self.rotation = rotation
        self.hp = hp
        self.maxHP = maxHP
        self.tiles = tiles
        self.level = max(1, level)
    }

    public func occupies(_ point: GridPoint) -> Bool {
        tiles.contains(point)
    }

    enum CodingKeys: String, CodingKey {
        case id, kind, origin, rotation, hp, maxHP, tiles, level
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        kind = try c.decode(BuildingKind.self, forKey: .kind)
        origin = try c.decode(GridPoint.self, forKey: .origin)
        rotation = try c.decode(Int.self, forKey: .rotation)
        hp = try c.decode(Int.self, forKey: .hp)
        maxHP = try c.decode(Int.self, forKey: .maxHP)
        tiles = try c.decode([GridPoint].self, forKey: .tiles)
        level = try c.decodeIfPresent(Int.self, forKey: .level) ?? 1
    }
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
    public var fog: FogOfWar
    public var isTraining: Bool
}

public enum BattleEngine {
    public static func start(
        player: GameState,
        opponent: OpponentCastle,
        rememberedFog: FogOfWar? = nil,
        rememberedBuildingIDs: Set<Int> = []
    ) -> BattleState {
        let buildings = opponent.buildings.map { building in
            BattleBuilding(
                id: building.id,
                kind: building.kind,
                origin: building.origin,
                rotation: building.rotation,
                hp: building.maxHP,
                maxHP: building.maxHP,
                tiles: building.tiles,
                level: building.level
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
                    experience: defender.experience,
                    facing: -.pi / 2,
                    destX: nil,
                    destY: nil,
                    lastAspect: .front,
                    ambushReady: true,
                    lastAmbush: false
                )
            )
            nextID += 1
        }
        let garrison = Catalog.castleGarrisonCount(level: castle?.level ?? 1)
        for i in 0..<garrison {
            let kinds: [UnitKind] = [.swordsman, .spearman, .archer]
            let kind = kinds[i % kinds.count]
            let soldier = Soldier(id: 10_000 + i, kind: kind)
            units.append(
                BattleUnit(
                    id: nextID,
                    kind: kind,
                    isAttacker: false,
                    x: cx + Double((i % 3) - 1),
                    y: cy + 2 + Double(i % 2),
                    hp: soldier.maxHP,
                    maxHP: soldier.maxHP,
                    targetUnitID: nil,
                    targetBuildingID: nil,
                    selected: false,
                    attackCooldown: 0,
                    experience: 0,
                    facing: -.pi / 2,
                    destX: nil,
                    destY: nil,
                    lastAspect: .front,
                    ambushReady: true,
                    lastAmbush: false
                )
            )
            nextID += 1
        }
        let buildingHP = buildings.reduce(0) { $0 + $1.maxHP }
        let defenderHP = units.filter { !$0.isAttacker }.reduce(0) { $0 + $1.maxHP }
        let deployZoneMinY = min(opponent.map.size - 8, Int(cy) + 12)
        var fog = FogOfWar(width: opponent.map.size, height: opponent.map.size)
        if let rememberedFog {
            fog.applyRemembered(rememberedFog)
        }
        for y in deployZoneMinY..<opponent.map.size {
            for x in 0..<opponent.map.size {
                fog.reveal(x: Double(x) + 0.5, y: Double(y) + 0.5, radius: 0.8)
            }
        }
        fog.beginFrame()
        return BattleState(
            map: opponent.map,
            buildings: buildings,
            units: units,
            civiliansHidden: true,
            elapsed: 0,
            timeLimit: 5 * 60,
            deployZoneMinY: deployZoneMinY,
            finished: false,
            selectedIDs: [],
            nextUnitID: nextID,
            remainingArmy: player.soldiers.map(\.kind),
            initialBuildingHP: max(1, buildingHP),
            initialDefenderHP: max(1, defenderHP),
            scoutReveal: rememberedBuildingIDs,
            fog: fog,
            isTraining: opponent.isTraining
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
                experience: 0,
                facing: .pi / 2,
                destX: nil,
                destY: nil,
                lastAspect: .front,
                ambushReady: true,
                lastAmbush: false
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
        let building = state.buildings.first { $0.hp > 0 && $0.tiles.contains(target) }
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
                state.units[i].destX = Double(target.x)
                state.units[i].destY = Double(target.y)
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
        refreshFog(&state)
        state.units.removeAll { $0.hp <= 0 && $0.isAttacker }
        if shouldFinish(state) {
            state.finished = true
        }
    }

    public static func refreshFog(_ state: inout BattleState) {
        state.fog.beginFrame()
        for unit in state.units where unit.isAttacker && unit.hp > 0 {
            state.fog.reveal(x: unit.x + 0.5, y: unit.y + 0.5, radius: Catalog.battleVisionRadius)
        }
        for y in state.deployZoneMinY..<state.map.size {
            for x in 0..<state.map.size {
                if state.fog.visibility(x: x, y: y) == .unexplored {
                    state.fog.reveal(x: Double(x) + 0.5, y: Double(y) + 0.5, radius: 0.8)
                }
            }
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

    public static func trainingResult(state: BattleState) -> BattleResult {
        let destruction = destructionPercent(state)
        return BattleResult(
            destructionPercent: destruction,
            attackerElements: 0,
            defenderElements: 0,
            loot: Inventory(),
            lootCoins: 0,
            attackerXP: 0,
            defenderXP: 0,
            awardedSP: 0,
            victory: destruction >= 50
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
        if let destX = state.units[index].destX, let destY = state.units[index].destY, state.units[index].targetUnitID == nil, state.units[index].targetBuildingID == nil {
            moveToward(&state, index: index, x: destX, y: destY, dt: dt)
            if hypot(state.units[index].x - destX, state.units[index].y - destY) < 0.2 {
                state.units[index].destX = nil
                state.units[index].destY = nil
            }
            return
        }
        if let targetID = state.units[index].targetUnitID, let target = state.units.first(where: { $0.id == targetID && $0.hp > 0 }) {
            engageUnit(&state, index: index, target: target, dt: dt)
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
        let visibleAttackers = state.units.filter { attacker in
            guard attacker.isAttacker, attacker.hp > 0 else { return false }
            return true
        }
        if let attacker = visibleAttackers.min(by: {
            hypot($0.x - state.units[index].x, $0.y - state.units[index].y) < hypot($1.x - state.units[index].x, $1.y - state.units[index].y)
        }) {
            engageUnit(&state, index: index, target: attacker, dt: dt)
        }
    }

    private static func engageUnit(_ state: inout BattleState, index: Int, target: BattleUnit, dt: Double) {
        let kind = state.units[index].kind
        let dist = hypot(state.units[index].x - target.x, state.units[index].y - target.y)
        if kind == .archer {
            if dist < 3.4 {
                let awayX = state.units[index].x - (target.x - state.units[index].x)
                let awayY = state.units[index].y - (target.y - state.units[index].y)
                moveToward(&state, index: index, x: awayX, y: awayY, dt: dt)
            } else if dist > 5.6 {
                moveToward(&state, index: index, x: target.x, y: target.y, dt: dt)
            } else {
                state.units[index].facing = Tactics.facing(from: (state.units[index].x, state.units[index].y), to: (target.x, target.y))
            }
        } else {
            moveToward(&state, index: index, x: target.x, y: target.y, dt: dt)
        }
        tryAttackUnit(&state, attackerIndex: index, targetID: target.id)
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
        state.units[attackerIndex].facing = Tactics.facing(
            from: (state.units[attackerIndex].x, state.units[attackerIndex].y),
            to: (state.units[targetIndex].x, state.units[targetIndex].y)
        )
        let aspect = Tactics.aspect(
            attacker: (state.units[attackerIndex].x, state.units[attackerIndex].y),
            target: (state.units[targetIndex].x, state.units[targetIndex].y),
            targetFacing: state.units[targetIndex].facing
        )
        let attackerTile = GridPoint(Int(state.units[attackerIndex].x.rounded()), Int(state.units[attackerIndex].y.rounded()))
        let onTrail = state.map.inBounds(attackerTile) && state.map.terrain(at: attackerTile).providesAmbushCover
        let ambush = Tactics.ambushMultiplier(attackerOnTrail: onTrail, firstStrike: state.units[attackerIndex].ambushReady)
        let base = state.units[attackerIndex].kind == .archer ? 10.0 : 14.0
        let damage = Int((base * Tactics.damageMultiplier(aspect: aspect, targetKind: state.units[targetIndex].kind) * ambush).rounded())
        state.units[targetIndex].hp -= damage
        state.units[targetIndex].lastAspect = aspect
        state.units[attackerIndex].lastAmbush = ambush > 1
        state.units[attackerIndex].ambushReady = false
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
        let speed = state.units[index].kind == .archer ? Catalog.battleArcherSpeed : Catalog.battleMeleeSpeed
        let dx = x - state.units[index].x
        let dy = y - state.units[index].y
        let dist = hypot(dx, dy)
        guard dist > 0.15 else { return }
        state.units[index].facing = atan2(dy, dx)
        let step = min(dist, speed * dt)
        let nx = state.units[index].x + dx / dist * step
        let ny = state.units[index].y + dy / dist * step
        let point = GridPoint(Int(nx.rounded()), Int(ny.rounded()))
        if !blocked(point, state: state) || state.units[index].kind == .archer {
            state.units[index].x = nx
            state.units[index].y = ny
            let tile = GridPoint(Int(nx.rounded()), Int(ny.rounded()))
            if state.map.inBounds(tile), state.map.terrain(at: tile).providesAmbushCover {
                state.units[index].ambushReady = true
            }
        }
    }

    private static func nearestEnemy(state: BattleState, from unit: BattleUnit) -> BattleUnit? {
        state.units.filter { $0.isAttacker != unit.isAttacker && $0.hp > 0 }.min {
            hypot($0.x - unit.x, $0.y - unit.y) < hypot($1.x - unit.x, $1.y - unit.y)
        }
    }

    public static func blocked(_ point: GridPoint, state: BattleState) -> Bool {
        guard state.map.inBounds(point) else { return true }
        if state.buildings.contains(where: { $0.hp > 0 && $0.kind != .gate && $0.occupies(point) }) {
            return true
        }
        return !state.map.terrain(at: point).isWalkableForUnit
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
    public var stealth: Bool
    public var hiddenInForest: Bool
    public var facing: Double
    public var fog: FogOfWar
    public var dashRemaining: Double
    public var dashCooldown: Double
    public var reconCooldown: Double
    public var markedBuildingIDs: Set<Int>
}

public struct ScoutPatrol: Equatable, Sendable {
    public var id: Int
    public var kind: UnitKind
    public var x: Double
    public var y: Double
    public var facing: Double

    public init(id: Int, kind: UnitKind, x: Double, y: Double, facing: Double) {
        self.id = id
        self.kind = kind
        self.x = x
        self.y = y
        self.facing = facing
    }
}

public enum ScoutEngine {
    public static func start(opponent: OpponentCastle) -> ScoutState {
        var state = ScoutState(
            x: 50,
            y: Double(opponent.map.size - 3),
            revealed: [],
            returning: false,
            caught: false,
            elapsed: 0,
            opponent: opponent,
            stealth: false,
            hiddenInForest: false,
            facing: -.pi / 2,
            fog: FogOfWar(width: opponent.map.size, height: opponent.map.size),
            dashRemaining: 0,
            dashCooldown: 0,
            reconCooldown: 0,
            markedBuildingIDs: []
        )
        state.hiddenInForest = Tactics.isHiddenInForest(map: opponent.map, x: state.x, y: state.y)
        reveal(&state)
        return state
    }

    public static func move(state: inout ScoutState, dx: Double, dy: Double) {
        guard !state.caught else { return }
        let scale = state.stealth ? 0.55 : 1.0
        if hypot(dx, dy) > 1e-9 {
            state.facing = atan2(dy, dx)
        }
        applyPosition(&state, x: state.x + dx * scale, y: state.y + dy * scale)
        reveal(&state)
    }

    /// Continuous Wild Rift-style stick movement. `stickY` positive is up the screen.
    public static func steer(
        state: inout ScoutState,
        stickX: Double,
        stickY: Double,
        yaw: Double,
        dt: Double
    ) {
        guard !state.caught else { return }
        let delta = Camera3DMath.stickWorldDelta(
            stickX: stickX,
            stickY: stickY,
            yaw: yaw,
            speed: currentSpeed(state),
            dt: dt
        )
        let tilesX = delta.x / Heightfield3D.metersPerTile
        let tilesY = delta.z / Heightfield3D.metersPerTile
        if hypot(tilesX, tilesY) > 1e-9 {
            state.facing = atan2(tilesY, tilesX)
            applyPosition(&state, x: state.x + tilesX, y: state.y + tilesY)
        }
        reveal(&state)
    }

    public static func toggleStealth(state: inout ScoutState) {
        state.stealth.toggle()
        if state.stealth {
            state.dashRemaining = 0
        }
    }

    public static func dash(state: inout ScoutState) {
        guard !state.caught, state.dashCooldown <= 0, !state.stealth else { return }
        state.dashRemaining = Catalog.scoutDashSeconds
        state.dashCooldown = Catalog.scoutDashCooldown
    }

    public static func recon(state: inout ScoutState) {
        guard !state.caught, state.reconCooldown <= 0 else { return }
        state.reconCooldown = Catalog.scoutReconCooldown
        state.fog.reveal(x: state.x, y: state.y, radius: Catalog.scoutReconRadius)
        reveal(&state, radius: Catalog.scoutReconRadius)
        for building in state.opponent.buildings where state.fog.isVisible(x: Double(building.center.x) + 0.5, y: Double(building.center.y) + 0.5) {
            state.markedBuildingIDs.insert(building.id)
        }
    }

    public static func tick(state: inout ScoutState, dt: Double) {
        let step = max(0, dt.isFinite ? dt : 0)
        state.elapsed += step
        state.dashRemaining = max(0, state.dashRemaining - step)
        state.dashCooldown = max(0, state.dashCooldown - step)
        state.reconCooldown = max(0, state.reconCooldown - step)
        state.hiddenInForest = Tactics.isHiddenInForest(map: state.opponent.map, x: state.x, y: state.y)
        reveal(&state)
        let observers = state.opponent.buildings.filter { $0.kind == .castle || $0.kind == .defenseTower }
        for observer in observers {
            let tile = GridPoint(Int(state.x.rounded()), Int(state.y.rounded()))
            let ambushCover = state.opponent.map.inBounds(tile) && state.opponent.map.terrain(at: tile).providesAmbushCover
            let detected = Tactics.canDetectScout(
                observer: (Double(observer.center.x), Double(observer.center.y)),
                scout: (state.x, state.y),
                stealth: state.stealth,
                hiddenInForest: state.hiddenInForest,
                ambushCover: ambushCover
            )
            if detected && observer.kind == .castle && Int(state.elapsed) % 7 == 0 && state.elapsed > 4 {
                state.caught = true
            }
        }
        for patrol in patrols(state: state) {
            let detected = Tactics.canDetectScout(
                observer: (patrol.x, patrol.y),
                scout: (state.x, state.y),
                stealth: state.stealth,
                hiddenInForest: state.hiddenInForest
            )
            if detected && hypot(patrol.x - state.x, patrol.y - state.y) < 1.4 && !state.stealth {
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
        let visiblePatrols = patrols(state: state).filter { state.fog.isVisible(x: $0.x, y: $0.y) }.count
        return ScoutReport(
            seenBuildingIDs: seen.map(\.id),
            seenUnitCount: max(visiblePatrols, seen.isEmpty ? 0 : max(1, state.opponent.defenders.count / 2)),
            partial: true,
            notes: notes.isEmpty ? ["Brak potwierdzonych budynków."] : notes
        )
    }

    public static func visionRadius(_ state: ScoutState) -> Double {
        if state.hiddenInForest { return Catalog.scoutForestVisionRadius }
        if state.stealth { return Catalog.scoutStealthVisionRadius }
        return Catalog.scoutVisionRadius
    }

    public static func currentSpeed(_ state: ScoutState) -> Double {
        if state.dashRemaining > 0 { return Catalog.scoutDashSpeed }
        if state.stealth { return Catalog.scoutStealthSpeed }
        return Catalog.scoutWalkSpeed
    }

    public static func patrols(state: ScoutState) -> [ScoutPatrol] {
        let castle = state.opponent.buildings.first(where: { $0.kind == .castle })
        let originX = Double(castle?.center.x ?? state.opponent.map.size / 2)
        let originY = Double(castle?.center.y ?? state.opponent.map.size / 2)
        return state.opponent.defenders.enumerated().map { index, soldier in
            let ring = 7.0 + Double(index % 3) * 2.4
            let angle = state.elapsed * (0.18 + Double(index % 4) * 0.03) + Double(index) * 0.9
            let x = min(Double(state.opponent.map.size - 1), max(0, originX + cos(angle) * ring))
            let y = min(Double(state.opponent.map.size - 1), max(0, originY + sin(angle) * ring))
            return ScoutPatrol(id: soldier.id, kind: soldier.kind, x: x, y: y, facing: angle + .pi / 2)
        }
    }

    private static func applyPosition(_ state: inout ScoutState, x: Double, y: Double) {
        let maxV = Double(max(state.opponent.map.size - 1, 0))
        state.x = min(maxV, max(0, x.isFinite ? x : state.x))
        state.y = min(maxV, max(0, y.isFinite ? y : state.y))
        state.hiddenInForest = Tactics.isHiddenInForest(map: state.opponent.map, x: state.x, y: state.y)
    }

    private static func reveal(_ state: inout ScoutState, radius: Double? = nil) {
        state.fog.beginFrame()
        let vision = radius ?? visionRadius(state)
        state.fog.reveal(x: state.x, y: state.y, radius: vision)
        let origin = GridPoint(Int(state.x.rounded()), Int(state.y.rounded()))
        for building in state.opponent.buildings {
            let visible = state.fog.isExplored(x: Double(building.center.x) + 0.5, y: Double(building.center.y) + 0.5)
            if visible || building.center.manhattan(to: origin) <= Int(vision.rounded()) {
                state.revealed.insert(building.id)
            }
        }
    }
}
