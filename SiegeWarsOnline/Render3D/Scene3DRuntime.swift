import SceneKit
import SiegeWarsCore
import UIKit

@MainActor
protocol Scene3DWorld: AnyObject {
    var scnScene: SCNScene { get }
    var locksOneFingerPan: Bool { get }
    var followsFocus: Bool { get }
    func capturesBuildingDrag(at viewPoint: CGPoint, viewSize: CGSize, pose: Camera3DMath.Pose, lookAtY: Double) -> Bool
    func attach(sessionProvider: @escaping () -> GameSession?)
    func tick(time: TimeInterval, viewSize: CGSize)
    func handleTap(at viewPoint: CGPoint, viewSize: CGSize, pose: Camera3DMath.Pose, lookAtY: Double)
    func handleDrag(at viewPoint: CGPoint, viewSize: CGSize, pose: Camera3DMath.Pose, lookAtY: Double, began: Bool, ended: Bool)
    func syncCamera(_ pose: Camera3DMath.Pose, gesturing: Bool)
    func preferredFocus() -> (x: Double, z: Double)
    func takePendingFocus() -> (x: Double, z: Double)?
    func cameraLookAtY(focusX: Double, focusZ: Double) -> Double
}

extension Scene3DWorld {
    var followsFocus: Bool { false }
    func capturesBuildingDrag(at viewPoint: CGPoint, viewSize: CGSize, pose: Camera3DMath.Pose, lookAtY: Double) -> Bool {
        _ = viewPoint
        _ = viewSize
        _ = pose
        _ = lookAtY
        return false
    }
}

@MainActor
final class Scene3DRuntime: NSObject, SCNSceneRendererDelegate, UIGestureRecognizerDelegate {
    let view: SCNView
    let world: Scene3DWorld
    var pose: Camera3DMath.Pose
    private var inertia = CGPoint.zero
    private var lastTime: TimeInterval = 0
    private var gesturing = false
    private var gestureCount = 0
    private var dragMoved = false
    private var lastDrag: CGPoint?
    private var draggingBuilding = false
    private var smoothedLookY: Double?
    private weak var oneFingerPan: UIPanGestureRecognizer?
    nonisolated private let renderGate = RenderStepGate()

    var isGesturing: Bool { gesturing }
    var cameraYaw: Double { pose.yaw }

    init(world: Scene3DWorld, view: SCNView) {
        self.world = world
        self.view = view
        let focus = world.preferredFocus()
        self.pose = Camera3DMath.startingPose(focusX: focus.x, focusZ: focus.z)
        super.init()
        configureView()
        installGestures()
        applyCamera()
    }

    func configureView() {
        view.scene = world.scnScene
        view.delegate = self
        view.preferredFramesPerSecond = 60
        view.antialiasingMode = .multisampling4X
        view.autoenablesDefaultLighting = false
        view.allowsCameraControl = false
        view.isPlaying = true
        view.rendersContinuously = true
        view.backgroundColor = UIColor(red: 0.62, green: 0.78, blue: 0.92, alpha: 1)
        pinCamera()
    }

    func jumpFocus(worldX: Double, worldZ: Double) {
        pose.focusX = worldX
        pose.focusZ = worldZ
        clampPose()
        applyCamera()
        world.syncCamera(pose, gesturing: false)
    }

    func pinCamera() {
        let camera = world.scnScene.rootNode.childNode(withName: "camera3D", recursively: true)
            ?? findCamera(in: world.scnScene.rootNode)
        if view.pointOfView !== camera {
            view.pointOfView = camera
        }
    }

