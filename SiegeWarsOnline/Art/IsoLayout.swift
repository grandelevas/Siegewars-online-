import CoreGraphics
import SiegeWarsCore
import SpriteKit

enum IsoLayout {
    static let mapTileWidth: CGFloat = 80
    static let mapTileHeight: CGFloat = 40
    static let battleTileWidth: CGFloat = 64
    static let battleTileHeight: CGFloat = 32
    static let defaultMapCameraScale: CGFloat = 0.50
    static let minMapCameraScale: CGFloat = 0.15
    static let maxMapCameraScale: CGFloat = 2.6
    static let defaultBattleCameraScale: CGFloat = 0.54
    static let minBattleCameraScale: CGFloat = 0.18
    static let maxBattleCameraScale: CGFloat = 2.4

    static func gridToIso(
        x: CGFloat,
        y: CGFloat,
        tileWidth: CGFloat,
        tileHeight: CGFloat
    ) -> CGPoint {
        let iso = IsoProjection.gridToIso(
            x: Double(x),
            y: Double(y),
            tileWidth: Double(tileWidth),
            tileHeight: Double(tileHeight)
        )
        return CGPoint(x: iso.x, y: iso.y)
    }

    static func isoToGrid(
        _ point: CGPoint,
        tileWidth: CGFloat,
        tileHeight: CGFloat
    ) -> (x: CGFloat, y: CGFloat) {
        let grid = IsoProjection.isoToGrid(
            x: Double(point.x),
            y: Double(point.y),
            tileWidth: Double(tileWidth),
            tileHeight: Double(tileHeight)
        )
        return (CGFloat(grid.x), CGFloat(grid.y))
    }

    static func tile(
        at point: CGPoint,
        tileWidth: CGFloat,
        tileHeight: CGFloat
    ) -> GridPoint {
        let tile = IsoProjection.tile(
            containingIsoX: Double(point.x),
            y: Double(point.y),
            tileWidth: Double(tileWidth),
            tileHeight: Double(tileHeight)
        )
        return GridPoint(tile.x, tile.y)
    }

    static func tileCenter(
        _ point: GridPoint,
        tileWidth: CGFloat,
        tileHeight: CGFloat
    ) -> CGPoint {
        let iso = IsoProjection.tileCenterIso(
            x: point.x,
            y: point.y,
            tileWidth: Double(tileWidth),
            tileHeight: Double(tileHeight)
        )
        return CGPoint(x: iso.x, y: iso.y)
    }

    static func footprintCenter(
        origin: GridPoint,
        size: GridSize,
        tileWidth: CGFloat,
        tileHeight: CGFloat
    ) -> CGPoint {
        let iso = IsoProjection.footprintCenterIso(
            originX: origin.x,
            originY: origin.y,
            width: size.width,
            height: size.height,
            tileWidth: Double(tileWidth),
            tileHeight: Double(tileHeight)
        )
        return CGPoint(x: iso.x, y: iso.y)
    }

    static func depth(x: CGFloat, y: CGFloat, layer: CGFloat) -> CGFloat {
        20 + CGFloat(IsoProjection.depth(x: Double(x), y: Double(y))) * 2 + layer
    }

    static func diamondSize(tileWidth: CGFloat, tileHeight: CGFloat) -> CGSize {
        CGSize(width: tileWidth + 5, height: tileHeight + 5)
    }

    static func buildingSpriteSize(
        footprint: GridSize,
        texture: SKTexture,
        tileWidth: CGFloat
    ) -> CGSize {
        let diamondW = CGFloat(IsoProjection.footprintDiamondWidth(
            width: footprint.width,
            height: footprint.height,
            tileWidth: Double(tileWidth)
        ))
        let tex = texture.size()
        let aspect = tex.height / max(tex.width, 1)
        let width = diamondW * 1.06
        return CGSize(width: width, height: width * aspect)
    }

    static func clampCamera(
        _ camera: SKCameraNode,
        mapSize: Int,
        tileWidth: CGFloat,
        tileHeight: CGFloat,
        viewSize: CGSize
    ) {
        let corners = [
            gridToIso(x: 0, y: 0, tileWidth: tileWidth, tileHeight: tileHeight),
            gridToIso(x: CGFloat(mapSize), y: 0, tileWidth: tileWidth, tileHeight: tileHeight),
            gridToIso(x: 0, y: CGFloat(mapSize), tileWidth: tileWidth, tileHeight: tileHeight),
            gridToIso(x: CGFloat(mapSize), y: CGFloat(mapSize), tileWidth: tileWidth, tileHeight: tileHeight)
        ]
        let minX = corners.map(\.x).min() ?? 0
        let maxX = corners.map(\.x).max() ?? 0
        let minY = corners.map(\.y).min() ?? 0
        let maxY = corners.map(\.y).max() ?? 0
        let padX = viewSize.width * 0.35 * camera.xScale
        let padY = viewSize.height * 0.35 * camera.yScale
        camera.position.x = min(max(camera.position.x, minX - padX), maxX + padX)
        camera.position.y = min(max(camera.position.y, minY - padY), maxY + padY)
    }
}
