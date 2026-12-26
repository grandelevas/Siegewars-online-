import Foundation

public enum Tactics {
    public static func facing(from origin: (x: Double, y: Double), to target: (x: Double, y: Double)) -> Double {
        atan2(target.y - origin.y, target.x - origin.x)
    }

    public static func normalizedAngle(_ angle: Double) -> Double {
        var value = angle
        while value > .pi { value -= 2 * .pi }
        while value < -.pi { value += 2 * .pi }
        return value
    }

    public static func aspect(attacker: (x: Double, y: Double), target: (x: Double, y: Double), targetFacing: Double) -> AttackAspect {
        let incoming = facing(from: target, to: attacker)
        let delta = abs(normalizedAngle(incoming - targetFacing))
        if delta >= (.pi * 0.66) {
            return .rear
        }
        if delta >= (.pi * 0.33) {
            return .flank
        }
        return .front
    }

    public static func damageMultiplier(aspect: AttackAspect, targetKind: UnitKind) -> Double {
        switch aspect {
        case .front:
            return 1.0
        case .flank:
            return Catalog.flankDamageMultiplier + (targetKind == .archer ? 0.15 : 0)
        case .rear:
            return Catalog.rearDamageMultiplier + (targetKind == .archer ? Catalog.archerRearBonus : 0)
        }
    }

    public static func scoutDetectionRadius(stealth: Bool, hiddenInForest: Bool, ambushCover: Bool = false) -> Double {
        if hiddenInForest {
            return Catalog.scoutHiddenDetectRadius
        }
        if ambushCover {
            return min(Catalog.mountainTrailDetectRadius, stealth ? Catalog.scoutStealthDetectRadius : Catalog.mountainTrailDetectRadius)
        }
        if stealth {
            return Catalog.scoutStealthDetectRadius
        }
        return Catalog.scoutDetectRadius
    }

    public static func ambushMultiplier(attackerOnTrail: Bool, firstStrike: Bool) -> Double {
        attackerOnTrail && firstStrike ? Catalog.mountainAmbushMultiplier : 1.0
    }

    public static func canDetectScout(
        observer: (x: Double, y: Double),
        scout: (x: Double, y: Double),
        stealth: Bool,
        hiddenInForest: Bool,
        ambushCover: Bool = false
    ) -> Bool {
        let radius = scoutDetectionRadius(stealth: stealth, hiddenInForest: hiddenInForest, ambushCover: ambushCover)
        return hypot(observer.x - scout.x, observer.y - scout.y) <= radius
    }

    public static func isHiddenInForest(map: GameMap, x: Double, y: Double) -> Bool {
        ForestEcology.coverNearby(on: map, x: x, y: y)
    }
}

public struct Wildlife: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var kind: WildlifeKind
    public var x: Double
    public var y: Double
    public var homeX: Double
    public var homeY: Double
    public var wanderAngle: Double

    public init(id: Int, kind: WildlifeKind, x: Double, y: Double) {
        self.id = id
        self.kind = kind
        self.x = x
        self.y = y
        self.homeX = x
        self.homeY = y
        self.wanderAngle = Double(id % 12) * 0.5
    }
}

public struct HunterOuting: Codable, Equatable, Sendable {
    public var personID: Int
    public var buildingID: Int
    public var phase: HunterPhase
    public var targetWildlifeID: Int?
    public var carryingGame: Bool
    public var phaseTime: Double
    public var path: [GridPoint]
    public var pathIndex: Int
    public var moveProgress: Double

    public init(personID: Int, buildingID: Int) {
        self.personID = personID
        self.buildingID = buildingID
        self.phase = .atLodge
        self.targetWildlifeID = nil
        self.carryingGame = false
        self.phaseTime = 0
        self.path = []
        self.pathIndex = 0
        self.moveProgress = 0
    }
}

public struct FieldUnit: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var kind: FieldUnitKind
    public var soldierID: Int?
    public var x: Double
    public var y: Double
    public var facing: Double
    public var stealth: Bool
    public var destination: GridPoint?
    public var path: [GridPoint]
    public var pathIndex: Int
    public var moveProgress: Double

    public init(id: Int, kind: FieldUnitKind, x: Double, y: Double, soldierID: Int? = nil) {
        self.id = id
        self.kind = kind
        self.soldierID = soldierID
        self.x = x
        self.y = y
        self.facing = 0
        self.stealth = false
        self.destination = nil
        self.path = []
        self.pathIndex = 0
        self.moveProgress = 0
    }

    public var hiddenInForest: Bool {
        false
    }
}
