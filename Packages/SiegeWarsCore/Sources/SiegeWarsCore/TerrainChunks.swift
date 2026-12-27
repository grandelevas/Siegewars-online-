import Foundation

/// High-density isometric terrain is baked in small Retina chunks so no GPU
/// texture exceeds the 2048 px Metal limit and close-up zoom stays sharp.
public enum TerrainChunks {
    public static let tilesPerChunk = 8
    public static let pixelsPerTile = 160
    public static let maxTextureDimension = 2048
    public static let requiredTextureNames = ["terrain_meadow", "terrain_water", "terrain_dirt_sand"]

    /// Hard cap on high-res 1280×640 chunk textures resident at once.
    public static let maxResidentHighResChunks = 32
    /// Main-thread SpriteKit uploads per frame after background CPU baking.
    public static let maxUploadsPerFrame = 2
    /// Above this SpriteKit camera scale the full-map overview is enough.
    public static let detailSkipCameraScale = 0.85
    public static let overviewPixelWidth = 2048
    public static let overviewPixelHeight = 1024

    public static var chunkPixelWidth: Int { tilesPerChunk * pixelsPerTile }
    public static var chunkPixelHeight: Int { tilesPerChunk * pixelsPerTile / 2 }

    public static var dimensionsAreMetalSafe: Bool {
        chunkPixelWidth <= maxTextureDimension
            && chunkPixelHeight <= maxTextureDimension
            && overviewPixelWidth <= maxTextureDimension
            && overviewPixelHeight <= maxTextureDimension
    }

    public static func chunkCount(mapSize: Int) -> Int {
        (max(mapSize, 0) + tilesPerChunk - 1) / tilesPerChunk
    }

    public static func totalChunkCount(mapSize: Int) -> Int {
        let count = chunkCount(mapSize: mapSize)
        return count * count
    }

    public static func shouldBakeHighResDetail(cameraScale: Double) -> Bool {
        cameraScale.isFinite && cameraScale <= detailSkipCameraScale
    }

    public struct Key: Hashable, Sendable {
        public var x: Int
        public var y: Int

        public init(x: Int, y: Int) {
            self.x = x
            self.y = y
        }
    }

    /// Visible 8×8 chunks covering an isometric camera viewport, padded by two tiles.
    public static func visibleChunkKeys(
        cameraX: Double,
        cameraY: Double,
        viewWidth: Double,
        viewHeight: Double,
        cameraScale: Double,
        mapSize: Int,
        tileWidth: Double,
        tileHeight: Double
    ) -> [Key] {
        let count = chunkCount(mapSize: mapSize)
        guard count > 0 else { return [] }
        let scale = max(0.0001, cameraScale.isFinite ? cameraScale : 1)
        let width = max(1, viewWidth.isFinite ? viewWidth : 1)
        let height = max(1, viewHeight.isFinite ? viewHeight : 1)
        let pad = max(width, height) * scale * 0.85
        let camX = cameraX.isFinite ? cameraX : 0
        let camY = cameraY.isFinite ? cameraY : 0
        let corners = [
            IsoProjection.isoToGrid(x: camX - pad, y: camY - pad, tileWidth: tileWidth, tileHeight: tileHeight),
            IsoProjection.isoToGrid(x: camX + pad, y: camY - pad, tileWidth: tileWidth, tileHeight: tileHeight),
            IsoProjection.isoToGrid(x: camX - pad, y: camY + pad, tileWidth: tileWidth, tileHeight: tileHeight),
            IsoProjection.isoToGrid(x: camX + pad, y: camY + pad, tileWidth: tileWidth, tileHeight: tileHeight)
        ]
        let minGX = (corners.map(\.x).min() ?? 0) - 2
        let maxGX = (corners.map(\.x).max() ?? 0) + 2
        let minGY = (corners.map(\.y).min() ?? 0) - 2
        let maxGY = (corners.map(\.y).max() ?? 0) + 2
        let tiles = Double(tilesPerChunk)
        let minCX = max(0, Int(floor(minGX / tiles)))
        let maxCX = min(count - 1, Int(floor(maxGX / tiles)))
        let minCY = max(0, Int(floor(minGY / tiles)))
        let maxCY = min(count - 1, Int(floor(maxGY / tiles)))
        var keys: [Key] = []
        if minCX <= maxCX && minCY <= maxCY {
            keys.reserveCapacity((maxCX - minCX + 1) * (maxCY - minCY + 1))
            for cy in minCY...maxCY {
                for cx in minCX...maxCX {
                    keys.append(Key(x: cx, y: cy))
                }
            }
        }
        if keys.isEmpty {
            keys.append(Key(x: count / 2, y: count / 2))
        }
        return keys
    }

    /// Keep at most `cap` keys, preferring the most recently used visible chunks.
    public static func lruResidentKeys(
        visible: [Key],
        previousLRU: [Key],
        cap: Int = maxResidentHighResChunks
    ) -> [Key] {
        let limit = max(0, cap)
        guard limit > 0 else { return [] }
        var ordered: [Key] = []
        var seen = Set<Key>()
        for key in previousLRU where !visible.contains(key) {
            if seen.insert(key).inserted {
                ordered.append(key)
            }
        }
        for key in visible {
            ordered.removeAll { $0 == key }
            seen.insert(key)
            ordered.append(key)
        }
        if ordered.count > limit {
            ordered.removeFirst(ordered.count - limit)
        }
        return ordered
    }

    /// Streaming budget used by tests: zoomed-out cameras keep zero high-res chunks.
    public static func highResResidentBudget(
        cameraScale: Double,
        visibleCount: Int,
        cap: Int = maxResidentHighResChunks
    ) -> Int {
        guard shouldBakeHighResDetail(cameraScale: cameraScale) else { return 0 }
        return min(max(0, cap), max(0, visibleCount))
    }
}
