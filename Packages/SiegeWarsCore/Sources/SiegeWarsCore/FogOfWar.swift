import Foundation

public enum FogVisibility: UInt8, Codable, Sendable {
    case unexplored = 0
    case explored = 1
    case visible = 2
}

/// Tile fog for opponent-built maps. Unexplored stays shrouded, previously
/// seen ground stays dim, and the scout's live vision radius is fully clear.
public struct FogOfWar: Codable, Equatable, Sendable {
    public var width: Int
    public var height: Int
    public var cells: [UInt8]

    public init(width: Int, height: Int) {
        self.width = max(width, 0)
        self.height = max(height, 0)
        cells = Array(repeating: FogVisibility.unexplored.rawValue, count: self.width * self.height)
    }

    public func visibility(x: Int, y: Int) -> FogVisibility {
        guard x >= 0, y >= 0, x < width, y < height, !cells.isEmpty else { return .unexplored }
        let index = y * width + x
        guard cells.indices.contains(index) else { return .unexplored }
        return FogVisibility(rawValue: cells[index]) ?? .unexplored
    }

    public func visibility(at point: GridPoint) -> FogVisibility {
        visibility(x: point.x, y: point.y)
    }

    public func isVisible(x: Double, y: Double) -> Bool {
        visibility(x: Int(floor(x)), y: Int(floor(y))) == .visible
    }

    public func isExplored(x: Double, y: Double) -> Bool {
        visibility(x: Int(floor(x)), y: Int(floor(y))) != .unexplored
    }

    public var exploredCount: Int {
        cells.filter { $0 != FogVisibility.unexplored.rawValue }.count
    }

    public var visibleCount: Int {
        cells.filter { $0 == FogVisibility.visible.rawValue }.count
    }

    /// Content hash so fog overlays rebuild only when a cell actually changes.
    public var contentHash: Int {
        var hasher = 2_166_136_261
        hasher = hasher &* 16_777_619 &+ width
        hasher = hasher &* 16_777_619 &+ height
        for cell in cells {
            hasher = hasher &* 16_777_619 &+ Int(cell)
        }
        return hasher
    }

    /// Drop live vision back to explored so the next reveal can paint a fresh radius.
    public mutating func beginFrame() {
        for index in cells.indices where cells[index] == FogVisibility.visible.rawValue {
            cells[index] = FogVisibility.explored.rawValue
        }
    }

    /// Snapshot used after scouting: live vision becomes remembered explored fog.
    public func remembered() -> FogOfWar {
        var copy = self
        copy.beginFrame()
        return copy
    }

    /// Paint previously scouted tiles as explored without granting live vision.
    public mutating func applyRemembered(_ intel: FogOfWar) {
        guard width == intel.width, height == intel.height else { return }
        let count = min(cells.count, intel.cells.count)
        for index in 0..<count where intel.cells[index] != FogVisibility.unexplored.rawValue {
            if cells[index] == FogVisibility.unexplored.rawValue {
                cells[index] = FogVisibility.explored.rawValue
            }
        }
    }

    public mutating func reveal(x: Double, y: Double, radius: Double) {
        guard width > 0, height > 0 else { return }
        let cx = finite(x)
        let cy = finite(y)
        let r = max(0, finite(radius))
        let minX = max(0, Int(floor(cx - r)))
        let maxX = min(width - 1, Int(ceil(cx + r)))
        let minY = max(0, Int(floor(cy - r)))
        let maxY = min(height - 1, Int(ceil(cy + r)))
        guard minX <= maxX, minY <= maxY else { return }
        let radius2 = r * r
        for ty in minY...maxY {
            for tx in minX...maxX {
                let dx = Double(tx) + 0.5 - cx
                let dy = Double(ty) + 0.5 - cy
                if dx * dx + dy * dy <= radius2 + 1e-9 {
                    cells[ty * width + tx] = FogVisibility.visible.rawValue
                }
            }
        }
    }

    private func finite(_ value: Double) -> Double {
        value.isFinite ? value : 0
    }
}
