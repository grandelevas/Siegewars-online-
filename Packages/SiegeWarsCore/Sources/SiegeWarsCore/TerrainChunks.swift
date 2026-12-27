import Foundation

/// High-density isometric terrain is baked in small Retina chunks so no GPU
/// texture exceeds the 2048 px Metal limit and close-up zoom stays sharp.
public enum TerrainChunks {
    public static let tilesPerChunk = 8
    public static let pixelsPerTile = 160
    public static let maxTextureDimension = 2048
    public static let requiredTextureNames = ["terrain_meadow", "terrain_water", "terrain_dirt_sand"]

    public static var chunkPixelWidth: Int { tilesPerChunk * pixelsPerTile }
    public static var chunkPixelHeight: Int { tilesPerChunk * pixelsPerTile / 2 }

    public static var dimensionsAreMetalSafe: Bool {
        chunkPixelWidth <= maxTextureDimension && chunkPixelHeight <= maxTextureDimension
    }

    public static func chunkCount(mapSize: Int) -> Int {
        (mapSize + tilesPerChunk - 1) / tilesPerChunk
    }
}
