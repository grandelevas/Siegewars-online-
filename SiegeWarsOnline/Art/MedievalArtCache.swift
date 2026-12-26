import SpriteKit
import UIKit

/// Loads the bundled dark-medieval atlas once and reuses `SKTexture`s.
final class MedievalArtCache {
    static let shared = MedievalArtCache()

    private var textures: [String: SKTexture] = [:]
    private let subdirectory = "MedievalArt"

    private init() {}

    func preload() {
        let names = [
            "grass_0", "water_0", "mountain_0", "tree_pine_0", "bld_castle_r0",
            "unit_carrier_0", "fx_vignette", "ui_panel"
        ]
        names.forEach { _ = texture($0) }
    }

    func texture(_ name: String) -> SKTexture {
        if let cached = textures[name] {
            return cached
        }
        let texture: SKTexture
        if let image = loadImage(named: name) {
            texture = SKTexture(image: image)
        } else {
            texture = SKTexture(image: fallbackImage())
        }
        texture.filteringMode = .linear
        textures[name] = texture
        return texture
    }

    func textures(prefix: String, count: Int) -> [SKTexture] {
        (0..<count).map { texture("\(prefix)_\($0)") }
    }

    func uiImage(_ name: String) -> UIImage {
        loadImage(named: name) ?? fallbackImage()
    }

    private func loadImage(named name: String) -> UIImage? {
        let bundle = Bundle.main
        let url =
            bundle.url(forResource: name, withExtension: "png", subdirectory: subdirectory)
            ?? bundle.url(forResource: name, withExtension: "png")
        guard let url, let data = try? Data(contentsOf: url), let image = UIImage(data: data), let cgImage = image.cgImage else {
            return nil
        }
        return UIImage(cgImage: cgImage, scale: 3.0, orientation: .up)
    }

    private func fallbackImage() -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24))
        return renderer.image { ctx in
            UIColor(red: 0.16, green: 0.18, blue: 0.12, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
        }
    }
}

enum MedievalPalette {
    static let void = UIColor(red: 0.05, green: 0.045, blue: 0.04, alpha: 1)
    static let iron = UIColor(red: 0.16, green: 0.14, blue: 0.12, alpha: 1)
    static let slate = UIColor(red: 0.22, green: 0.24, blue: 0.26, alpha: 1)
    static let parchment = UIColor(red: 0.78, green: 0.70, blue: 0.52, alpha: 1)
    static let gold = UIColor(red: 0.72, green: 0.58, blue: 0.30, alpha: 1)
    static let crimson = UIColor(red: 0.55, green: 0.16, blue: 0.16, alpha: 1)
    static let moss = UIColor(red: 0.28, green: 0.36, blue: 0.22, alpha: 1)
}
