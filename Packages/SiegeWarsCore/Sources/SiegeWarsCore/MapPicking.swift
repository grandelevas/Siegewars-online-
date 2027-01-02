import Foundation

/// Screen-to-map picking that never walks SceneKit / GLTF triangle data.
/// Building taps resolve against footprint volumes, then the heightfield.
public enum MapPicking {
    public struct Hit: Equatable, Sendable {
        public var tile: GridPoint
        public var world: Camera3DMath.WorldPoint
        public var distance: Double
        public var buildingID: Int?
        public var fieldUnitID: Int?
        public var hunterID: Int?
        public var battleUnitID: Int?

        public init(
            tile: GridPoint,
            world: Camera3DMath.WorldPoint,
            distance: Double,
            buildingID: Int? = nil,
            fieldUnitID: Int? = nil,
            hunterID: Int? = nil,
            battleUnitID: Int? = nil
        ) {
            self.tile = tile
            self.world = world
            self.distance = distance
            self.buildingID = buildingID
            self.fieldUnitID = fieldUnitID
            self.hunterID = hunterID
            self.battleUnitID = battleUnitID
        }
    }

    public struct Volume: Equatable, Sendable {
        public var min: Camera3DMath.WorldPoint
        public var max: Camera3DMath.WorldPoint

        public init(min: Camera3DMath.WorldPoint, max: Camera3DMath.WorldPoint) {
            self.min = min
            self.max = max
        }
    }

    public static func buildingHeight(for kind: BuildingKind) -> Double {
        switch kind {
        case .castle:
            return 10.0
        case .wall, .gate:
            return 3.6
        case .defenseTower:
            return 8.0
        default:
            return 6.4
        }
    }

    public static func buildingVolume(
        origin: GridPoint,
        size: GridSize,
        kind: BuildingKind,
        field: Heightfield3D.Field
    ) -> Volume {
        let width = max(size.width, 1)
        let height = max(size.height, 1)
        let minX = Heightfield3D.worldX(gridX: Double(origin.x))
        let minZ = Heightfield3D.worldZ(gridY: Double(origin.y))
        let maxX = Heightfield3D.worldX(gridX: Double(origin.x + width))
        let maxZ = Heightfield3D.worldZ(gridY: Double(origin.y + height))
        let ground = field.height(
            gridX: Double(origin.x) + Double(width) * 0.5,
            gridY: Double(origin.y) + Double(height) * 0.5
        )
        let base = Camera3DMath.finite(ground, fallback: Heightfield3D.waterLevel)
        return Volume(
            min: Camera3DMath.WorldPoint(x: minX, y: base - 0.4, z: minZ),
            max: Camera3DMath.WorldPoint(x: maxX, y: base + buildingHeight(for: kind), z: maxZ)
        )
    }

    public static func unitVolume(
        gridX: Double,
        gridY: Double,
        field: Heightfield3D.Field,
        radius: Double = 0.85,
        height: Double = 1.9
    ) -> Volume {
        let x = Heightfield3D.worldX(gridX: Camera3DMath.finite(gridX) + 0.5)
        let z = Heightfield3D.worldZ(gridY: Camera3DMath.finite(gridY) + 0.5)
        let ground = Camera3DMath.finite(
            field.height(gridX: gridX + 0.5, gridY: gridY + 0.5),
            fallback: Heightfield3D.waterLevel
        )
        let r = max(0.35, Camera3DMath.finite(radius, fallback: 0.85))
        return Volume(
            min: Camera3DMath.WorldPoint(x: x - r, y: ground - 0.2, z: z - r),
            max: Camera3DMath.WorldPoint(x: x + r, y: ground + max(0.8, height), z: z + r)
        )
    }

