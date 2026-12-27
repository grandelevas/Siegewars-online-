import SpriteKit
import SiegeWarsCore
import UIKit

/// Smooth 60fps presentation for villagers, soldiers, scouts, and wildlife.
final class ActorAnimator {
    struct Pose {
        var x: CGFloat
        var y: CGFloat
        var facingRight: Bool
        var traveled: CGFloat
        var moving: Bool
    }

    private var poses: [Int: Pose] = [:]
    private var lastTime: TimeInterval = 0
    private var frameDelta: CGFloat = 1.0 / 60.0

    func reset() {
        poses.removeAll()
        lastTime = 0
        frameDelta = 1.0 / 60.0
    }

    func beginFrame(_ time: TimeInterval) {
        frameDelta = lastTime == 0 ? 1.0 / 60.0 : CGFloat(min(0.05, max(0, time - lastTime)))
        lastTime = time
    }

    @discardableResult
    func apply(
        sprite: SKSpriteNode,
        id: Int,
        target: CGPoint,
        gridX: CGFloat,
        gridY: CGFloat,
        time: TimeInterval,
        agent: VisualAgent,
        tileHeight: CGFloat
    ) -> Int {
        let dt = frameDelta
        var pose = poses[id] ?? Pose(x: target.x, y: target.y, facingRight: true, traveled: 0, moving: false)
        let dx = target.x - pose.x
        let dy = target.y - pose.y
        let previousX = pose.x
        let previousY = pose.y
        pose.x += dx * CGFloat(1 - exp(-16 * dt))
        pose.y += dy * CGFloat(1 - exp(-16 * dt))
        let step = hypot(pose.x - previousX, pose.y - previousY)
        pose.traveled += step
        pose.moving = step > 0.28 || hypot(dx, dy) > 1.4
        if abs(dx) > 0.35 {
            pose.facingRight = dx >= 0
        } else if abs(agent.facing) > 0.01 {
            let screenDX = CGFloat(cos(agent.facing) - sin(agent.facing))
            if abs(screenDX) > 0.08 {
                pose.facingRight = screenDX >= 0
            }
        }
        poses[id] = pose

        let working = agent.action == .chop || agent.action == .plant || agent.action == .hunt
        let walking = pose.moving && !working
        let stride = walking ? sin(Double(pose.traveled) * 0.42) : sin(time * 1.7 + Double(id) * 0.37)
        var bob: CGFloat = walking ? abs(CGFloat(stride)) * (agent.kind == .rabbit ? 3.2 : 1.1) : CGFloat(stride) * 0.35
        var tilt: CGFloat = walking ? CGFloat(sin(Double(pose.traveled) * 0.42)) * 0.035 : 0
        var scale: CGFloat = walking ? 1 : 1 + CGFloat(sin(time * 1.8 + Double(id))) * 0.018

        switch agent.action {
        case .stealth:
            bob *= 0.4
            scale = 0.88 + CGFloat(sin(time * 2.2 + Double(id))) * 0.012
            sprite.alpha = agent.hidden ? 0.42 : 0.72
        case .chop:
            tilt = CGFloat(sin(time * 9 + Double(id))) * 0.16
            bob = abs(CGFloat(sin(time * 9 + Double(id)))) * 1.6
            sprite.alpha = 1
        case .plant:
            tilt = CGFloat(sin(time * 5 + Double(id))) * 0.10
            bob = CGFloat(sin(time * 5 + Double(id))) * 0.8
            sprite.alpha = 1
        case .hunt:
            tilt = 0.06
            bob = 0.4
            sprite.alpha = 1
        case .carryGame:
            bob = walking ? abs(CGFloat(stride)) * 1.2 : 0.3
            sprite.alpha = 1
        case .hop:
            bob = walking ? abs(CGFloat(sin(Double(pose.traveled) * 0.55))) * 6.5 : CGFloat(stride) * 0.4
            sprite.alpha = 1
        case .graze:
            bob = walking ? abs(CGFloat(stride)) * 1.0 : CGFloat(sin(time * 1.3 + Double(id))) * 0.45
            tilt = walking ? 0 : CGFloat(sin(time * 1.1 + Double(id))) * 0.03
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
            let shadow = SKSpriteNode(texture: MedievalArtCache.shared.texture("contact_shadow"))
            shadow.size = CGSize(width: max(18, sprite.size.width * 0.62), height: max(8, sprite.size.width * 0.22))
            shadow.name = "shadow"
            shadow.zPosition = -1
            sprite.addChild(shadow)
        }
        if let shadow = sprite.childNode(withName: "shadow") as? SKSpriteNode {
            shadow.position = CGPoint(x: 0, y: 1)
            shadow.alpha = walking ? 0.62 : 0.48
            shadow.xScale = pose.facingRight ? 1 : -1
        }

        sprite.childNode(withName: "game")?.removeFromParent()
        if agent.carryingGame {
            let game = SKSpriteNode(color: UIColor(red: 0.55, green: 0.28, blue: 0.12, alpha: 1), size: CGSize(width: 12, height: 7))
            game.name = "game"
            game.position = CGPoint(x: 10, y: 14)
            game.zPosition = 2
            sprite.addChild(game)
        }

        sprite.childNode(withName: "select")?.removeFromParent()
        if agent.selected {
            let ring = SKShapeNode(ellipseOf: CGSize(width: 34, height: 14))
            ring.name = "select"
            ring.strokeColor = MedievalPalette.gold
            ring.lineWidth = 2
            ring.fillColor = .clear
            ring.position = CGPoint(x: 0, y: 2)
            ring.zPosition = -0.5
            sprite.addChild(ring)
        }

        _ = tileHeight
        if !walking { return 0 }
        return Int(pose.traveled / 8.0) % 4
    }

    func isWalking(_ id: Int) -> Bool {
        poses[id]?.moving ?? false
    }

    func forgetMissing(_ seen: Set<Int>) {
        poses = poses.filter { seen.contains($0.key) }
    }
}
