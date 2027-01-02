import Foundation

public struct PlacementDraft: Equatable, Sendable {
    public enum Mode: Equatable, Sendable {
        case construct(BuildingKind)
        case relocate(buildingID: Int)
        case castle
    }

    public var mode: Mode
    public var origin: GridPoint
    public var rotation: Int

    public init(mode: Mode, origin: GridPoint, rotation: Int = 0) {
        self.mode = mode
        self.origin = origin
        self.rotation = Relocation.normalizedRotation(rotation)
    }

    public var buildingKind: BuildingKind {
        switch mode {
        case .construct(let kind): return kind
        case .relocate: return .castle
        case .castle: return .castle
        }
    }
}

public enum PlacementFlow {
    public static func nearestValidOrigin(
        kind: BuildingKind,
        around cameraTile: GridPoint,
        rotation: Int,
        state: GameState
    ) -> GridPoint {
        let occupied = state.occupiedTiles()
        if kind == .castle {
            if Placement.validate(kind: .castle, origin: cameraTile, rotation: 0, state: state, occupied: occupied) == nil {
                return cameraTile
            }
        } else if Placement.validate(kind: kind, origin: cameraTile, rotation: rotation, state: state, occupied: occupied) == nil {
            return cameraTile
        }

        var best: GridPoint?
        var bestDist = Int.max
        let maxRadius = 18
        for radius in 0...maxRadius {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    if max(abs(dx), abs(dy)) != radius { continue }
                    let origin = GridPoint(cameraTile.x + dx, cameraTile.y + dy)
                    let valid: Bool
                    if kind == .castle {
                        valid = Placement.validate(kind: .castle, origin: origin, rotation: 0, state: state, occupied: occupied) == nil
                    } else {
                        valid = Placement.validate(kind: kind, origin: origin, rotation: rotation, state: state, occupied: occupied) == nil
                    }
                    if valid {
                        let dist = cameraTile.manhattan(to: origin)
                        if dist < bestDist {
                            bestDist = dist
                            best = origin
                        }
                    }
                }
            }
            if best != nil { return best! }
        }
        return cameraTile
    }

    public static func beginConstruct(
        kind: BuildingKind,
        cameraTile: GridPoint,
        state: GameState
    ) -> PlacementDraft {
        let origin = nearestValidOrigin(kind: kind, around: cameraTile, rotation: 0, state: state)
        return PlacementDraft(mode: kind == .castle ? .castle : .construct(kind), origin: origin, rotation: 0)
    }

    public static func beginRelocate(
        building: Building,
        cameraTile: GridPoint? = nil
    ) -> PlacementDraft {
        _ = cameraTile
        return PlacementDraft(mode: .relocate(buildingID: building.id), origin: building.origin, rotation: building.rotation)
    }

    public static func move(_ draft: PlacementDraft, to origin: GridPoint) -> PlacementDraft {
        var next = draft
        next.origin = origin
        return next
    }

    public static func grabOffset(origin: GridPoint, finger: GridPoint) -> GridPoint {
        GridPoint(origin.x - finger.x, origin.y - finger.y)
    }

    public static func origin(finger: GridPoint, grabOffset: GridPoint) -> GridPoint {
        GridPoint(finger.x + grabOffset.x, finger.y + grabOffset.y)
    }

    public static func footprintContains(
        kind: BuildingKind,
        origin: GridPoint,
        rotation: Int,
        tile: GridPoint
    ) -> Bool {
        Placement.footprintTiles(kind: kind, origin: origin, rotation: rotation).contains(tile)
    }

    public static func rotate(_ draft: PlacementDraft) -> PlacementDraft {
        var next = draft
        next.rotation = Relocation.normalizedRotation(draft.rotation + 1)
        return next
    }

    public static func isValid(_ draft: PlacementDraft, state: GameState) -> Bool {
        switch draft.mode {
        case .castle:
            return Placement.validate(kind: .castle, origin: draft.origin, rotation: 0, state: state) == nil
        case .construct(let kind):
            return Placement.validate(kind: kind, origin: draft.origin, rotation: draft.rotation, state: state) == nil
        case .relocate(let buildingID):
            guard let building = state.building(id: buildingID) else { return false }
            return Relocation.validate(building: building, origin: draft.origin, rotation: draft.rotation, state: state) == nil
        }
    }

    /// Finger lift must never call this. Construction and relocation happen only after an explicit confirm.
    @discardableResult
    public static func confirm(_ draft: PlacementDraft, engine: GameEngine) -> String? {
        guard isValid(draft, state: engine.state) else {
            return "To miejsce jest niedozwolone."
        }
        switch draft.mode {
        case .castle:
            if engine.placeCastle(at: draft.origin) != nil {
                return "Tu nie można postawić zamku."
            }
            return nil
        case .construct(let kind):
            if engine.placeBuilding(kind: kind, origin: draft.origin, rotation: draft.rotation) != nil {
                return "Nie można rozpocząć budowy w tym miejscu."
            }
            return nil
        case .relocate(let buildingID):
            if engine.moveBuilding(id: buildingID, to: draft.origin, rotation: draft.rotation) != nil {
                return "Nie można przesunąć budynku w to miejsce."
            }
            return nil
        }
    }
}