    nonisolated func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        guard renderGate.tryEnter() else { return }
        Task { @MainActor in
            self.step(time: time)
            self.renderGate.leave()
        }
    }

    private func step(time: TimeInterval) {
        let dt = lastTime > 0 ? min(1.0 / 20.0, time - lastTime) : 1.0 / 60.0
        lastTime = time
        tickInertia(dt: dt)
        world.tick(time: time, viewSize: view.bounds.size)
        if let focus = world.takePendingFocus() {
            if world.followsFocus {
                let followed = Camera3DMath.followFocus(
                    currentX: pose.focusX,
                    currentZ: pose.focusZ,
                    targetX: focus.x,
                    targetZ: focus.z
                )
                pose.focusX = followed.x
                pose.focusZ = followed.z
            } else {
                pose.focusX = focus.x
                pose.focusZ = focus.z
            }
            clampPose()
        }
        world.syncCamera(pose, gesturing: gesturing)
        Water3DBuilder.animate(in: world.scnScene, time: time)
        pinCamera()
        applyCamera()
    }

    private func tickInertia(dt: TimeInterval) {
        guard !gesturing, !world.followsFocus else { return }
        let speed = hypot(inertia.x, inertia.y)
        guard speed > 8 else {
            inertia = .zero
            return
        }
        pose = Camera3DMath.panFocus(
            pose: pose,
            viewDX: Double(inertia.x) * dt,
            viewDY: Double(inertia.y) * dt,
            viewHeight: Double(max(view.bounds.height, 1))
        )
        let decay = CGFloat(pow(0.08, dt))
        inertia.x *= decay
        inertia.y *= decay
        clampPose()
    }

    func applyCamera() {
        clampPose()
        if !Camera3DMath.poseIsFinite(pose) {
            let focus = world.preferredFocus()
            pose = Camera3DMath.startingPose(focusX: focus.x, focusZ: focus.z)
        }
        pinCamera()
        guard let cameraNode = view.pointOfView ?? world.scnScene.rootNode.childNode(withName: "camera3D", recursively: true) else { return }
        let sampledY = world.cameraLookAtY(focusX: pose.focusX, focusZ: pose.focusZ)
        let targetY = Camera3DMath.safeLookAtY(sampledY)
        let focusY: Double
        if let current = smoothedLookY {
            focusY = Camera3DMath.lerpLookAtY(current: current, target: targetY)
        } else {
            focusY = targetY
        }
        smoothedLookY = focusY
        let position = Camera3DMath.cameraWorldPosition(pose: pose, focusY: focusY)
        let euler = Camera3DMath.cameraEuler(pose: pose)
        guard position.x.isFinite, position.y.isFinite, position.z.isFinite,
              euler.pitch.isFinite, euler.yaw.isFinite else { return }

        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        cameraNode.position = SCNVector3(Float(position.x), Float(position.y), Float(position.z))
        cameraNode.eulerAngles = SCNVector3(Float(euler.pitch), Float(euler.yaw), Float(euler.roll))
        cameraNode.camera?.zNear = CGFloat(Camera3DMath.cameraZNear)
        cameraNode.camera?.zFar = CGFloat(Camera3DMath.cameraZFar)
        SCNTransaction.commit()
    }

    func clampPose(mapSize: Int = Catalog.mapSize) {
        pose = Camera3DMath.clamp(pose, mapSize: mapSize)
    }

    private func findCamera(in node: SCNNode) -> SCNNode? {
        if node.camera != nil { return node }
        for child in node.childNodes {
            if let found = findCamera(in: child) { return found }
        }
        return nil
    }

    private func installGestures() {
        view.isMultipleTouchEnabled = true
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinch.delegate = self
        view.addGestureRecognizer(pinch)

        let twoFingerPan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 2
        twoFingerPan.delegate = self
        view.addGestureRecognizer(twoFingerPan)

        let rotate = UIRotationGestureRecognizer(target: self, action: #selector(handleRotate(_:)))
        rotate.delegate = self
        view.addGestureRecognizer(rotate)

        let oneFinger = UIPanGestureRecognizer(target: self, action: #selector(handleOneFingerPan(_:)))
        oneFinger.minimumNumberOfTouches = 1
        oneFinger.maximumNumberOfTouches = 1
        oneFinger.delegate = self
        view.addGestureRecognizer(oneFinger)
        oneFingerPan = oneFinger

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.delegate = self
        tap.require(toFail: oneFinger)
        view.addGestureRecognizer(tap)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer is UITapGestureRecognizer || otherGestureRecognizer is UITapGestureRecognizer {
            return false
        }
        return true
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === oneFingerPan {
            if world.followsFocus { return false }
            return true
        }
        if world.followsFocus, gestureRecognizer is UIPanGestureRecognizer {
            return false
        }
        return true
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began:
            beginGesture()
        case .changed:
            pose.distance = Camera3DMath.zoomDistance(current: pose.distance, pinchScale: Double(gesture.scale))
            gesture.scale = 1
            applyCamera()
        case .ended, .cancelled, .failed:
            endGesture(velocity: .zero)
        default:
            break
        }
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        handlePan(gesture, allowInertia: true)
    }

    @objc private func handleOneFingerPan(_ gesture: UIPanGestureRecognizer) {
        let point = gesture.location(in: view)
        if world.locksOneFingerPan {
            switch gesture.state {
            case .began:
                dragMoved = false
                lastDrag = point
                world.handleDrag(
                    at: point,
                    viewSize: view.bounds.size,
                    pose: pose,
                    lookAtY: currentLookAtY(),
                    began: true,
                    ended: false
                )
            case .changed:
                dragMoved = true
                world.handleDrag(
                    at: point,
                    viewSize: view.bounds.size,
                    pose: pose,
                    lookAtY: currentLookAtY(),
                    began: false,
                    ended: false
                )
            case .ended, .cancelled, .failed:
                world.handleDrag(
                    at: point,
                    viewSize: view.bounds.size,
                    pose: pose,
                    lookAtY: currentLookAtY(),
                    began: false,
                    ended: true
                )
                lastDrag = nil
            default:
                break
            }
            return
        }

        switch gesture.state {
        case .began:
            draggingBuilding = world.capturesBuildingDrag(
                at: point,
                viewSize: view.bounds.size,
                pose: pose,
                lookAtY: currentLookAtY()
            )
            if draggingBuilding {
                dragMoved = false
                lastDrag = point
                world.handleDrag(
                    at: point,
                    viewSize: view.bounds.size,
                    pose: pose,
                    lookAtY: currentLookAtY(),
                    began: true,
                    ended: false
                )
                return
            }
        case .changed:
            if draggingBuilding {
                dragMoved = true
                world.handleDrag(
                    at: point,
                    viewSize: view.bounds.size,
                    pose: pose,
                    lookAtY: currentLookAtY(),
                    began: false,
                    ended: false
                )
                return
            }
        case .ended, .cancelled, .failed:
            if draggingBuilding {
                world.handleDrag(
                    at: point,
                    viewSize: view.bounds.size,
                    pose: pose,
                    lookAtY: currentLookAtY(),
                    began: false,
                    ended: true
                )
                draggingBuilding = false
                lastDrag = nil
                return
            }
        default:
            break
        }
        handlePan(gesture, allowInertia: true)
    }

    private func handlePan(_ gesture: UIPanGestureRecognizer, allowInertia: Bool) {
        switch gesture.state {
        case .began:
            beginGesture()
            gesture.setTranslation(.zero, in: view)
        case .changed:
            let translation = gesture.translation(in: view)
            pose = Camera3DMath.panFocus(
                pose: pose,
                viewDX: Double(translation.x),
                viewDY: Double(translation.y),
                viewHeight: Double(max(view.bounds.height, 1))
            )
            gesture.setTranslation(.zero, in: view)
            applyCamera()
        case .ended, .cancelled, .failed:
            let velocity = allowInertia ? gesture.velocity(in: view) : .zero
            endGesture(velocity: velocity)
        default:
            break
        }
    }

    @objc private func handleRotate(_ gesture: UIRotationGestureRecognizer) {
        switch gesture.state {
        case .began:
            beginGesture()
        case .changed:
            let delta = Double(gesture.rotation)
            if delta.isFinite {
                pose.yaw += delta
            }
            gesture.rotation = 0
            applyCamera()
        case .ended, .cancelled, .failed:
            endGesture(velocity: .zero)
        default:
            break
        }
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended, !gesturing else { return }
        let point = gesture.location(in: view)
        let size = view.bounds.size
        let tapPose = pose
        let lookAtY = currentLookAtY()
        // Defer selection so SwiftUI inspector updates cannot re-enter SceneKit
        // while the tap gesture is still unwinding.
        DispatchQueue.main.async { [weak self] in
            self?.world.handleTap(at: point, viewSize: size, pose: tapPose, lookAtY: lookAtY)
        }
    }

    private func currentLookAtY() -> Double {
        if let smoothedLookY, smoothedLookY.isFinite {
            return smoothedLookY
        }
        return Camera3DMath.safeLookAtY(
            world.cameraLookAtY(focusX: pose.focusX, focusZ: pose.focusZ)
        )
    }

    private func beginGesture() {
        gestureCount += 1
        gesturing = true
        inertia = .zero
    }

    private func endGesture(velocity: CGPoint) {
        gestureCount = max(0, gestureCount - 1)
        guard gestureCount == 0 else { return }
        gesturing = false
        let clamped = Camera3DMath.clampInertia(x: Double(velocity.x), y: Double(velocity.y))
        inertia = hypot(clamped.x, clamped.y) < 40 ? .zero : CGPoint(x: clamped.x, y: clamped.y)
        applyCamera()
        world.syncCamera(pose, gesturing: false)
    }
}