    public static func rayAABB(
        origin: Camera3DMath.WorldPoint,
        direction: Camera3DMath.WorldPoint,
        volume: Volume
    ) -> Double? {
        guard let dir = Camera3DMath.normalize(direction) else { return nil }
        var tMin = 0.0
        var tMax = Camera3DMath.cameraZFar
        let axes: [(Double, Double, Double, Double)] = [
            (origin.x, dir.x, volume.min.x, volume.max.x),
            (origin.y, dir.y, volume.min.y, volume.max.y),
            (origin.z, dir.z, volume.min.z, volume.max.z)
        ]
        for (start, delta, minV, maxV) in axes {
            let lo = min(minV, maxV)
            let hi = max(minV, maxV)
            if abs(delta) < 1e-12 {
                if start < lo || start > hi { return nil }
                continue
            }
            var t1 = (lo - start) / delta
            var t2 = (hi - start) / delta
            if t1 > t2 { swap(&t1, &t2) }
            tMin = max(tMin, t1)
            tMax = min(tMax, t2)
            if tMin > tMax { return nil }
        }
        guard tMin.isFinite, tMin >= 0 else { return nil }
        return tMin
    }

    /// Far enough to cover a zoomed-out 100×100 village, short of the 2200 m camera far plane.
    public static func pickingMaxDistance(mapSize: Int) -> Double {
        let span = Heightfield3D.worldSize(mapSize: max(mapSize, 1))
        return min(Camera3DMath.cameraZFar, max(720, span * 3.2))
    }

    public static func heightfieldHit(
        origin: Camera3DMath.WorldPoint,
        direction: Camera3DMath.WorldPoint,
        field: Heightfield3D.Field,
        maxDistance: Double = Camera3DMath.cameraZFar
    ) -> (point: Camera3DMath.WorldPoint, distance: Double)? {
        guard let dir = Camera3DMath.normalize(direction) else { return nil }
        let limit = min(Camera3DMath.cameraZFar, max(1, Camera3DMath.finite(maxDistance, fallback: Camera3DMath.cameraZFar)))
        let step = 1.0
        var previousT = 0.0
        var previousY = Camera3DMath.finite(origin.y)
        var previousH = sampleHeight(field: field, origin: origin, direction: dir, distance: 0)
        var t = step
        while t <= limit {
            let y = origin.y + dir.y * t
            let height = sampleHeight(field: field, origin: origin, direction: dir, distance: t)
            if y.isFinite, height.isFinite, y <= height, previousY >= previousH - 0.02 {
                let refined = refineHeightfieldHit(
                    origin: origin,
                    direction: dir,
                    field: field,
                    low: previousT,
                    high: t
                )
                let point = Camera3DMath.WorldPoint(
                    x: origin.x + dir.x * refined,
                    y: origin.y + dir.y * refined,
                    z: origin.z + dir.z * refined
                )
                guard point.x.isFinite, point.y.isFinite, point.z.isFinite else { return nil }
                return (point, refined)
            }
            previousT = t
            previousY = y
            previousH = height
            t += step
        }
        return nil
    }

    public static func hitsBuildingVolume(
        viewX: Double,
        viewY: Double,
        viewWidth: Double,
        viewHeight: Double,
        pose: Camera3DMath.Pose,
        focusY: Double,
        origin: GridPoint,
        size: GridSize,
        kind: BuildingKind,
        field: Heightfield3D.Field
    ) -> Bool {
        guard let ray = Camera3DMath.screenRay(
            viewX: viewX,
            viewY: viewY,
            viewWidth: viewWidth,
            viewHeight: viewHeight,
            pose: pose,
            focusY: focusY
        ) else { return false }
        let volume = buildingVolume(origin: origin, size: size, kind: kind, field: field)
        return rayAABB(origin: ray.origin, direction: ray.direction, volume: volume) != nil
    }

    public static func pickTerrain(
        viewX: Double,
        viewY: Double,
        viewWidth: Double,
        viewHeight: Double,
        pose: Camera3DMath.Pose,
        focusY: Double,
        map: GameMap,
        field: Heightfield3D.Field
    ) -> Hit? {
        guard let ray = Camera3DMath.screenRay(
            viewX: viewX,
            viewY: viewY,
            viewWidth: viewWidth,
            viewHeight: viewHeight,
            pose: pose,
            focusY: focusY
        ) else { return nil }
        return terrainHit(ray: ray, map: map, field: field)
    }

