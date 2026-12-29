import Foundation
import GLTFKit2
import SceneKit
import SiegeWarsCore

struct Model3DManifest: Decodable {
    var oneShotClips: [String]
    var assets: [String: Asset]

    struct Asset: Decodable {
        var file: String
        var animationLibrary: String?
    }
}

final class Model3DLibrary: @unchecked Sendable {
    static let shared = Model3DLibrary()

    private let lock = NSLock()
    private var staticRoots: [String: SCNNode] = [:]
    private var skinnedRoots: [String: SCNNode] = [:]
    private var embeddedAnimations: [String: [String: SCNAnimation]] = [:]
    private var maleClips: [String: SCNAnimation] = [:]
    private var femaleClips: [String: SCNAnimation] = [:]
    private var oneShot: Set<String> = []
    private var loaded = false
    private var loadingTask: Task<Void, Never>?

    var isReady: Bool {
        lock.lock()
        defer { lock.unlock() }
        return loaded
    }

    func loadIfNeeded() async {
        if isReady { return }
        if let loadingTask {
            await loadingTask.value
            return
        }
        let task = Task.detached(priority: .userInitiated) { [weak self] in
            await self?.loadAll()
        }
        loadingTask = task
        await task.value
    }

    func instantiateStatic(_ key: String) -> SCNNode? {
        lock.lock()
        let root = staticRoots[key]
        lock.unlock()
        guard let root else { return nil }
        let clone = SceneKitClone.cloneSharingGeometry(root)
        Material3D.prepareLoadedMaterials(on: clone, wind: key.hasPrefix("nature/"))
        return clone
    }

    func instantiateSkinned(_ key: String) -> SCNNode? {
        lock.lock()
        let root = skinnedRoots[key]
        lock.unlock()
        guard let root else { return nil }
        let clone = SceneKitClone.cloneSkinned(root)
        Material3D.prepareLoadedMaterials(on: clone, wind: false)
        return clone
    }

    func playCharacterClip(_ name: String, on node: SCNNode, female: Bool, loop: Bool? = nil) {
        lock.lock()
        let clip = (female ? femaleClips : maleClips)[name] ?? maleClips[name]
        let oneshot = oneShot.contains(name)
        lock.unlock()
        guard let clip else { return }
        attach(clip: clip, named: name, on: node, loop: loop ?? !oneshot)
    }

    func playEmbeddedClip(_ name: String, asset key: String, on node: SCNNode, loop: Bool = true, speed: CGFloat = 1) {
        lock.lock()
        let clip = embeddedAnimations[key]?[name]
        lock.unlock()
        guard let clip else { return }
        attach(clip: clip, named: name, on: node, loop: loop, speed: speed)
    }

    func pauseAnimations(on node: SCNNode, paused: Bool) {
        for key in node.animationKeys {
            node.animationPlayer(forKey: key)?.paused = paused
        }
        node.enumerateChildNodes { child, _ in
            for key in child.animationKeys {
                child.animationPlayer(forKey: key)?.paused = paused
            }
        }
    }

    func isOneShot(_ name: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return oneShot.contains(name)
    }

    private func attach(clip: SCNAnimation, named: String, on node: SCNNode, loop: Bool, speed: CGFloat = 1) {
        if node.animationPlayer(forKey: named) != nil {
            node.animationPlayer(forKey: named)?.play()
            return
        }
        for key in node.animationKeys where key != named {
            node.removeAnimation(forKey: key, blendOutDuration: 0.12)
        }
        let animation = clip.copy() as? SCNAnimation ?? clip
        animation.usesSceneTimeBase = false
        animation.repeatCount = loop ? .greatestFiniteMagnitude : 1
        animation.blendInDuration = 0.12
        animation.blendOutDuration = 0.12
        let player = SCNAnimationPlayer(animation: animation)
        player.speed = speed
        node.addAnimationPlayer(player, forKey: named)
        player.play()
    }

