import SpriteKit
import SiegeWarsCore
import UIKit

final class CastleMapScene: SKScene {
    var sessionProvider: (() -> GameSession?)?
    private let tileSize: CGFloat = 18
    private var mapNode = SKNode()
    private var overlayNode = SKNode()
    private var cameraNode = SKCameraNode()
    private var lastRevision = -1
    private var lastPan: CGPoint?

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.08, green: 0.07, blue: 0.06, alpha: 1)
        anchorPoint = .zero
        addChild(mapNode)
        addChild(overlayNode)
        camera = cameraNode
        addChild(cameraNode)
        cameraNode.position = CGPoint(x: 50 * tileSize, y: 50 * tileSize)
        cameraNode.setScale(1.4)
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
        guard let session = sessionProvider?() else { return }
        let state = session.state
        mapNode.removeAllChildren()
        overlayNode.removeAllChildren()

        for y in 0..<state.map.size {
            for x in 0..<state.map.size {
                let point = GridPoint(x, y)
                let tile = SKSpriteNode(color: color(for: state.map, at: point), size: CGSize(width: tileSize - 0.4, height: tileSize - 0.4))
                tile.position = position(for: point)
                tile.zPosition = 0
                mapNode.addChild(tile)
                if state.map.hasTree(at: point) {
                    let tree = SKShapeNode(circleOfRadius: 3.2)
                    tree.fillColor = UIColor(red: 0.12, green: 0.32, blue: 0.14, alpha: 1)
                    tree.strokeColor = .clear
                    tree.position = position(for: point)
                    tree.zPosition = 1
                    mapNode.addChild(tree)
                }
            }
        }

        for building in state.buildings {
            let size = building.footprint
            let node = SKShapeNode(rectOf: CGSize(width: CGFloat(size.width) * tileSize - 2, height: CGFloat(size.height) * tileSize - 2), cornerRadius: 3)
            node.fillColor = buildingColor(building)
            node.strokeColor = building.id == session.selectedBuildingID ? .yellow : UIColor(white: 0.15, alpha: 1)
            node.lineWidth = building.id == session.selectedBuildingID ? 2 : 1
            node.position = CGPoint(
                x: (CGFloat(building.origin.x) + CGFloat(size.width) / 2) * tileSize,
                y: (CGFloat(building.origin.y) + CGFloat(size.height) / 2) * tileSize
            )
            node.zPosition = 2
            mapNode.addChild(node)

            let label = SKLabelNode(text: shortName(building.kind))
            label.fontName = "AvenirNext-Bold"
            label.fontSize = 7
            label.fontColor = .white
            label.verticalAlignmentMode = .center
            label.position = node.position
            label.zPosition = 3
            mapNode.addChild(label)
        }

        if let origin = session.previewOrigin, let kind = session.placingKind ?? (state.phase == .mapSelect ? .castle : nil) {
            let size = Catalog.definition(for: kind).footprint.rotated(session.placingRotation)
            let valid = Placement.validate(kind: kind, origin: origin, rotation: session.placingRotation, state: state) == nil
            let preview = SKShapeNode(rectOf: CGSize(width: CGFloat(size.width) * tileSize - 2, height: CGFloat(size.height) * tileSize - 2), cornerRadius: 3)
            preview.fillColor = (valid ? UIColor.systemGreen : UIColor.systemRed).withAlphaComponent(0.35)
            preview.strokeColor = valid ? .green : .red
            preview.position = CGPoint(
                x: (CGFloat(origin.x) + CGFloat(size.width) / 2) * tileSize,
                y: (CGFloat(origin.y) + CGFloat(size.height) / 2) * tileSize
            )
            preview.zPosition = 4
            overlayNode.addChild(preview)
        }

        for agent in session.engine.visualAgents() {
            let dot = SKShapeNode(circleOfRadius: agent.kind == .carrier ? 3.4 : 2.6)
            switch agent.kind {
            case .carrier: dot.fillColor = agent.hasDonkey ? .orange : .white
            case .worker: dot.fillColor = .cyan
            case .donkey: dot.fillColor = .brown
            case .scout: dot.fillColor = .yellow
            case .soldier: dot.fillColor = .red
            }
            dot.strokeColor = .black
            dot.position = CGPoint(x: CGFloat(agent.x) * tileSize + tileSize / 2, y: CGFloat(agent.y) * tileSize + tileSize / 2)
            dot.zPosition = 5
            overlayNode.addChild(dot)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        lastPan = touches.first?.location(in: self)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let last = lastPan else { return }
        let current = touch.location(in: self)
        let dx = current.x - last.x
        let dy = current.y - last.y
        if hypot(dx, dy) > 6 {
            cameraNode.position.x -= dx
            cameraNode.position.y -= dy
            lastPan = current
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let session = sessionProvider?() else { return }
        let location = touch.location(in: mapNode)
        let point = GridPoint(Int(location.x / tileSize), Int(location.y / tileSize))
        if session.placingKind != nil || session.state.phase == .mapSelect {
            Task { @MainActor in
                session.updatePreview(point)
            }
        }
        Task { @MainActor in
            session.tapTile(point)
        }
        lastPan = nil
    }

    func zoom(by scale: CGFloat) {
        let next = min(3.2, max(0.55, cameraNode.xScale / scale))
        cameraNode.setScale(next)
    }

    private func position(for point: GridPoint) -> CGPoint {
        CGPoint(x: CGFloat(point.x) * tileSize + tileSize / 2, y: CGFloat(point.y) * tileSize + tileSize / 2)
    }

    private func color(for map: GameMap, at point: GridPoint) -> UIColor {
        switch map.terrain(at: point) {
        case .plains: return UIColor(red: 0.33, green: 0.42, blue: 0.24, alpha: 1)
        case .forest: return UIColor(red: 0.16, green: 0.28, blue: 0.16, alpha: 1)
        case .mountains: return UIColor(red: 0.38, green: 0.36, blue: 0.34, alpha: 1)
        case .water: return UIColor(red: 0.16, green: 0.28, blue: 0.42, alpha: 1)
        case .coal: return UIColor(red: 0.18, green: 0.18, blue: 0.18, alpha: 1)
        case .iron: return UIColor(red: 0.45, green: 0.28, blue: 0.22, alpha: 1)
        case .gold: return UIColor(red: 0.55, green: 0.45, blue: 0.16, alpha: 1)
        }
    }

    private func buildingColor(_ building: Building) -> UIColor {
        if building.phase != .active {
            return UIColor(red: 0.45, green: 0.32, blue: 0.18, alpha: 0.85)
        }
        switch building.kind {
        case .castle: return UIColor(red: 0.42, green: 0.30, blue: 0.18, alpha: 1)
        case .wall, .gate, .defenseTower: return UIColor(red: 0.35, green: 0.35, blue: 0.38, alpha: 1)
        case .smallHouse, .mediumHouse, .largeHouse: return UIColor(red: 0.50, green: 0.28, blue: 0.20, alpha: 1)
        case .barracks: return UIColor(red: 0.40, green: 0.16, blue: 0.16, alpha: 1)
        default: return UIColor(red: 0.36, green: 0.26, blue: 0.16, alpha: 1)
        }
    }

    private func shortName(_ kind: BuildingKind) -> String {
        switch kind {
        case .castle: return "Zamek"
        case .woodcutter: return "Drwal"
        case .sawmill: return "Tartak"
        case .quarry: return "Kamień"
        case .hunter: return "Myśliwy"
        case .barracks: return "Baraki"
        case .smallHouse: return "Dom"
        default: return String(kind.polishName.prefix(6))
        }
    }
}
