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
    private var clipsReady = false
    private var playingClips: [ObjectIdentifier: String] = [:]
    private var fallbackNodes: Set<ObjectIdentifier> = []
    private var lodPaused: Set<ObjectIdentifier> = []
    private var cachedMinY: [ObjectIdentifier: Float] = [:]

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

    func hasStaticAsset(_ key: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return staticRoots[key] != nil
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
        Material3D.prepareLoadedMaterials(on: clone, wind: false)
        disableShadows(on: clone)
        applyRelaxedPose(on: clone, asset: key)
        return clone
    }

    func playCharacterClip(_ name: String, on node: SCNNode, female: Bool, loop: Bool? = nil, speed: CGFloat = 1) {
        lock.lock()
        let clip = (female ? femaleClips : maleClips)[name] ?? maleClips[name] ?? (female ? femaleClips : maleClips)["Idle"] ?? maleClips["Idle"]
        let oneshot = oneShot.contains(name)
        lock.unlock()
        guard let clip else {
            applyRelaxedPose(on: node, asset: female ? "characters/villager_female" : "characters/villager_male")
            return
        }
        attach(clip: clip, named: name, on: node, loop: loop ?? !oneshot, speed: speed)
    }

    func animationRoot(on node: SCNNode) -> SCNNode {
        node
    }

    func playEmbeddedClip(_ name: String, asset key: String, on node: SCNNode, loop: Bool = true, speed: CGFloat = 1) {
        lock.lock()
        let clips = embeddedAnimations[key] ?? [:]
        let clip = clips[name]
            ?? clips.first(where: { $0.key.localizedCaseInsensitiveContains(name) })?.value
            ?? (name == "Walk" ? (clips["walk"] ?? clips["Walking"] ?? clips["Run"]) : nil)
        lock.unlock()
        guard let clip else {
            applyRelaxedPose(on: node, asset: key)
            return
        }
        attach(clip: clip, named: name, on: node, loop: loop, speed: speed)
    }

    func pauseAnimations(on node: SCNNode, paused: Bool) {
        let id = ObjectIdentifier(node)
        lock.lock()
        if paused {
            lodPaused.insert(id)
        } else {
            lodPaused.remove(id)
        }
        lock.unlock()
        setPaused(paused, on: node)
        node.enumerateChildNodes { child, _ in
            setPaused(paused, on: child)
        }
    }

    func isLODPaused(_ node: SCNNode) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return lodPaused.contains(ObjectIdentifier(node))
    }

    func cachedModelMinY(on node: SCNNode) -> Float {
        let id = ObjectIdentifier(node)
        lock.lock()
        if let cached = cachedMinY[id] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        let value = World3D.modelMinY(node)
        lock.lock()
        cachedMinY[id] = value
        lock.unlock()
        return value
    }

    func forgetNode(_ node: SCNNode) {
        let id = ObjectIdentifier(node)
        lock.lock()
        playingClips.removeValue(forKey: id)
        lodPaused.remove(id)
        cachedMinY.removeValue(forKey: id)
        fallbackNodes.remove(id)
        lock.unlock()
    }

    private func disableShadows(on root: SCNNode) {
        root.castsShadow = false
        root.enumerateChildNodes { child, _ in
            child.castsShadow = false
        }
    }

    private func setPaused(_ paused: Bool, on node: SCNNode) {
        for key in node.animationKeys {
            node.animationPlayer(forKey: key)?.paused = paused
        }
    }

    func isOneShot(_ name: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return oneShot.contains(name)
    }

    func markFallbackPerson(_ node: SCNNode) {
        lock.lock()
        fallbackNodes.insert(ObjectIdentifier(node))
        lock.unlock()
    }

    func isFallbackPerson(_ node: SCNNode) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return fallbackNodes.contains(ObjectIdentifier(node))
    }

    /// Bind every GLTFKit2 track directly onto the cloned bone node.
    /// Local key paths (`orientation` / `position` / `scale`) skip SceneKit's
    /// scene-wide `/boneName` lookup, which is what left clones in T-pose.
    private func attach(clip: SCNAnimation, named: String, on node: SCNNode, loop: Bool, speed: CGFloat = 1) {
        let id = ObjectIdentifier(node)
        lock.lock()
        let current = playingClips[id]
        lock.unlock()
        if current == named {
            setSpeed(speed, clip: named, on: node)
            return
        }

        stopAnimations(on: node)
        applyPose(from: clip, onto: node)

        let tracks = propertyTracks(in: copiedAnimation(from: clip))
        let bones = boneIndex(on: node)
        var bound = 0
        for track in tracks {
            guard let keyPath = track.keyPath,
                  let parsed = SkeletalAnimationBinding.parseTrack(keyPath: keyPath),
                  let bone = bones[parsed.boneName],
                  let copied = track.copy() as? CAPropertyAnimation else { continue }
            copied.keyPath = parsed.property
            copied.repeatCount = loop ? .greatestFiniteMagnitude : 1
            copied.fillMode = .both
            copied.isRemovedOnCompletion = false
            let animation = SCNAnimation(caAnimation: copied)
            animation.usesSceneTimeBase = false
            animation.repeatCount = loop ? .greatestFiniteMagnitude : 1
            animation.blendInDuration = 0.12
            animation.blendOutDuration = 0.12
            animation.isRemovedOnCompletion = false
            animation.isAppliedOnCompletion = true
            let player = SCNAnimationPlayer(animation: animation)
            player.speed = speed
            bone.addAnimationPlayer(player, forKey: named)
            player.play()
            bound += 1
        }

        if bound == 0 {
            applyRelaxedPose(on: node, asset: nil)
            return
        }
        lock.lock()
        playingClips[id] = named
        let paused = lodPaused.contains(id)
        lock.unlock()
        if paused {
            pauseAnimations(on: node, paused: true)
        }
    }

    private func setSpeed(_ speed: CGFloat, clip: String, on node: SCNNode) {
        let paused = isLODPaused(node)
        forEachNode(in: node) { child in
            guard let player = child.animationPlayer(forKey: clip) else { return }
            player.speed = speed
            if paused {
                player.paused = true
            } else if player.paused {
                player.play()
            }
        }
    }

    private func stopAnimations(on node: SCNNode) {
        forEachNode(in: node) { child in
            for key in child.animationKeys {
                child.removeAnimation(forKey: key, blendOutDuration: 0.08)
            }
        }
        lock.lock()
        playingClips.removeValue(forKey: ObjectIdentifier(node))
        lock.unlock()
    }

    private func forEachNode(in root: SCNNode, _ body: (SCNNode) -> Void) {
        body(root)
        root.enumerateChildNodes { child, _ in
            body(child)
        }
    }

    private func copiedAnimation(from clip: SCNAnimation) -> CAAnimation? {
        let source = CAAnimation(scnAnimation: clip)
        return (source.copy() as? CAAnimation) ?? source
    }

    private func propertyTracks(in animation: CAAnimation?) -> [CAPropertyAnimation] {
        guard let animation else { return [] }
        if let group = animation as? CAAnimationGroup {
            return (group.animations ?? []).flatMap { propertyTracks(in: $0) }
        }
        if let property = animation as? CAPropertyAnimation {
            return [property]
        }
        return []
    }

    private func boneIndex(on root: SCNNode) -> [String: SCNNode] {
        var map: [String: SCNNode] = [:]
        forEachNode(in: root) { node in
            if let name = node.name, map[name] == nil {
                map[name] = node
            }
        }
        return map
    }

    private func applyPose(from clip: SCNAnimation, onto root: SCNNode) {
        let bones = boneIndex(on: root)
        for track in propertyTracks(in: copiedAnimation(from: clip)) {
            guard let keyPath = track.keyPath,
                  let parsed = SkeletalAnimationBinding.parseTrack(keyPath: keyPath),
                  let bone = bones[parsed.boneName],
                  let first = (track as? CAKeyframeAnimation)?.values?.first else { continue }
            apply(sample: first, property: parsed.property, to: bone)
        }
    }

    private func applyRelaxedPose(on root: SCNNode, asset key: String?) {
        lock.lock()
        let idle: SCNAnimation?
        if let key, key.hasPrefix("animals/") {
            idle = embeddedAnimations[key]?["Idle"]
        } else if key?.contains("female") == true {
            idle = femaleClips["Idle"] ?? maleClips["Idle"]
        } else {
            idle = maleClips["Idle"] ?? femaleClips["Idle"]
        }
        lock.unlock()
        if let idle {
            applyPose(from: idle, onto: root)
            return
        }
        applyHumanArmFallback(on: root)
    }

    /// Last-resort pose so a missing clip never leaves the Quaternius bind-pose T-pose.
    private func applyHumanArmFallback(on root: SCNNode) {
        if let left = root.childNode(withName: "upperarm_l", recursively: true) {
            left.orientation = SCNVector4(-0.3000, 0.6722, -0.4841, 0.4731)
        }
        if let right = root.childNode(withName: "upperarm_r", recursively: true) {
            right.orientation = SCNVector4(0.3079, 0.6790, -0.4573, -0.4847)
        }
    }

    private func apply(sample: Any, property: String, to bone: SCNNode) {
        switch property {
        case "orientation":
            if let value = sample as? NSValue {
                bone.orientation = value.scnVector4Value
            }
        case "position":
            if let value = sample as? NSValue {
                bone.position = value.scnVector3Value
            }
        case "scale":
            if let value = sample as? NSValue {
                bone.scale = value.scnVector3Value
            }
        default:
            break
        }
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