    public static func pickVillage(
        viewX: Double,
        viewY: Double,
        viewWidth: Double,
        viewHeight: Double,
        pose: Camera3DMath.Pose,
        focusY: Double,
        state: GameState,
        field: Heightfield3D.Field
    ) -> Hit? {
        guard let ray = Camera3DMath.screenRay(
            viewX: viewX,
            viewY: viewY,
            viewWidth: viewWidth,
            viewHeight: viewHeight,
            pose: pose,
            focusY: focusY
        ) else { return nil }
        return pickVillage(ray: ray, state: state, field: field)
    }

    public static func pickVillage(
        ray: Camera3DMath.Ray,
        state: GameState,
        field: Heightfield3D.Field
    ) -> Hit? {
        var best: Hit?

        for unit in state.fieldUnits {
            let volume = unitVolume(gridX: unit.x, gridY: unit.y, field: field)
            if let distance = rayAABB(origin: ray.origin, direction: ray.direction, volume: volume) {
                let tile = Heightfield3D.tile(
                    containingWorldX: Heightfield3D.worldX(gridX: unit.x + 0.5),
                    z: Heightfield3D.worldZ(gridY: unit.y + 0.5),
                    mapSize: state.map.size
                )
                consider(
                    &best,
                    Hit(
                        tile: tile,
                        world: point(on: ray, distance: distance),
                        distance: distance,
                        fieldUnitID: unit.id
                    )
                )
            }
        }

        let sleeping = VillageLife.civiliansAreSleeping(at: state.gameTime)
        if !sleeping {
            for hunter in state.people where hunter.profession == .hunter {
                if VillageSelection.isIndoor(hunter, state: state) { continue }
                let volume = unitVolume(gridX: hunter.x, gridY: hunter.y, field: field)
                if let distance = rayAABB(origin: ray.origin, direction: ray.direction, volume: volume) {
                    let tile = Heightfield3D.tile(
                        containingWorldX: Heightfield3D.worldX(gridX: hunter.x + 0.5),
                        z: Heightfield3D.worldZ(gridY: hunter.y + 0.5),
                        mapSize: state.map.size
                    )
                    consider(
                        &best,
                        Hit(
                            tile: tile,
                            world: point(on: ray, distance: distance),
                            distance: distance,
                            hunterID: hunter.id
                        )
                    )
                }
            }
        }

        for building in state.buildings {
            let volume = buildingVolume(
                origin: building.origin,
                size: building.footprint,
                kind: building.kind,
                field: field
            )
            if let distance = rayAABB(origin: ray.origin, direction: ray.direction, volume: volume) {
                consider(
                    &best,
                    Hit(
                        tile: building.center,
                        world: point(on: ray, distance: distance),
                        distance: distance,
                        buildingID: building.id
                    )
                )
            }
        }

        if let terrain = terrainHit(ray: ray, map: state.map, field: field) {
            consider(&best, terrain)
        }
        if let best {
            return VillageSelection.pickPrefersBuilding(hit: best, state: state)
        }
        return best
    }

    public static func pickBattle(
        viewX: Double,
        viewY: Double,
        viewWidth: Double,
        viewHeight: Double,
        pose: Camera3DMath.Pose,
        focusY: Double,
        battle: BattleState,
        field: Heightfield3D.Field
    ) -> Hit? {
        guard let ray = Camera3DMath.screenRay(
            viewX: viewX,
            viewY: viewY,
            viewWidth: viewWidth,
            viewHeight: viewHeight,
            pose: pose,
            focusY: focusY
        ) else { return nil }
        return pickBattle(ray: ray, battle: battle, field: field)
    }

