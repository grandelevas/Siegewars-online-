import SpriteKit
import UIKit

/// Loads the bundled Clash-style atlas once and reuses `SKTexture`s.
final class MedievalArtCache {
    static let shared = MedievalArtCache()

    private var textures: [String: SKTexture] = [:]
    private var images: [String: UIImage] = [:]
    private var anchors: [String: CGPoint] = [:]
    private var anchorsLoaded = false
    private let subdirectory = "MedievalArt"

    private init() {}

    func preload() {
        loadAnchorsIfNeeded()
        let names = [
            "terrain_meadow", "terrain_water", "terrain_dirt_sand",
            "tree_pine_tall", "mountain_massif_peak", "bld_castle_r0",
            "unit_scout_walk_0", "fx_vignette", "ui_panel"
        ]
        names.forEach { _ = texture($0) }
    }

    func anchor(_ name: String) -> CGPoint {
        loadAnchorsIfNeeded()
        let resolved = resolveName(name)
        return anchors[resolved] ?? anchors[name] ?? CGPoint(x: 0.5, y: 0.18)
    }

    func texture(_ name: String) -> SKTexture {
        if let cached = textures[name] {
            return cached
        }
        let resolved = resolveName(name)
        let texture: SKTexture
        if let image = loadImage(named: resolved) ?? loadImage(named: name) {
            texture = SKTexture(image: image)
        } else {
            texture = SKTexture(image: fallbackImage())
        }
        texture.filteringMode = .linear
        textures[name] = texture
        return texture
    }

    /// Maps legacy `unit_scout_0` / `tree_oak_0` names onto the painterly pack.
    func resolveName(_ name: String) -> String {
        if name.hasPrefix("tree_oak"), name != "tree_oak_lush" { return "tree_oak_lush" }
        if name.hasPrefix("tree_spruce"), name != "tree_spruce_slender" { return "tree_spruce_slender" }
        if name.hasPrefix("tree_pine"), name != "tree_pine_tall", name != "tree_pine_mossy" { return "tree_pine_tall" }
        if let walk = legacyWalkAlias(name), loadImage(named: walk) != nil {
            return walk
        }
        if loadImage(named: name) != nil {
            return name
        }
        if name.hasSuffix("_base") {
            let prefix = String(name.dropLast(5))
            if loadImage(named: "\(prefix)_walk_0") != nil {
                return "\(prefix)_walk_0"
            }
        }
        return name
    }

    private func legacyWalkAlias(_ name: String) -> String? {
        guard let underscore = name.lastIndex(of: "_") else { return nil }
        let suffix = name[name.index(after: underscore)...]
        guard suffix.count == 1, let frame = Int(suffix), (0...3).contains(frame) else { return nil }
        let prefix = String(name[..<underscore])
        return "\(prefix)_walk_\(frame)"
    }

    func textures(prefix: String, count: Int) -> [SKTexture] {
        (0..<count).map { texture("\(prefix)_\($0)") }
    }

    func uiImage(_ name: String) -> UIImage {
        if let cached = images[name] {
            return cached
        }
        let image = loadImage(named: resolveName(name)) ?? loadImage(named: name) ?? fallbackImage()
        images[name] = image
        return image
    }

    func cgImage(_ name: String) -> CGImage? {
        uiImage(name).cgImage
    }

    func hasImage(_ name: String) -> Bool {
        loadImage(named: resolveName(name)) != nil || loadImage(named: name) != nil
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