    private func loadAll() async {
        guard let root = modelsRoot() else { return }
        let manifest = loadManifest(root: root)
        var nextOneShot = Set(manifest?.oneShotClips ?? [])
        if nextOneShot.isEmpty {
            nextOneShot = ["SwordAttack", "SwordCombo", "SpearThrust", "BowShoot", "Hit", "Death", "Block"]
        }

        var nextStatic: [String: SCNNode] = [:]
        var nextSkinned: [String: SCNNode] = [:]
        var nextEmbedded: [String: [String: SCNAnimation]] = [:]

        let keys = manifest?.assets.keys.sorted() ?? fallbackKeys(root: root)
        for key in keys {
            let file = manifest?.assets[key]?.file ?? "\(key).gltf"
            let url = root.appendingPathComponent(file)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            guard let loaded = await loadScene(url: url) else { continue }
            let container = SCNNode()
            for child in loaded.scene.rootNode.childNodes {
                container.addChildNode(child)
            }
            if key.hasPrefix("characters/") {
                nextSkinned[key] = container
            } else if key.hasPrefix("animals/") {
                nextSkinned[key] = container
                nextEmbedded[key] = loaded.animations
            } else {
                nextStatic[key] = container
            }
        }

        let male = await loadAnimations(root.appendingPathComponent("characters/anims_male.glb"))
        let female = await loadAnimations(root.appendingPathComponent("characters/anims_female.glb"))

        lock.lock()
        staticRoots = nextStatic
        skinnedRoots = nextSkinned
        embeddedAnimations = nextEmbedded
        maleClips = male
        femaleClips = female
        oneShot = nextOneShot
        loaded = !nextStatic.isEmpty || !nextSkinned.isEmpty
        lock.unlock()
    }

    private func modelsRoot() -> URL? {
        if let url = Bundle.main.url(forResource: "Models3D", withExtension: nil) {
            return url
        }
        if let url = Bundle.main.resourceURL?.appendingPathComponent("Models3D"),
           FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        return nil
    }

    private func loadManifest(root: URL) -> Model3DManifest? {
        let url = root.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Model3DManifest.self, from: data)
    }

    private func fallbackKeys(root: URL) -> [String] {
        var keys: [String] = []
        for folder in ["buildings", "nature", "characters", "animals"] {
            let dir = root.appendingPathComponent(folder)
            let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
            for file in files where file.hasSuffix(".gltf") || file.hasSuffix(".glb") {
                let name = (file as NSString).deletingPathExtension
                if name.hasPrefix("anims_") { continue }
                keys.append("\(folder)/\(name)")
            }
        }
        return keys
    }

    private struct LoadedScene {
        var scene: SCNScene
        var animations: [String: SCNAnimation]
    }

    private func loadScene(url: URL) async -> LoadedScene? {
        await withCheckedContinuation { continuation in
            let resumeOnce = ResumeOnce<LoadedScene?>(continuation)
            GLTFAsset.load(with: url, options: [:]) { _, status, asset, error, _ in
                if status == .error || (error != nil && status != .complete) {
                    resumeOnce.finish(nil)
                    return
                }
                guard status == .complete, let asset else {
                    if status == .complete {
                        resumeOnce.finish(nil)
                    }
                    return
                }
                let source = GLTFSCNSceneSource(asset: asset)
                guard let scene = source.defaultScene else {
                    resumeOnce.finish(nil)
                    return
                }
                var animations: [String: SCNAnimation] = [:]
                for animation in source.animations {
                    animations[animation.name] = animation.animationPlayer.animation
                }
                resumeOnce.finish(LoadedScene(scene: scene, animations: animations))
            }
        }
    }

    private func loadAnimations(_ url: URL) async -> [String: SCNAnimation] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        return await loadScene(url: url)?.animations ?? [:]
    }
}

private final class ResumeOnce<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Never>?

    init(_ continuation: CheckedContinuation<T, Never>) {
        self.continuation = continuation
    }

    func finish(_ value: T) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}
