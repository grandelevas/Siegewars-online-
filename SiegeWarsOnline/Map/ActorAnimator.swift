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
        var stridePhase: CGFloat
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
        node: SKNode,
        id: Int,
        target: CGPoint,
        gridX: CGFloat,
        gridY: CGFloat,
        time: TimeInterval,
        agent: VisualAgent,
        tileHeight: CGFloat
    ) -> Int {
        let dt = frameDelta
        var pose = poses[id] ?? Pose(x: target.x, y: target.y, facingRight: true, traveled: 0, moving: false, stridePhase: 0)
        let dx = target.x - pose.x
        let dy = target.y - pose.y
        let previousX = pose.x
        let previousY = pose.y
        pose.x += dx * CGFloat(1 - exp(-16 * dt))
        pose.y += dy * CGFloat(1 - exp(-16 * dt))
        let step = hypot(pose.x - previousX, pose.y - previousY)
        pose.traveled += step
        pose.moving = step > 0.22 || hypot(dx, dy) > 1.2 || agent.moving
        if abs(dx) > 0.35 {
            pose.facingRight = dx >= 0
        } else if abs(agent.facing) > 0.01 {
            let screenDX = CGFloat(cos(agent.facing) - sin(agent.facing))
            if abs(screenDX) > 0.08 {
                pose.facingRight = screenDX >= 0
            }
        }
        pose.stridePhase = pose.traveled * 0.38
        poses[id] = pose

        let walking = pose.moving
        var hop: CGFloat = 0
        if agent.kind == .rabbit, walking {
            hop = abs(sin(pose.stridePhase * 1.15)) * 5.4
        }

        node.position = CGPoint(x: pose.x, y: pose.y + hop)
        node.zRotation = 0
        let facing: CGFloat = pose.facingRight ? 1 : -1
        node.xScale = facing
        node.yScale = 1
        node.zPosition = IsoLayout.depth(x: gridX, y: gridY, layer: 0.55)
        node.alpha = agent.hidden ? 0.45 : (agent.action == .stealth ? 0.72 : 1)

        if let rig = node.childNode(withName: "rig") {
            CharacterRig.apply(
                rig: rig,
                stridePhase: pose.stridePhase,
                walking: walking,
                time: time,
                id: id,
                working: !walking && (agent.action == .chop || agent.action == .plant || agent.action == .hunt)
            )
        }

        if node.childNode(withName: "shadow") == nil {
            let shadow = SKSpriteNode(texture: MedievalArtCache.shared.texture("contact_shadow"))
            shadow.size = CGSize(width: 28, height: 10)
            shadow.name = "shadow"
            shadow.zPosition = -1
            node.addChild(shadow)
        }
        if let shadow = node.childNode(withName: "shadow") as? SKSpriteNode {
            shadow.position = CGPoint(x: 0, y: 1 - hop)
            shadow.alpha = walking ? 0.62 : 0.48
            shadow.xScale = facing
        }

        node.childNode(withName: "game")?.removeFromParent()
        if agent.carryingGame {
            let game = SKSpriteNode(color: UIColor(red: 0.55, green: 0.28, blue: 0.12, alpha: 1), size: CGSize(width: 12, height: 7))
            game.name = "game"
            game.position = CGPoint(x: 10, y: 14)
            game.zPosition = 2
            node.addChild(game)
        }

        node.childNode(withName: "select")?.removeFromParent()
        if agent.selected {
            let ring = SKShapeNode(ellipseOf: CGSize(width: 34, height: 14))
            ring.name = "select"
            ring.strokeColor = MedievalPalette.gold
            ring.lineWidth = 2
            ring.fillColor = .clear
            ring.position = CGPoint(x: 0, y: 2)
            ring.zPosition = -0.5
            node.addChild(ring)
        }

        _ = tileHeight
        if agent.kind == .deer {
            return walking ? Int(pose.traveled / 7.0) % 4 : 0
        }
        if agent.kind == .rabbit {
            return walking ? Int(pose.traveled / 6.0) % 4 : 0
        }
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
