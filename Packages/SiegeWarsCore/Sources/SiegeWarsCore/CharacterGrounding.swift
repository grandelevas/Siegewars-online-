import Foundation

public enum CharacterGrounding {
    /// Lift that puts a model's lowest vertex on the terrain surface.
    public static func footOffset(modelMinY: Double, scale: Double = 1) -> Double {
        let minY = modelMinY.isFinite ? modelMinY : 0
        let safeScale = scale.isFinite && scale > 0 ? scale : 1
        return -minY * safeScale
    }

    public static func groundedY(terrainHeight: Double, modelMinY: Double, scale: Double = 1) -> Double {
        let ground = terrainHeight.isFinite ? terrainHeight : Heightfield3D.waterLevel
        return ground + footOffset(modelMinY: modelMinY, scale: scale)
    }

    public static func terrainHeight(map: GameMap, gridX: Double, gridY: Double) -> Double {
        Heightfield3D.height(map: map, gridX: gridX, gridY: gridY)
    }
}
