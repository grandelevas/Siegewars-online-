import Foundation

/// Orbit-camera helpers for the SceneKit map. Outputs stay finite so a bad
/// pinch or pan cannot NaN the 3D view.
public enum Camera3DMath {
    public static let fieldOfViewDegrees: Double = 35
    public static let defaultDistance: Double = 28
    public static let minDistance: Double = 8
    public static let maxDistance: Double = 210
    public static let defaultPitchDegrees: Double = 45
    public static let minPitchDegrees: Double = 38
    public static let maxPitchDegrees: Double = 68
    public static let defaultYaw: Double = 0.55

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
}