private final class RenderStepGate: @unchecked Sendable {
    private let lock = NSLock()
    private var busy = false

    func tryEnter() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if busy { return false }
        busy = true
        return true
    }

    func leave() {
        lock.lock()
        busy = false
        lock.unlock()
    }
}

enum Scene3DHit {
    static func terrainTile(
        at viewPoint: CGPoint,
        viewSize: CGSize,
        pose: Camera3DMath.Pose,
        lookAtY: Double,
        map: GameMap,
        field: Heightfield3D.Field
    ) -> GridPoint? {
        MapPicking.pickTerrain(
            viewX: Double(viewPoint.x),
            viewY: Double(viewPoint.y),
            viewWidth: Double(viewSize.width),
            viewHeight: Double(viewSize.height),
            pose: pose,
            focusY: lookAtY,
            map: map,
            field: field
        )?.tile
    }

    static func village(
        at viewPoint: CGPoint,
        viewSize: CGSize,
        pose: Camera3DMath.Pose,
        lookAtY: Double,
        state: GameState,
        field: Heightfield3D.Field
    ) -> MapPicking.Hit? {
        MapPicking.pickVillage(
            viewX: Double(viewPoint.x),
            viewY: Double(viewPoint.y),
            viewWidth: Double(viewSize.width),
            viewHeight: Double(viewSize.height),
            pose: pose,
            focusY: lookAtY,
            state: state,
            field: field
        )
    }

    static func battle(
        at viewPoint: CGPoint,
        viewSize: CGSize,
        pose: Camera3DMath.Pose,
        lookAtY: Double,
        battle: BattleState,
        field: Heightfield3D.Field
    ) -> MapPicking.Hit? {
        MapPicking.pickBattle(
            viewX: Double(viewPoint.x),
            viewY: Double(viewPoint.y),
            viewWidth: Double(viewSize.width),
            viewHeight: Double(viewSize.height),
            pose: pose,
            focusY: lookAtY,
            battle: battle,
            field: field
        )
    }
}
