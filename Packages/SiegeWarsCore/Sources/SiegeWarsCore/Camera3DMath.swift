import Foundation

/// Orbit-camera helpers for the SceneKit map. Outputs stay finite so a bad
/// pinch or pan cannot NaN the 3D view.
public enum Camera3DMath {
    public static let fieldOfViewDegrees: Double = 38
    /// Strategic overview: village plus surrounding fields, Wild Rift readable
    /// but pulled back for RTS planning.
    public static let defaultDistance: Double = 92
    public static let minDistance: Double = 22
    public static let maxDistance: Double = 340
    public static let defaultPitchDegrees: Double = 52
    public static let minPitchDegrees: Double = 42
    public static let maxPitchDegrees: Double = 68
    public static let defaultYaw: Double = 0.55
    public static let cameraZNear: Double = 0.8
    public static let cameraZFar: Double = 2200
    /// Fog must start beyond the farthest orbit so it can never paint the
    /// whole viewport as sky-colored haze.
    public static let fogStartDistance: Double = 520
    public static let fogEndDistance: Double = 1400
    public static let terrainTextureSize: Int = 2048
    public static let terrainTextureBudgetBytes: Int = 24 * 1024 * 1024
    public static let lookAtLift: Double = 1.2
    public static let minLookAtY: Double = -6
    public static let maxLookAtY: Double = 32
    public static let maxInertiaSpeed: Double = 2400
    public static let followLerp: Double = 0.18

    public static var terrainTextureBytes: Int {
        terrainTextureSize * terrainTextureSize * 4
    }

    public struct Pose: Equatable, Sendable {
        public var focusX: Double
        public var focusZ: Double
        public var distance: Double
        public var yaw: Double
        public var pitchDegrees: Double

        public init(focusX: Double, focusZ: Double, distance: Double, yaw: Double, pitchDegrees: Double) {
            self.focusX = focusX
            self.focusZ = focusZ
            self.distance = distance
            self.yaw = yaw
            self.pitchDegrees = pitchDegrees
        }
    }

    public struct GroundVector: Equatable, Sendable {
        public var x: Double
        public var z: Double

        public init(x: Double, z: Double) {
            self.x = x
            self.z = z
        }
    }

    public struct WorldPoint: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public var z: Double

