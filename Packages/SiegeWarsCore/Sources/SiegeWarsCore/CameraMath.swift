import Foundation

/// Camera clamp, pinch, and pan helpers shared by the SpriteKit map and unit tests.
/// All outputs stay finite: inverted viewports center on the map instead of oscillating.
public enum CameraMath {
    public struct Point: Equatable, Sendable {
        public var x: Double
        public var y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    public struct Bounds: Equatable, Sendable {
        public var minX: Double
        public var maxX: Double
        public var minY: Double
        public var maxY: Double

        public init(minX: Double, maxX: Double, minY: Double, maxY: Double) {
            self.minX = minX
            self.maxX = maxX
            self.minY = minY
            self.maxY = maxY
        }

        public var midX: Double { (minX + maxX) * 0.5 }
        public var midY: Double { (minY + maxY) * 0.5 }
        public var width: Double { maxX - minX }
        public var height: Double { maxY - minY }
    }

    public static func finite(_ value: Double, fallback: Double = 0) -> Double {
        value.isFinite ? value : fallback
    }

    public static func mapIsoBounds(
        mapSize: Int,
        tileWidth: Double,
        tileHeight: Double
    ) -> Bounds {
        let size = Double(max(mapSize, 0))
        let corners = [
            IsoProjection.gridToIso(x: 0, y: 0, tileWidth: tileWidth, tileHeight: tileHeight),
            IsoProjection.gridToIso(x: size, y: 0, tileWidth: tileWidth, tileHeight: tileHeight),
            IsoProjection.gridToIso(x: 0, y: size, tileWidth: tileWidth, tileHeight: tileHeight),
            IsoProjection.gridToIso(x: size, y: size, tileWidth: tileWidth, tileHeight: tileHeight)
        ]
        let xs = corners.map(\.x)
        let ys = corners.map(\.y)
        return Bounds(
            minX: xs.min() ?? 0,
            maxX: xs.max() ?? 0,
            minY: ys.min() ?? 0,
            maxY: ys.max() ?? 0
        )
    }

    public static func clampedScale(_ scale: Double, min minScale: Double, max maxScale: Double) -> Double {
        let lo = finite(minScale, fallback: 0.15)
        let hi = max(lo, finite(maxScale, fallback: lo))
        let value = finite(scale, fallback: lo)
        return min(hi, max(lo, value))
    }

    /// SpriteKit cameras zoom out as `xScale` grows, so a pinch-out (`pinchScale > 1`)
    /// increases camera scale. Non-finite or near-zero pinches leave the current scale.
    public static func zoomScale(
        current: Double,
        pinchScale: Double,
        min minScale: Double,
        max maxScale: Double
    ) -> Double {
        let safeCurrent = clampedScale(current, min: minScale, max: maxScale)
        guard pinchScale.isFinite, pinchScale > 0.01 else { return safeCurrent }
        return clampedScale(safeCurrent / pinchScale, min: minScale, max: maxScale)
    }

    /// Convert a UIKit view-space translation (Y down) into a SpriteKit camera delta (Y up).
    public static func cameraDelta(
        fromViewTranslation tx: Double,
        ty: Double,
        cameraScale: Double
    ) -> Point {
        let scale = max(0.0001, finite(cameraScale, fallback: 1))
        return Point(
            x: -finite(tx) * scale,
            y: finite(ty) * scale
        )
    }

    /// Keep the scene point under `focus` stable while the camera scale changes.
    /// `focus` is in SpriteKit view space relative to the view center (Y up).
    public static func cameraPositionAfterZoom(
        cameraX: Double,
        cameraY: Double,
        oldScale: Double,
        newScale: Double,
        focusOffsetX: Double,
        focusOffsetY: Double
    ) -> Point {
        let old = max(0.0001, finite(oldScale, fallback: 1))
        let new = max(0.0001, finite(newScale, fallback: old))
        return Point(
            x: finite(cameraX) + finite(focusOffsetX) * (old - new),
            y: finite(cameraY) + finite(focusOffsetY) * (old - new)
        )
    }

    /// Clamp the camera so the viewport stays over the map.
    /// When the viewport is wider or taller than the map, that axis centers on the midpoint.
    public static func clampCameraPosition(
        x: Double,
        y: Double,
        cameraScale: Double,
        viewWidth: Double,
        viewHeight: Double,
        mapSize: Int,
        tileWidth: Double,
        tileHeight: Double,
        paddingFraction: Double = 0.08
    ) -> Point {
        let bounds = mapIsoBounds(mapSize: mapSize, tileWidth: tileWidth, tileHeight: tileHeight)
        let scale = max(0.0001, finite(cameraScale, fallback: 1))
        let width = max(1, finite(viewWidth, fallback: 1))
        let height = max(1, finite(viewHeight, fallback: 1))
        let pad = max(0, finite(paddingFraction, fallback: 0))
        let halfW = width * scale * 0.5
        let halfH = height * scale * 0.5
        let padX = width * pad * scale
        let padY = height * pad * scale

        let clampedX = clampAxis(
            value: finite(x, fallback: bounds.midX),
            mapMin: bounds.minX,
            mapMax: bounds.maxX,
            halfExtent: halfW,
            pad: padX,
            midpoint: bounds.midX,
            viewportLargerThanMap: width * scale >= bounds.width
        )
        let clampedY = clampAxis(
            value: finite(y, fallback: bounds.midY),
            mapMin: bounds.minY,
            mapMax: bounds.maxY,
            halfExtent: halfH,
            pad: padY,
            midpoint: bounds.midY,
            viewportLargerThanMap: height * scale >= bounds.height
        )
        return Point(x: clampedX, y: clampedY)
    }

    private static func clampAxis(
        value: Double,
        mapMin: Double,
        mapMax: Double,
        halfExtent: Double,
        pad: Double,
        midpoint: Double,
        viewportLargerThanMap: Bool
    ) -> Double {
        let minCam = mapMin + halfExtent - pad
        let maxCam = mapMax - halfExtent + pad
        if viewportLargerThanMap || !minCam.isFinite || !maxCam.isFinite || minCam > maxCam {
            return midpoint
        }
        return min(max(value, minCam), maxCam)
    }
}