    public static func pickBattle(
        ray: Camera3DMath.Ray,
        battle: BattleState,
        field: Heightfield3D.Field
    ) -> Hit? {
        var best: Hit?
        for unit in battle.units where unit.hp > 0 {
            let volume = unitVolume(gridX: unit.x, gridY: unit.y, field: field)
            if let distance = rayAABB(origin: ray.origin, direction: ray.direction, volume: volume) {
                let tile = GridPoint(
                    min(max(Int(unit.x.rounded()), 0), max(battle.map.size - 1, 0)),
                    min(max(Int(unit.y.rounded()), 0), max(battle.map.size - 1, 0))
                )
                consider(
                    &best,
                    Hit(
                        tile: tile,
                        world: point(on: ray, distance: distance),
                        distance: distance,
                        battleUnitID: unit.id
                    )
                )
            }
        }
        for building in battle.buildings where building.hp > 0 {
            let width = (building.tiles.map(\.x).max() ?? building.origin.x) - building.origin.x + 1
            let height = (building.tiles.map(\.y).max() ?? building.origin.y) - building.origin.y + 1
            let volume = buildingVolume(
                origin: building.origin,
                size: GridSize(max(width, 1), max(height, 1)),
                kind: building.kind,
                field: field
            )
            if let distance = rayAABB(origin: ray.origin, direction: ray.direction, volume: volume) {
                let tile = building.tiles.first ?? building.origin
                consider(
                    &best,
                    Hit(
                        tile: tile,
                        world: point(on: ray, distance: distance),
                        distance: distance,
                        buildingID: building.id
                    )
                )
            }
        }
        if let terrain = terrainHit(ray: ray, map: battle.map, field: field) {
            consider(&best, terrain)
        }
        return best
    }

    private static func terrainHit(
        ray: Camera3DMath.Ray,
        map: GameMap,
        field: Heightfield3D.Field
    ) -> Hit? {
        guard let hit = heightfieldHit(
            origin: ray.origin,
            direction: ray.direction,
            field: field,
            maxDistance: pickingMaxDistance(mapSize: map.size)
        ) else {
            return nil
        }
        let tile = Heightfield3D.tile(
            containingWorldX: hit.point.x,
            z: hit.point.z,
            mapSize: map.size
        )
        return Hit(tile: tile, world: hit.point, distance: hit.distance)
    }

    private static func consider(_ best: inout Hit?, _ candidate: Hit) {
        guard candidate.distance.isFinite, candidate.distance >= 0 else { return }
        if let current = best, current.distance <= candidate.distance { return }
        best = candidate
    }

    private static func point(on ray: Camera3DMath.Ray, distance: Double) -> Camera3DMath.WorldPoint {
        let dir = Camera3DMath.normalize(ray.direction) ?? ray.direction
        let t = Camera3DMath.finite(distance)
        return Camera3DMath.WorldPoint(
            x: ray.origin.x + dir.x * t,
            y: ray.origin.y + dir.y * t,
            z: ray.origin.z + dir.z * t
        )
    }

    private static func sampleHeight(
        field: Heightfield3D.Field,
        origin: Camera3DMath.WorldPoint,
        direction: Camera3DMath.WorldPoint,
        distance: Double
    ) -> Double {
        let x = origin.x + direction.x * distance
        let z = origin.z + direction.z * distance
        return field.height(
            gridX: Heightfield3D.gridX(worldX: x),
            gridY: Heightfield3D.gridY(worldZ: z)
        )
    }

    private static func refineHeightfieldHit(
        origin: Camera3DMath.WorldPoint,
        direction: Camera3DMath.WorldPoint,
        field: Heightfield3D.Field,
        low: Double,
        high: Double
    ) -> Double {
        var lo = low
        var hi = high
        for _ in 0..<10 {
            let mid = (lo + hi) * 0.5
            let y = origin.y + direction.y * mid
            let height = sampleHeight(field: field, origin: origin, direction: direction, distance: mid)
            if y <= height {
                hi = mid
            } else {
                lo = mid
            }
        }
        return hi
    }
}