        public init(x: Double, y: Double, z: Double) {
            self.x = x
            self.y = y
            self.z = z
        }
    }

    /// SceneKit camera euler: pitch around X (negative looks down), yaw around Y.
    public struct Euler: Equatable, Sendable {
        public var pitch: Double
        public var yaw: Double
        public var roll: Double

        public init(pitch: Double, yaw: Double, roll: Double) {
            self.pitch = pitch
            self.yaw = yaw
            self.roll = roll
        }
    }

    public static func finite(_ value: Double, fallback: Double = 0) -> Double {
        value.isFinite ? value : fallback
    }

    public static func clampDistance(_ distance: Double) -> Double {
        let value = finite(distance, fallback: defaultDistance)
        return min(maxDistance, max(minDistance, value))
    }

    public static func clampPitch(_ degrees: Double) -> Double {
        let value = finite(degrees, fallback: defaultPitchDegrees)
        return min(maxPitchDegrees, max(minPitchDegrees, value))
    }

    public static func zoomDistance(current: Double, pinchScale: Double) -> Double {
        let safe = clampDistance(current)
        guard pinchScale.isFinite, pinchScale > 0.01 else { return safe }
        return clampDistance(safe / pinchScale)
    }

    public static func clampFocus(
        x: Double,
        z: Double,
        mapSize: Int,
        paddingMeters: Double = 8
    ) -> (x: Double, z: Double) {
        let size = Heightfield3D.worldSize(mapSize: mapSize)
        let pad = max(0, finite(paddingMeters, fallback: 8))
        let minV = -pad
        let maxV = size + pad
        let cx = finite(x, fallback: size * 0.5)
        let cz = finite(z, fallback: size * 0.5)
        if size <= 0 {
            return (0, 0)
        }
        return (min(max(cx, minV), maxV), min(max(cz, minV), maxV))
    }

    public static func clamp(_ pose: Pose, mapSize: Int) -> Pose {
        let focus = clampFocus(x: pose.focusX, z: pose.focusZ, mapSize: mapSize)
        return Pose(
            focusX: focus.x,
            focusZ: focus.z,
            distance: clampDistance(pose.distance),
            yaw: finite(pose.yaw),
            pitchDegrees: clampPitch(pose.pitchDegrees)
        )
    }

    public static func poseIsFinite(_ pose: Pose) -> Bool {
        pose.focusX.isFinite
            && pose.focusZ.isFinite
            && pose.distance.isFinite
            && pose.yaw.isFinite
            && pose.pitchDegrees.isFinite
    }

    public static func startingPose(focusX: Double, focusZ: Double) -> Pose {
        Pose(
            focusX: finite(focusX),
            focusZ: finite(focusZ),
            distance: defaultDistance,
            yaw: defaultYaw,
            pitchDegrees: defaultPitchDegrees
        )
    }

    /// Screen-right direction on the ground plane for the current camera yaw.
    /// Matches `Scene3DRuntime.applyCamera`: yaw 0 looks toward −Z, so right is +X.
    public static func groundRight(yaw: Double) -> GroundVector {
        let y = finite(yaw)
        return GroundVector(x: cos(y), z: -sin(y))
    }

    /// Ground direction into the screen (camera look, flattened onto XZ).
    public static func groundForward(yaw: Double) -> GroundVector {
        let y = finite(yaw)
        return GroundVector(x: -sin(y), z: -cos(y))
    }

    /// World-space camera focus delta for a finger drag.
    /// Dragging right pulls the world right (camera moves left). Dragging down
    /// pulls the world down (camera moves forward along the ground plane).
    public static func panDelta(
        viewDX: Double,
        viewDY: Double,
        yaw: Double,
        distance: Double,
        viewHeight: Double
    ) -> GroundVector {
        let height = max(1, finite(viewHeight, fallback: 1))
        let metersPerPoint = clampDistance(distance) * 0.92 / height
        let dx = finite(viewDX)
        let dy = finite(viewDY)
        let right = groundRight(yaw: yaw)
        let forward = groundForward(yaw: yaw)
        return GroundVector(
            x: (-dx * right.x + dy * forward.x) * metersPerPoint,
            z: (-dx * right.z + dy * forward.z) * metersPerPoint
        )
    }

    public static func panFocus(
        pose: Pose,
        viewDX: Double,
        viewDY: Double,
        viewHeight: Double
    ) -> Pose {
        let delta = panDelta(
            viewDX: viewDX,
            viewDY: viewDY,
            yaw: pose.yaw,
            distance: pose.distance,
            viewHeight: viewHeight
        )
        var next = pose
        next.focusX = finite(pose.focusX) + delta.x
        next.focusZ = finite(pose.focusZ) + delta.z
        return next
    }

    public static func clampInertia(x: Double, y: Double) -> (x: Double, y: Double) {
        let sx = finite(x)
        let sy = finite(y)
        let speed = hypot(sx, sy)
        guard speed.isFinite, speed > 0 else { return (0, 0) }
        if speed <= maxInertiaSpeed { return (sx, sy) }
        let scale = maxInertiaSpeed / speed
        return (sx * scale, sy * scale)
    }

    /// Lift and clamp a terrain sample so look-at Y stays finite while panning
    /// across water, plains, and peaks.
    public static func safeLookAtY(_ height: Double) -> Double {
        let sampled = finite(height, fallback: Heightfield3D.waterLevel)
        let clamped = min(maxLookAtY, max(minLookAtY, sampled))
        return clamped + lookAtLift
    }

    public static func lerpLookAtY(current: Double, target: Double, alpha: Double = followLerp) -> Double {
        let from = finite(current, fallback: target)
        let to = finite(target, fallback: from)
        let t = min(1, max(0, finite(alpha, fallback: followLerp)))
        return from + (to - from) * t
    }

    /// Stable camera orientation that never depends on SceneKit `look(at:)`.
    /// Yaw 0 looks toward −Z; pitch is stored as a downward tilt.
    public static func cameraEuler(pose: Pose) -> Euler {
        Euler(
            pitch: -clampPitch(pose.pitchDegrees) * .pi / 180,
            yaw: finite(pose.yaw),
            roll: 0
        )
    }

    public static func followFocus(
        currentX: Double,
        currentZ: Double,
        targetX: Double,
        targetZ: Double,
        alpha: Double = followLerp
    ) -> (x: Double, z: Double) {
        let t = min(1, max(0, finite(alpha, fallback: followLerp)))
        let x = finite(currentX) + (finite(targetX, fallback: currentX) - finite(currentX)) * t
        let z = finite(currentZ) + (finite(targetZ, fallback: currentZ) - finite(currentZ)) * t
        return (x, z)
    }

    /// World-space camera position for an orbit pose. Matches SceneKit
    /// `applyCamera`: yaw 0 sits on +Z and the camera looks toward −Z.
    public static func cameraWorldPosition(pose: Pose, focusY: Double) -> WorldPoint {
        let pitch = clampPitch(pose.pitchDegrees) * .pi / 180
        let yaw = finite(pose.yaw)
        let distance = clampDistance(pose.distance)
        let horiz = distance * cos(pitch)
        let y = finite(focusY, fallback: lookAtLift)
        return WorldPoint(
            x: finite(pose.focusX) + sin(yaw) * horiz,
            y: y + distance * sin(pitch),
            z: finite(pose.focusZ) + cos(yaw) * horiz
        )
    }

    /// Unit look vector from the camera toward the orbit focus.
    public static func cameraForward(pose: Pose, focusY: Double) -> WorldPoint {
        let position = cameraWorldPosition(pose: pose, focusY: focusY)
        let dx = finite(pose.focusX) - position.x
        let dy = finite(focusY, fallback: lookAtLift) - position.y
        let dz = finite(pose.focusZ) - position.z
        let length = max(1e-12, sqrt(dx * dx + dy * dy + dz * dz))
        return WorldPoint(x: dx / length, y: dy / length, z: dz / length)
    }

    public struct Ray: Equatable, Sendable {
        public var origin: WorldPoint
        public var direction: WorldPoint

        public init(origin: WorldPoint, direction: WorldPoint) {
            self.origin = origin
            self.direction = direction
        }
    }

    /// Unprojects a UIKit tap into a world ray that matches `applyCamera`.
    /// UIKit y grows downward; the camera uses a vertical field of view.
    public static func screenRay(
        viewX: Double,
        viewY: Double,
        viewWidth: Double,
        viewHeight: Double,
        pose: Pose,
        focusY: Double
    ) -> Ray? {
        let width = finite(viewWidth)
        let height = finite(viewHeight)
        guard width > 1, height > 1 else { return nil }
        let x = finite(viewX, fallback: width * 0.5)
        let y = finite(viewY, fallback: height * 0.5)
        let ndcX = (2 * x / width) - 1
        let ndcY = 1 - (2 * y / height)
        let origin = cameraWorldPosition(pose: pose, focusY: focusY)
        let forward = cameraForward(pose: pose, focusY: focusY)
        let yaw = finite(pose.yaw)
        let right = WorldPoint(x: cos(yaw), y: 0, z: -sin(yaw))
        let up = normalize(
            WorldPoint(
                x: right.y * forward.z - right.z * forward.y,
                y: right.z * forward.x - right.x * forward.z,
                z: right.x * forward.y - right.y * forward.x
            )
        )
        guard let up else { return nil }
        let tanHalf = tan(fieldOfViewDegrees * .pi / 360)
        let aspect = width / height
        guard tanHalf.isFinite, aspect.isFinite, tanHalf > 0, aspect > 0 else { return nil }
        let direction = normalize(
            WorldPoint(
                x: forward.x + right.x * ndcX * tanHalf * aspect + up.x * ndcY * tanHalf,
                y: forward.y + right.y * ndcX * tanHalf * aspect + up.y * ndcY * tanHalf,
                z: forward.z + right.z * ndcX * tanHalf * aspect + up.z * ndcY * tanHalf
            )
        )
        guard let direction else { return nil }
        return Ray(origin: origin, direction: direction)
    }

    public static func normalize(_ point: WorldPoint) -> WorldPoint? {
        let x = finite(point.x)
        let y = finite(point.y)
        let z = finite(point.z)
        let length = sqrt(x * x + y * y + z * z)
        guard length.isFinite, length > 1e-12 else { return nil }
        return WorldPoint(x: x / length, y: y / length, z: z / length)
    }

    /// Intersection of the camera ray with the horizontal plane `y = groundY`.
    public static func groundHit(
        position: WorldPoint,
        forward: WorldPoint,
        groundY: Double
    ) -> WorldPoint? {
        let fy = finite(forward.y)
        guard fy < -1e-9 else { return nil }
        let originY = finite(position.y)
        let plane = finite(groundY)
        let t = (plane - originY) / fy
        guard t.isFinite, t > 0 else { return nil }
        return WorldPoint(
            x: finite(position.x) + finite(forward.x) * t,
            y: plane,
            z: finite(position.z) + finite(forward.z) * t
        )
    }

    /// Ground hits for the four view corners, used to draw the minimap viewport.
    public static func viewportGroundCorners(
        pose: Pose,
        viewWidth: Double,
        viewHeight: Double,
        groundY: Double
    ) -> [WorldPoint] {
        let samples: [(Double, Double)] = [
            (0, 0),
            (viewWidth, 0),
            (viewWidth, viewHeight),
            (0, viewHeight)
        ]
        return samples.compactMap { sample in
            guard let ray = screenRay(
                viewX: sample.0,
                viewY: sample.1,
                viewWidth: viewWidth,
                viewHeight: viewHeight,
                pose: pose,
                focusY: groundY
            ) else { return nil }
            return groundHit(position: ray.origin, forward: ray.direction, groundY: groundY)
        }
    }

    /// True when a ground point sits inside the camera viewport, with optional padding.
    public static func groundPointInView(
        worldX: Double,
        worldZ: Double,
        pose: Pose,
        viewWidth: Double,
        viewHeight: Double,
        groundY: Double,
        paddingMeters: Double = 8
    ) -> Bool {
        let corners = viewportGroundCorners(
            pose: pose,
            viewWidth: viewWidth,
            viewHeight: viewHeight,
            groundY: groundY
        )
        guard corners.count >= 3 else {
            let dx = finite(worldX) - finite(pose.focusX)
            let dz = finite(worldZ) - finite(pose.focusZ)
            return hypot(dx, dz) <= clampDistance(pose.distance) + paddingMeters
        }
        let pad = max(0, finite(paddingMeters, fallback: 8))
        let xs = corners.map(\.x)
        let zs = corners.map(\.z)
        let minX = (xs.min() ?? pose.focusX) - pad
        let maxX = (xs.max() ?? pose.focusX) + pad
        let minZ = (zs.min() ?? pose.focusZ) - pad
        let maxZ = (zs.max() ?? pose.focusZ) + pad
        let x = finite(worldX)
        let z = finite(worldZ)
        return x >= minX && x <= maxX && z >= minZ && z <= maxZ
    }

    /// Camera-relative stick: +Y is up the screen (into the map along look).
    public static func stickWorldDelta(
        stickX: Double,
        stickY: Double,
        yaw: Double,
        speed: Double,
        dt: Double
    ) -> GroundVector {
        let x = min(1, max(-1, finite(stickX)))
        let y = min(1, max(-1, finite(stickY)))
        let mag = min(1, hypot(x, y))
        guard mag > 0.04 else { return GroundVector(x: 0, z: 0) }
        let nx = x / max(hypot(x, y), 1e-9)
        let ny = y / max(hypot(x, y), 1e-9)
        let right = groundRight(yaw: yaw)
        let forward = groundForward(yaw: yaw)
        let step = max(0, finite(speed)) * max(0, finite(dt)) * mag
        return GroundVector(
            x: (nx * right.x + ny * forward.x) * step,
            z: (nx * right.z + ny * forward.z) * step
        )
    }
}
