import Foundation

/// Helpers for GLTFKit2 SceneKit clips and cloned skinned rigs.
///
/// GLTFKit2 0.5.17 writes one `CAKeyframeAnimation` per bone as
/// `/boneName.orientation`, `/boneName.position`, or `/boneName.scale`.
/// Those leading-slash paths are resolved from the **scene root**, so every
/// cloned villager that still shares the Quaternius bone names can bind to
/// the wrong node — or to none. v2.0.11 renamed clones and rewrote those
/// paths, but SceneKit name lookup plus `SCNNode.clone()` skinner sharing
/// still left the visible mesh in the bind-pose T-pose.
///
/// The reliable binding is:
/// 1. Give each clone its own `SCNSkinner` whose `bones` / `skeleton` are
///    nodes from that clone.
/// 2. Attach each track **directly** to the cloned bone `SCNNode` with a
///    local key path (`orientation` / `position` / `scale`).
public enum SkeletalAnimationBinding {
    public struct Track: Equatable, Sendable {
        public var boneName: String
        public var property: String

        public init(boneName: String, property: String) {
            self.boneName = boneName
            self.property = property
        }
    }

    /// GLTFKit2 key path (`/pelvis.orientation`) or a local SceneKit path
    /// (`orientation`) paired with an already-known bone name.
    public static func parseTrack(keyPath: String, fallbackBoneName: String? = nil) -> Track? {
        let trimmed = keyPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasPrefix("/") {
            let rest = trimmed.dropFirst()
            guard let dot = rest.firstIndex(of: ".") else { return nil }
            let bone = String(rest[..<dot])
            let property = String(rest[rest.index(after: dot)...])
            guard !bone.isEmpty, let local = localProperty(property) else { return nil }
            return Track(boneName: bone, property: local)
        }

        if let dot = trimmed.firstIndex(of: ".") {
            let bone = String(trimmed[..<dot])
            let property = String(trimmed[trimmed.index(after: dot)...])
            if !bone.isEmpty, let local = localProperty(property) {
                return Track(boneName: bone, property: local)
            }
        }

        if let local = localProperty(trimmed), let bone = fallbackBoneName, !bone.isEmpty {
            return Track(boneName: bone, property: local)
        }
        return nil
    }

    public static func localProperty(_ raw: String) -> String? {
        switch raw {
        case "orientation", "rotation", "eulerAngles", "transform":
            return raw == "rotation" ? "orientation" : raw
        case "position", "translation":
            return "position"
        case "scale":
            return "scale"
        default:
            if raw.hasPrefix("orientation") { return "orientation" }
            if raw.hasPrefix("position") || raw.hasPrefix("translation") { return "position" }
            if raw.hasPrefix("scale") { return "scale" }
            return nil
        }
    }

    /// glTF channel path (`rotation` / `translation` / `scale`) to the
    /// SceneKit property GLTFKit2 writes on the bone node.
    public static func sceneKitProperty(forGLTFChannel path: String) -> String? {
        switch path {
        case "rotation": return "orientation"
        case "translation": return "position"
        case "scale": return "scale"
        default: return nil
        }
    }

    public static func boneName(inGLTFKitKeyPath keyPath: String) -> String? {
        parseTrack(keyPath: keyPath)?.boneName
    }

    public static func retargetKeyPath(_ keyPath: String, rename: [String: String]) -> String {
        guard let track = parseTrack(keyPath: keyPath), let unique = rename[track.boneName] else {
            return keyPath
        }
        return "/\(unique).\(track.property)"
    }

    public static func uniquedName(_ original: String, prefix: String) -> String {
        prefix + original
    }

    /// True when every animation target exists on the destination rig.
    public static func tracksBind(targets: Set<String>, joints: Set<String>) -> Bool {
        !targets.isEmpty && targets.isSubset(of: joints)
    }

    /// Bind-pose T-pose is the Quaternius rest pose. Idle / Walk rotate the
    /// upper arms ~70° away from that pose, so a visible T-pose means the
    /// clip never reached the skinned mesh.
    public static let humanUpperArmBones = ["upperarm_l", "upperarm_r"]
}
