import Foundation

/// Dirty-only village building nodes must still refresh when a GLTF template
/// finishes loading. Gameplay fields alone are not enough: a node created
/// before its model was cached would otherwise stay on the brown fallback box.
public enum BuildingVisualSync {
    public static func requiredStaticModelKeys(kind: BuildingKind, phase: BuildingPhase) -> [String] {
        if kind == .wall {
            return ["buildings/wall"]
        }
        if kind == .defenseTower {
            return ["buildings/defenseTower", "buildings/wall"]
        }
        switch phase {
        case .constructing, .upgrading, .demolishing:
            return ["buildings/construction"]
        case .active:
            return ["buildings/\(kind.rawValue)"]
        }
    }

    public static func modelAvailabilityToken(keys: [String], loadedModelKeys: Set<String>) -> String {
        keys.map { loadedModelKeys.contains($0) ? "1" : "0" }.joined()
    }

    public static func nodeSignature(
        id: Int,
        kind: BuildingKind,
        phase: BuildingPhase,
        rotation: Int,
        level: Int,
        origin: GridPoint,
        wallNeighborToken: String? = nil,
        towerConnectionCount: Int? = nil,
        loadedModelKeys: Set<String>
    ) -> String {
        let keys = requiredStaticModelKeys(kind: kind, phase: phase)
        var signature = "\(id):\(kind.rawValue):\(phase.rawValue):\(rotation):\(level):\(origin.x),\(origin.y)"
        signature += ":models:\(modelAvailabilityToken(keys: keys, loadedModelKeys: loadedModelKeys))"
        if let wallNeighborToken {
            signature += ":links:\(wallNeighborToken)"
        }
        if let towerConnectionCount {
            signature += ":tower:\(towerConnectionCount)"
        }
        return signature
    }

    public static func shouldRebuildNode(
        existingSignature: String?,
        newSignature: String,
        nodePresent: Bool
    ) -> Bool {
        !nodePresent || existingSignature != newSignature
    }

    /// True when a fallback box is still on screen even though every required
    /// template is now cached and the node should be replaced.
    public static func mustRefreshPlaceholder(
        showingFallback: Bool,
        requiredKeys: [String],
        loadedModelKeys: Set<String>
    ) -> Bool {
        showingFallback && !requiredKeys.isEmpty && requiredKeys.allSatisfy { loadedModelKeys.contains($0) }
    }
}
