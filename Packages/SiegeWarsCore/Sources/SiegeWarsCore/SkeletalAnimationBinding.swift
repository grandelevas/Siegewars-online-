import Foundation

/// Helpers for GLTFKit2 SceneKit clips. GLTFKit2 writes one track per bone as
/// `/boneName.orientation` (or `.position` / `.scale`). Those names collide when
/// several cloned characters share the same 65-bone rig, so each instance must
/// play a clip whose key paths use that clone's unique node names.
public enum SkeletalAnimationBinding {
    public static func boneName(inGLTFKitKeyPath keyPath: String) -> String? {
        guard keyPath.hasPrefix("/") else { return nil }
        let rest = keyPath.dropFirst()
        guard let dot = rest.firstIndex(of: ".") else { return nil }
        let name = String(rest[..<dot])
        return name.isEmpty ? nil : name
    }

    public static func retargetKeyPath(_ keyPath: String, rename: [String: String]) -> String {
        guard let bone = boneName(inGLTFKitKeyPath: keyPath), let unique = rename[bone] else {
            return keyPath
        }
        let suffix = keyPath.dropFirst().dropFirst(bone.count)
        return "/\(unique)\(suffix)"
    }

    public static func uniquedName(_ original: String, prefix: String) -> String {
        prefix + original
    }
}
