import Foundation

/// Classic 2:1 isometric diamond projection used by the SpriteKit map and battle cameras.
/// SpriteKit's Y axis points up, so increasing grid `x + y` moves toward the bottom of the screen.
public enum IsoProjection {
    public static let defaultTileWidth: Double = 48
    public static let defaultTileHeight: Double = 24

    public static func gridToIso(
        x: Double,
        y: Double,
        tileWidth: Double = defaultTileWidth,
        tileHeight: Double = defaultTileHeight
    ) -> (x: Double, y: Double) {
        let isoX = (x - y) * (tileWidth / 2)
        let isoY = -(x + y) * (tileHeight / 2)
        return (isoX, isoY)
    }

    public static func isoToGrid(
        x: Double,
        y: Double,
        tileWidth: Double = defaultTileWidth,
        tileHeight: Double = defaultTileHeight
    ) -> (x: Double, y: Double) {
        let halfW = tileWidth / 2
        let halfH = tileHeight / 2
        let termX = x / halfW
        let termY = -y / halfH
        return ((termX + termY) / 2, (termY - termX) / 2)
    }

    /// Grid tile whose diamond contains the isometric point. Tile `(gx, gy)` occupies
    /// the half-open square `[gx, gx+1) × [gy, gy+1)`.
    public static func tile(
        containingIsoX x: Double,
        y: Double,
        tileWidth: Double = defaultTileWidth,
        tileHeight: Double = defaultTileHeight
    ) -> (x: Int, y: Int) {
        let grid = isoToGrid(x: x, y: y, tileWidth: tileWidth, tileHeight: tileHeight)
        return (Int(floor(grid.x)), Int(floor(grid.y)))
    }

    public static func tileCenterIso(
        x: Int,
        y: Int,
        tileWidth: Double = defaultTileWidth,
        tileHeight: Double = defaultTileHeight
    ) -> (x: Double, y: Double) {
        gridToIso(x: Double(x) + 0.5, y: Double(y) + 0.5, tileWidth: tileWidth, tileHeight: tileHeight)
    }

    public static func footprintCenterIso(
        originX: Int,
        originY: Int,
        width: Int,
        height: Int,
        tileWidth: Double = defaultTileWidth,
        tileHeight: Double = defaultTileHeight
    ) -> (x: Double, y: Double) {
        gridToIso(
            x: Double(originX) + Double(width) / 2,
            y: Double(originY) + Double(height) / 2,
            tileWidth: tileWidth,
            tileHeight: tileHeight
        )
    }

    /// Painter's order: larger `x + y` is closer to the camera.
    public static func depth(x: Double, y: Double) -> Double {
        x + y
    }

    public static func footprintDiamondWidth(
        width: Int,
        height: Int,
        tileWidth: Double = defaultTileWidth
    ) -> Double {
        Double(width + height) * (tileWidth / 2)
    }
}
