import SpriteKit
import SiegeWarsCore
import UIKit

final class BattleScene: SKScene {
    var sessionProvider: (() -> GameSession?)?
    private let tileSize: CGFloat = 16
    private var world = SKNode()
    private var cameraNode = SKCameraNode()
    private var dragStart: CGPoint?
    private var lastRevision = -1

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.07, green: 0.06, blue: 0.05, alpha: 1)
        addChild(world)
        camera = cameraNode
        addChild(cameraNode)
        cameraNode.position = CGPoint(x: 50 * tileSize, y: 40 * tileSize)
        cameraNode.setScale(1.5)
        rebuild()
    }

    override func update(_ currentTime: TimeInterval) {
        guard let session = sessionProvider?() else { return }
        if session.revision != lastRevision {
            lastRevision = session.revision
            rebuild()
        }
    }

    func rebuild() {
        guard let battle = sessionProvider?()?.engine.battle else { return }
        world.removeAllChildren()
        for y in 0..<battle.map.size {
            for x in 0..<battle.map.size {
                let tile = SKSpriteNode(color: UIColor(red: 0.28, green: 0.34, blue: 0.22, alpha: 1), size: CGSize(width: tileSize - 0.3, height: tileSize - 0.3))
                tile.position = CGPoint(x: CGFloat(x) * tileSize + tileSize / 2, y: CGFloat(y) * tileSize + tileSize / 2)
                world.addChild(tile)
            }
        }
        let zone = SKShapeNode(rect: CGRect(x: 0, y: 0, width: CGFloat(battle.map.size) * tileSize, height: CGFloat(battle.deployZoneMinY) * tileSize))
        zone.fillColor = UIColor.systemBlue.withAlphaComponent(0.08)
        zone.strokeColor = .clear
        zone.zPosition = 1
        world.addChild(zone)

        for building in battle.buildings where building.hp > 0 {
            let width = CGFloat((building.tiles.map(\.x).max() ?? 0) - building.origin.x + 1) * tileSize
            let height = CGFloat((building.tiles.map(\.y).max() ?? 0) - building.origin.y + 1) * tileSize
            let node = SKShapeNode(rectOf: CGSize(width: width - 1, height: height - 1), cornerRadius: 2)
            node.fillColor = building.kind == .castle ? UIColor.brown : UIColor.darkGray
            node.strokeColor = .black
            node.position = CGPoint(x: CGFloat(building.origin.x) * tileSize + width / 2, y: CGFloat(building.origin.y) * tileSize + height / 2)
            node.zPosition = 2
            world.addChild(node)
        }

        if battle.civiliansHidden, let castle = battle.buildings.first(where: { $0.kind == .castle }) {
            let hide = SKLabelNode(text: "Cywile w zamku")
            hide.fontSize = 8
            hide.fontName = "AvenirNext-Medium"
            hide.fontColor = .white
            hide.position = CGPoint(x: CGFloat(castle.origin.x + 3) * tileSize, y: CGFloat(castle.origin.y + 3) * tileSize)
            hide.zPosition = 3
            world.addChild(hide)
        }

        for unit in battle.units where unit.hp > 0 {
            let node = SKShapeNode(circleOfRadius: unit.selected ? 6 : 5)
            node.fillColor = unit.isAttacker ? .systemRed : .systemBlue
            node.strokeColor = unit.selected ? .yellow : .black
            node.position = CGPoint(x: CGFloat(unit.x) * tileSize, y: CGFloat(unit.y) * tileSize)
            node.zPosition = 4
            world.addChild(node)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        dragStart = touches.first?.location(in: world)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let session = sessionProvider?(), let battle = session.engine.battle, let touch = touches.first else { return }
        let location = touch.location(in: world)
        let point = GridPoint(Int(location.x / tileSize), Int(location.y / tileSize))
        if let start = dragStart {
            let end = location
            if hypot(end.x - start.x, end.y - start.y) > 18 {
                let minX = min(start.x, end.x)
                let maxX = max(start.x, end.x)
                let minY = min(start.y, end.y)
                let maxY = max(start.y, end.y)
                let ids = battle.units.filter {
                    $0.isAttacker && $0.hp > 0
                        && CGFloat($0.x) * tileSize >= minX && CGFloat($0.x) * tileSize <= maxX
                        && CGFloat($0.y) * tileSize >= minY && CGFloat($0.y) * tileSize <= maxY
                }.map(\.id)
                Task { @MainActor in
                    session.engine.selectBattleUnits(ids)
                    session.bump()
                }
                return
            }
        }
        if battle.units.contains(where: { $0.isAttacker && Int($0.x.rounded()) == point.x && Int($0.y.rounded()) == point.y }) {
            if let unit = battle.units.first(where: { $0.isAttacker && Int($0.x.rounded()) == point.x && Int($0.y.rounded()) == point.y }) {
                Task { @MainActor in
                    session.engine.selectBattleUnits([unit.id])
                    session.bump()
                }
            }
        } else if !battle.selectedIDs.isEmpty {
            Task { @MainActor in
                session.engine.commandBattle(target: point)
                session.bump()
            }
        } else {
            Task { @MainActor in
                session.bump()
            }
        }
        dragStart = nil
    }
}
