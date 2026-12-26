import SpriteKit
import SiegeWarsCore
import UIKit

/// Smooth 60fps presentation for villagers, soldiers, scouts, and wildlife.
final class ActorAnimator {
    struct Pose {
        var x: CGFloat
        var y: CGFloat
        var facingRight: Bool
    }

    private var poses: [Int: Pose] = [:]
    private var lastTime: TimeInterval = 0

    func reset() {
        poses.removeAll()
        lastTime = 0
    }

    func apply(
        sprite: SKSpriteNode,
        id: Int,
        target: CGPoint,
        gridX: CGFloat,
        gridY: CGFloat,
        time: TimeInterval,
        agent: VisualAgent,
        tileHeight: CGFloat
    ) {
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(0.05, time - lastTime)
        lastTime = time
        var pose = poses[id] ?? Pose(x: target.x, y: target.y, facingRight: true)
        let dx = target.x - pose.x
        let dy = target.y - pose.y
        pose.x += dx * CGFloat(1 - exp(-16 * dt))
        pose.y += dy * CGFloat(1 - exp(-16 * dt))
        if abs(dx) > 0.4 {
            pose.facingRight = dx >= 0
        }
        poses[id] = pose

        let moving = agent.moving || hypot(dx, dy) > 1.2
        let stride = moving ? sin(time * (agent.stealth ? 7 : 11) + Double(id)) : sin(time * 2.2 + Double(id) * 0.3)
        var bob = CGFloat(stride) * (moving ? (agent.kind == .rabbit ? 5.5 : 2.4) : 0.7)
        var tilt: CGFloat = moving ? CGFloat(sin(time * 11 + Double(id))) * 0.06 : 0
        var scale: CGFloat = 1 + CGFloat(sin(time * 2.4 + Double(id))) * 0.025

        switch agent.action {
        case .stealth:
            bob *= 0.45
            scale = 0.86 + CGFloat(sin(time * 3.0)) * 0.02
            sprite.alpha = agent.hidden ? 0.42 : 0.72
        case .chop:
            tilt = CGFloat(sin(time * 9)) * 0.18
            bob = abs(CGFloat(sin(time * 9))) * 2.2
            sprite.alpha = 1
        case .plant:
            tilt = CGFloat(sin(time * 5)) * 0.12
            bob = CGFloat(sin(time * 5)) * 1.4
            sprite.alpha = 1
        case .hunt:
            tilt = 0.08
            bob = 0.6
            sprite.alpha = 1
        case .carryGame:
            bob = CGFloat(sin(time * 8)) * 1.6
            sprite.alpha = 1
        case .hop:
            bob = abs(CGFloat(sin(time * 8 + Double(id)))) * 7
            sprite.alpha = 1
        case .graze:
            bob = CGFloat(sin(time * 1.6 + Double(id))) * 0.8
            tilt = CGFloat(sin(time * 1.2)) * 0.04
            sprite.alpha = 1
        case .walk, .idle:
            sprite.alpha = agent.hidden ? 0.45 : 1
        }

        sprite.position = CGPoint(x: pose.x, y: pose.y + bob)
        sprite.zRotation = tilt
        sprite.xScale = (pose.facingRight ? 1 : -1) * scale
        sprite.yScale = scale
        sprite.zPosition = IsoLayout.depth(x: gridX, y: gridY, layer: 0.55)

        if sprite.childNode(withName: "shadow") == nil {
            let shadow = SKSpriteNode(texture: MedievalArtCache.shared.texture("drop_shadow"))
            shadow.size = CGSize(width: 22, height: 9)
            shadow.name = "shadow"
            shadow.zPosition = -1
            sprite.addChild(shadow)
        }
        if let shadow = sprite.childNode(withName: "shadow") as? SKSpriteNode {
            shadow.position = CGPoint(x: 5, y: -tileHeight * 0.20)
            shadow.alpha = moving ? 0.55 : 0.42
            shadow.xScale = (pose.facingRight ? 1 : -1) * (1 + abs(CGFloat(stride)) * 0.10)
        }

        sprite.childNode(withName: "game")?.removeFromParent()
        if agent.carryingGame {
            let game = SKSpriteNode(color: UIColor(red: 0.55, green: 0.28, blue: 0.12, alpha: 1), size: CGSize(width: 10, height: 6))
            game.name = "game"
            game.position = CGPoint(x: 8, y: 8)
            game.zPosition = 2
            sprite.addChild(game)
        }

        sprite.childNode(withName: "select")?.removeFromParent()
        if agent.selected {
            let ring = SKShapeNode(ellipseOf: CGSize(width: 28, height: 12))
            ring.name = "select"
            ring.strokeColor = MedievalPalette.gold
            ring.lineWidth = 2
            ring.fillColor = .clear
            ring.position = CGPoint(x: 0, y: -8)
            ring.zPosition = -0.5
            sprite.addChild(ring)
        }
    }

    func forgetMissing(_ seen: Set<Int>) {
        poses = poses.filter { seen.contains($0.key) }
    }
}
