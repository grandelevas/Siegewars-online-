import SpriteKit
import UIKit

/// Multi-part human rig sliced from the painterly unit art so legs and arms
/// can stride independently of the torso.
enum CharacterRig {
    static let humanPrefixes: Set<String> = [
        "unit_worker", "unit_woodcutter", "unit_carrier", "unit_hunter",
        "unit_scout", "unit_archer", "unit_swordsman", "unit_spearman",
        "unit_enemy_raider"
    ]

    static func isHumanTexture(_ name: String) -> Bool {
        humanPrefixes.contains { name.hasPrefix($0) }
    }

    static func make(textureName: String, size: CGSize) -> SKNode {
        let root = SKNode()
        root.name = "rig"
        let source = MedievalArtCache.shared.texture(baseTextureName(textureName))
        let parts: [(String, CGRect, CGPoint, CGFloat)] = [
            ("backLeg", CGRect(x: 0.02, y: 0.00, width: 0.50, height: 0.40), CGPoint(x: 0.50, y: 0.96), -0.4),
            ("frontLeg", CGRect(x: 0.40, y: 0.00, width: 0.56, height: 0.42), CGPoint(x: 0.48, y: 0.96), 0.2),
            ("torsoHead", CGRect(x: 0.04, y: 0.30, width: 0.92, height: 0.70), CGPoint(x: 0.50, y: 0.08), 0.6),
            ("frontArmTool", CGRect(x: 0.52, y: 0.34, width: 0.46, height: 0.42), CGPoint(x: 0.12, y: 0.82), 1.0)
        ]
        for (name, rect, anchor, z) in parts {
            let texture = SKTexture(rect: rect, in: source)
            texture.filteringMode = .linear
            let sprite = SKSpriteNode(texture: texture)
            sprite.name = name
            sprite.anchorPoint = anchor
            sprite.size = CGSize(width: size.width * rect.width, height: size.height * rect.height)
            sprite.zPosition = z
            switch name {
            case "backLeg":
                sprite.position = CGPoint(x: -size.width * 0.08, y: size.height * 0.36)
            case "frontLeg":
                sprite.position = CGPoint(x: size.width * 0.10, y: size.height * 0.36)
            case "torsoHead":
                sprite.position = CGPoint(x: 0, y: size.height * 0.34)
            default:
                sprite.position = CGPoint(x: size.width * 0.16, y: size.height * 0.58)
            }
            root.addChild(sprite)
        }
        root.userData = NSMutableDictionary()
        root.userData?["rigSize"] = NSValue(cgSize: size)
        root.userData?["texture"] = baseTextureName(textureName)
        return root
    }

    static func needsRebuild(_ node: SKNode, textureName: String, size: CGSize) -> Bool {
        guard node.childNode(withName: "rig") != nil || node.name == "rig" else { return true }
        let rig = node.name == "rig" ? node : node.childNode(withName: "rig")
        let stored = rig?.userData?["texture"] as? String
        let storedSize = (rig?.userData?["rigSize"] as? NSValue)?.cgSizeValue
        return stored != baseTextureName(textureName) || storedSize != size
    }

    static func apply(
        rig: SKNode,
        stridePhase: CGFloat,
        walking: Bool,
        time: TimeInterval,
        id: Int,
        working: Bool
    ) {
        let settle: CGFloat = walking ? 1 : 0
        let swing = sin(stridePhase)
        let back = rig.childNode(withName: "backLeg")
        let front = rig.childNode(withName: "frontLeg")
        let torso = rig.childNode(withName: "torsoHead")
        let arm = rig.childNode(withName: "frontArmTool")
        let legAngle = CGFloat.pi / 180 * 26
        let armAngle = CGFloat.pi / 180 * 19
        back?.zRotation = swing * legAngle * settle
        front?.zRotation = -swing * legAngle * settle
        if working {
            arm?.zRotation = CGFloat(sin(time * 8 + Double(id))) * 0.28
        } else {
            arm?.zRotation = -swing * armAngle * settle
        }
        let breath = walking ? 0 : CGFloat(sin(time * 1.6 + Double(id) * 0.3)) * 0.012
        torso?.yScale = 1 + breath
        torso?.position.y = (torso?.userData?["baseY"] as? CGFloat) ?? torso?.position.y ?? 0
        if torso?.userData == nil {
            torso?.userData = NSMutableDictionary()
        }
        if torso?.userData?["baseY"] == nil {
            torso?.userData?["baseY"] = torso?.position.y
        }
        let baseY = (torso?.userData?["baseY"] as? CGFloat) ?? 0
        let strideLift = walking ? abs(swing) * 0.7 : 0
        torso?.position.y = baseY + strideLift
        if !walking {
            back?.zRotation += (0 - (back?.zRotation ?? 0)) * 0.28
            front?.zRotation += (0 - (front?.zRotation ?? 0)) * 0.28
            if !working {
                arm?.zRotation += (0 - (arm?.zRotation ?? 0)) * 0.22
            }
        }
    }

    static func baseTextureName(_ name: String) -> String {
        if name.contains("_walk_") {
            return String(name.split(separator: "_walk_").first ?? Substring(name)) + "_base"
        }
        if name.hasSuffix("_base") { return name }
        return name
    }
}
