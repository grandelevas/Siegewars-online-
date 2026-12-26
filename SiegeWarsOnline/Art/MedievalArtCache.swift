import SpriteKit
import UIKit

/// Loads the bundled Clash-style atlas once and reuses `SKTexture`s.
final class MedievalArtCache {
    static let shared = MedievalArtCache()

    private var textures: [String: SKTexture] = [:]
    private var anchors: [String: CGPoint] = [:]
    private var anchorsLoaded = false
    private let subdirectory = "MedievalArt"

    private init() {}

    func preload() {
        loadAnchorsIfNeeded()
        let names = [
            "grass_0", "water_0", "mountain_0", "tree_pine_0", "bld_castle_r0",
            "unit_carrier_0", "fx_vignette", "ui_panel"
        ]
        names.forEach { _ = texture($0) }
    }

    func anchor(_ name: String) -> CGPoint {
        loadAnchorsIfNeeded()
        return anchors[name] ?? CGPoint(x: 0.5, y: 0.18)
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

    private func loadAnchorsIfNeeded() {
        guard !anchorsLoaded else { return }
        anchorsLoaded = true
        let bundle = Bundle.main
        let url =
            bundle.url(forResource: "anchors", withExtension: "json", subdirectory: subdirectory)
            ?? bundle.url(forResource: "anchors", withExtension: "json")
        guard let url, let data = try? Data(contentsOf: url),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: [Double]] else {
            return
        }
        for (name, pair) in raw where pair.count >= 2 {
            anchors[name] = CGPoint(x: pair[0], y: pair[1])
        }
    }

    private func fallbackImage() -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24))
        return renderer.image { ctx in
            UIColor(red: 0.34, green: 0.68, blue: 0.28, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
        }
    }
}

enum MedievalPalette {
    static let void = UIColor(red: 0.38, green: 0.70, blue: 0.36, alpha: 1)
    static let iron = UIColor(red: 0.58, green: 0.36, blue: 0.18, alpha: 1)
    static let slate = UIColor(red: 0.28, green: 0.46, blue: 0.78, alpha: 1)
    static let parchment = UIColor.white
    static let gold = UIColor(red: 0.94, green: 0.76, blue: 0.26, alpha: 1)
    static let crimson = UIColor(red: 0.86, green: 0.22, blue: 0.22, alpha: 1)
    static let moss = UIColor(red: 0.28, green: 0.68, blue: 0.32, alpha: 1)
    static let royal = UIColor(red: 0.20, green: 0.42, blue: 0.82, alpha: 1)
}
