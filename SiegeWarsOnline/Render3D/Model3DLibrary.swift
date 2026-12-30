import Foundation
import QuartzCore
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
    private var inflight: Set<String> = []
    private var manifestCache: Model3DManifest?
    private var modelsRootCache: URL?
    private var loadRevision = 0
    private var cloneSerial = 0
    private var clipsReady = false

    var isReady: Bool {
        lock.lock()
        defer { lock.unlock() }
        return loaded
    }

    var revision: Int {
        lock.lock()
        defer { lock.unlock() }
        return loadRevision
    }

    func loadIfNeeded() async {
        if isReady { return }
        if let loadingTask {
            await loadingTask.value
            return
        }
        let task = Task.detached(priority: .userInitiated) { [weak self] in
            await self?.loadPriorityThenRest()
        }
        loadingTask = Task {
            await task.value
        }
        await task.value
    }

    func requestLoad(_ key: String) {
        lock.lock()
        let already = staticRoots[key] != nil || skinnedRoots[key] != nil || inflight.contains(key)
        if !already {
            inflight.insert(key)
        }
        lock.unlock()
        guard !already else { return }
        Task.detached(priority: .utility) { [weak self] in
            await self?.loadOne(key)
        }
    }

    func instantiateStatic(_ key: String) -> SCNNode? {
        lock.lock()
        let root = staticRoots[key]
        lock.unlock()
        guard let root else {
            requestLoad(key)
            return nil
        }
        let clone = SceneKitClone.cloneSharingGeometry(root)
        Material3D.prepareLoadedMaterials(on: clone, wind: key.hasPrefix("nature/"))
        return clone
    }

    func instantiateSkinned(_ key: String) -> SCNNode? {
        lock.lock()
        let root = skinnedRoots[key]
        lock.unlock()
        guard let root else {
            requestLoad(key)
            return nil
        }
        let clone = SceneKitClone.cloneSkinned(root)
        uniquifyClonedRig(clone)
        Material3D.prepareLoadedMaterials(on: clone, wind: false)
        return clone
    }

    func playCharacterClip(_ name: String, on node: SCNNode, female: Bool, loop: Bool? = nil, speed: CGFloat = 1) {
        lock.lock()
        let clip = (female ? femaleClips : maleClips)[name] ?? maleClips[name] ?? (female ? femaleClips : maleClips)["Idle"] ?? maleClips["Idle"]
        let oneshot = oneShot.contains(name)
        lock.unlock()
        guard let clip else { return }
        attach(clip: clip, named: name, on: node, loop: loop ?? !oneshot, speed: speed)
    }

    func animationRoot(on node: SCNNode) -> SCNNode {
        node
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

    func markFallbackPerson(_ node: SCNNode) {
        if node.userData == nil {
            node.userData = NSMutableDictionary()
        }
        node.userData?["fallbackPerson"] = true
    }

    func isFallbackPerson(_ node: SCNNode) -> Bool {
        (node.userData?["fallbackPerson"] as? Bool) == true
    }

    private func attach(clip: SCNAnimation, named: String, on node: SCNNode, loop: Bool, speed: CGFloat = 1) {
        if let existing = node.animationPlayer(forKey: named) {
            existing.speed = speed
            existing.play()
            return
        }
        for key in node.animationKeys where key != named {
            node.removeAnimation(forKey: key, blendOutDuration: 0.12)
        }
        let animation = retarget(clip: clip, onto: node)
        animation.usesSceneTimeBase = false
        animation.repeatCount = loop ? .greatestFiniteMagnitude : 1
        animation.blendInDuration = 0.12
        animation.blendOutDuration = 0.12
        animation.isRemovedOnCompletion = false
        animation.isAppliedOnCompletion = true
        let player = SCNAnimationPlayer(animation: animation)
        player.speed = speed
        node.addAnimationPlayer(player, forKey: named)
        player.play()
    }

    /// Give every cloned bone a unique name, then rewrite GLTFKit2 `/bone.orientation`
    /// tracks so SceneKit binds the clip to this instance instead of the first match.
    private func uniquifyClonedRig(_ root: SCNNode) {
        lock.lock()
        cloneSerial += 1
        let prefix = "c\(cloneSerial)_"
        lock.unlock()
        var rename: [String: String] = [:]
        func walk(_ node: SCNNode) {
            if let name = node.name, !name.isEmpty {
                let unique = SkeletalAnimationBinding.uniquedName(name, prefix: prefix)
                rename[name] = unique
                node.name = unique
            }
            node.childNodes.forEach(walk)
        }
        walk(root)
        if root.userData == nil {
            root.userData = NSMutableDictionary()
        }
        root.userData?["animRename"] = rename as NSDictionary
    }

    private func renameMap(on node: SCNNode) -> [String: String] {
        if let stored = node.userData?["animRename"] as? [String: String] {
            return stored
        }
        if let stored = node.userData?["animRename"] as? NSDictionary {
            var rename: [String: String] = [:]
            for (key, value) in stored {
                if let key = key as? String, let value = value as? String {
                    rename[key] = value
                }
            }
            return rename
        }
        return [:]
    }

    private func retarget(clip: SCNAnimation, onto node: SCNNode) -> SCNAnimation {
        let rename = renameMap(on: node)
        let source = CAAnimation(scnAnimation: clip)
        guard let copied = source.copy() as? CAAnimation else {
            return (clip.copy() as? SCNAnimation) ?? clip
        }
        rewriteKeyPaths(copied, rename: rename)
        return SCNAnimation(caAnimation: copied)
    }

    private func rewriteKeyPaths(_ animation: CAAnimation, rename: [String: String]) {
        if let group = animation as? CAAnimationGroup {
            group.animations = (group.animations ?? []).map { sub in
                let copy = (sub.copy() as? CAAnimation) ?? sub
                rewriteKeyPaths(copy, rename: rename)
                return copy
            }
            return
        }
        guard let keyPath = animation.keyPath else { return }
        animation.keyPath = SkeletalAnimationBinding.retargetKeyPath(keyPath, rename: rename)
    }

    private func loadPriorityThenRest() async {
        guard let root = modelsRoot() else { return }
        let manifest = loadManifest(root: root)
        var nextOneShot = Set(manifest?.oneShotClips ?? [])
        if nextOneShot.isEmpty {
            nextOneShot = ["SwordAttack", "SwordCombo", "SpearThrust", "BowShoot", "Hit", "Death", "Block"]
        }
        lock.lock()
        oneShot = nextOneShot
        manifestCache = manifest
        modelsRootCache = root
        lock.unlock()

        let male = await loadAnimations(root.appendingPathComponent("characters/anims_male.glb"))
        let female = await loadAnimations(root.appendingPathComponent("characters/anims_female.glb"))
        lock.lock()
        maleClips = male
        femaleClips = female
        clipsReady = !male.isEmpty || !female.isEmpty
        lock.unlock()

        let keys = manifest?.assets.keys.sorted() ?? fallbackKeys(root: root)
        let priority = keys.filter(isPriorityKey)
        for key in priority {
            await loadOne(key)
        }

        lock.lock()
        loaded = !staticRoots.isEmpty || !skinnedRoots.isEmpty
        loadRevision += 1
        lock.unlock()

        let rest = keys.filter { !isPriorityKey($0) }
        Task.detached(priority: .utility) { [weak self] in
            for key in rest {
                await self?.loadOne(key)
            }
        }
    }

    private func isPriorityKey(_ key: String) -> Bool {
        if key.hasPrefix("nature/") || key.hasPrefix("characters/") || key.hasPrefix("animals/") {
            return true
        }
        switch key {
        case "buildings/castle", "buildings/construction", "buildings/wall", "buildings/gate":
            return true
        default:
            return key.hasPrefix("buildings/prop_")
        }
    }

    private func loadOne(_ key: String) async {
        lock.lock()
        if staticRoots[key] != nil || skinnedRoots[key] != nil {
            inflight.remove(key)
            lock.unlock()
            return
        }
        inflight.insert(key)
        let root = modelsRootCache ?? modelsRoot()
        let manifest = manifestCache ?? root.flatMap { loadManifest(root: $0) }
        lock.unlock()

        guard let root else {
            lock.lock()
            inflight.remove(key)
            lock.unlock()
            return
        }
        let file = manifest?.assets[key]?.file ?? "\(key).gltf"
        let url = root.appendingPathComponent(file)
        guard FileManager.default.fileExists(atPath: url.path) else {
            lock.lock()
            inflight.remove(key)
            lock.unlock()
            return
        }
        guard let loadedScene = await loadScene(url: url) else {
            lock.lock()
            inflight.remove(key)
            lock.unlock()
            return
        }
        let container = SCNNode()
        for child in loadedScene.scene.rootNode.childNodes {
            container.addChildNode(child)
        }
        lock.lock()
        if key.hasPrefix("characters/") {
            skinnedRoots[key] = container
        } else if key.hasPrefix("animals/") {
            skinnedRoots[key] = container
            embeddedAnimations[key] = loadedScene.animations
        } else {
            staticRoots[key] = container
        }
        inflight.remove(key)
        loadRevision += 1
        if !loaded {
            loaded = true
        }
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
            GLTFModelLoader.loadModel(at: url) { model, _ in
                guard let model else {
                    resumeOnce.finish(nil)
                    return
                }
                let scene = SCNScene()
                for child in model.rootNode.childNodes {
                    scene.rootNode.addChildNode(child)
                }
                var animations: [String: SCNAnimation] = [:]
                for (name, animation) in model.animations {
                    animations[name] = animation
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
