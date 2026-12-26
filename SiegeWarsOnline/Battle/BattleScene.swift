import SpriteKit
import SiegeWarsCore
import UIKit

final class BattleScene: SKScene {
    var sessionProvider: (() -> GameSession?)?
    private let tileSize: CGFloat = 20
    private let art = MedievalArtCache.shared
    private var world = SKNode()
    private var terrainNode = SKNode()
    private var buildingNode = SKNode()
    private var unitNode = SKNode()
    private var fxNode = SKNode()
    private var cameraNode = SKCameraNode()
    private var dragStart: CGPoint?
    private var mapSeed: UInt64?
    private var buildingSignature = ""
    private var waterSprites: [SKSpriteNode] = []
    private var lastWaterFrame = -1
    private var vignette: SKSpriteNode?

    override func didMove(to view: SKView) {
        backgroundColor = MedievalPalette.void
        art.preload()
        addChild(world)
        world.addChild(terrainNode)
        world.addChild(buildingNode)
        world.addChild(fxNode)
        world.addChild(unitNode)
        camera = cameraNode
        addChild(cameraNode)
        cameraNode.position = CGPoint(x: 50 * tileSize, y: 40 * tileSize)
        cameraNode.setScale(1.45)
        attachVignette()
        rebuildTerrainIfNeeded(force: true)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        attachVignette()
    }

    override func update(_ currentTime: TimeInterval) {
        rebuildTerrainIfNeeded(force: false)
        refreshBattle(time: currentTime)
        animateWater(time: currentTime)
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

    private func attachVignette() {
        vignette?.removeFromParent()
        let node = SKSpriteNode(texture: art.texture("fx_vignette"))
        node.size = CGSize(width: size.width * 1.15, height: size.height * 1.15)
        node.zPosition = 80
        cameraNode.addChild(node)
        vignette = node
    }

    private func rebuildTerrainIfNeeded(force: Bool) {
        guard let battle = sessionProvider?()?.engine.battle else { return }
        if !force, mapSeed == battle.map.seed { return }
        mapSeed = battle.map.seed
        terrainNode.removeAllChildren()
        waterSprites.removeAll()
        let map = battle.map
        for y in 0..<map.size {
            for x in 0..<map.size {
                let point = GridPoint(x, y)
                let sprite = SKSpriteNode(texture: terrainTexture(map: map, at: point))
                sprite.size = CGSize(width: tileSize, height: tileSize)
                sprite.position = CGPoint(x: CGFloat(x) * tileSize + tileSize / 2, y: CGFloat(y) * tileSize + tileSize / 2)
                terrainNode.addChild(sprite)
                if map.terrain(at: point) == .water {
                    waterSprites.append(sprite)
                    let mask = landMask(map: map, at: point)
                    if mask != 0 {
                        let shore = SKSpriteNode(texture: art.texture("shore_\(mask)"))
                        shore.size = sprite.size
                        shore.position = sprite.position
                        shore.zPosition = 0.3
                        terrainNode.addChild(shore)
                    }
                }
                if map.hasTree(at: point) {
                    let tree = SKSpriteNode(texture: art.texture("tree_pine_\(abs(x * 13 + y) % 4)"))
                    tree.size = CGSize(width: tileSize * 1.05, height: tileSize * 1.25)
                    tree.position = CGPoint(x: sprite.position.x, y: sprite.position.y + 3)
                    tree.zPosition = 1
                    terrainNode.addChild(tree)
                }
            }
        }
        let zone = SKSpriteNode(color: UIColor(red: 0.18, green: 0.22, blue: 0.16, alpha: 0.18), size: CGSize(width: CGFloat(map.size) * tileSize, height: CGFloat(battle.deployZoneMinY) * tileSize))
        zone.anchorPoint = .zero
        zone.zPosition = 0.8
        terrainNode.addChild(zone)
    }

    private func refreshBattle(time: TimeInterval) {
        guard let battle = sessionProvider?()?.engine.battle else { return }
        let signature = battle.buildings.map { "\($0.id):\($0.hp)" }.joined(separator: "|")
        if signature != buildingSignature {
            buildingSignature = signature
            buildingNode.removeAllChildren()
            fxNode.removeAllChildren()
            for building in battle.buildings where building.hp > 0 {
                let widthTiles = (building.tiles.map(\.x).max() ?? building.origin.x) - building.origin.x + 1
                let heightTiles = (building.tiles.map(\.y).max() ?? building.origin.y) - building.origin.y + 1
                let sprite: SKSpriteNode
                if building.kind == .wall {
                    sprite = SKSpriteNode(texture: art.texture("wall_15"))
                } else if building.kind == .gate {
                    sprite = SKSpriteNode(texture: art.texture(widthTiles >= heightTiles ? "bld_gate_h" : "bld_gate_v"))
                } else {
                    sprite = SKSpriteNode(texture: art.texture("bld_\(building.kind.rawValue)_r\(building.rotation % 4)"))
                }
                sprite.size = CGSize(width: CGFloat(widthTiles) * tileSize + 6, height: CGFloat(heightTiles) * tileSize + 6)
                sprite.position = CGPoint(
                    x: CGFloat(building.origin.x) * tileSize + CGFloat(widthTiles) * tileSize / 2,
                    y: CGFloat(building.origin.y) * tileSize + CGFloat(heightTiles) * tileSize / 2
                )
                sprite.zPosition = 2
                let damage = 1 - CGFloat(building.hp) / CGFloat(max(1, building.maxHP))
                sprite.color = UIColor(red: 0.25, green: 0.08, blue: 0.06, alpha: 1)
                sprite.colorBlendFactor = min(0.55, damage * 0.7)
                buildingNode.addChild(sprite)

                if damage > 0.25 {
                    let fire = SKSpriteNode(texture: art.texture("fx_fire_\(Int(time * 8) % 4)"))
                    fire.size = CGSize(width: 18, height: 18)
                    fire.position = sprite.position
                    fire.zPosition = 3
                    fxNode.addChild(fire)
                    let smoke = SKSpriteNode(texture: art.texture("fx_smoke_\(Int(time * 4) % 4)"))
                    smoke.size = CGSize(width: 20, height: 24)
                    smoke.position = CGPoint(x: sprite.position.x + 4, y: sprite.position.y + 10)
                    smoke.zPosition = 3.1
                    smoke.alpha = 0.75
                    fxNode.addChild(smoke)
                }
            }

            if battle.civiliansHidden, let castle = battle.buildings.first(where: { $0.kind == .castle }) {
                let hide = SKLabelNode(text: "Cywile w zamku")
                hide.fontSize = 9
                hide.fontName = "AvenirNext-DemiBold"
                hide.fontColor = MedievalPalette.parchment
                hide.position = CGPoint(x: CGFloat(castle.origin.x + 3) * tileSize, y: CGFloat(castle.origin.y + 3) * tileSize)
                hide.zPosition = 3.4
                buildingNode.addChild(hide)
            }
        }

        unitNode.removeAllChildren()
        let frame = Int(time * 7) % 4
        for unit in battle.units where unit.hp > 0 {
            let suffix = unit.isAttacker ? "" : "_enemy"
            let sprite = SKSpriteNode(texture: art.texture("unit_\(unit.kind.rawValue)\(suffix)_\(frame)"))
            sprite.size = CGSize(width: 16, height: 19)
            sprite.position = CGPoint(x: CGFloat(unit.x) * tileSize, y: CGFloat(unit.y) * tileSize)
            sprite.zPosition = 4
            if unit.selected {
                let ring = SKSpriteNode(texture: art.texture("fx_select"))
                ring.size = CGSize(width: 22, height: 22)
                ring.zPosition = -1
                sprite.addChild(ring)
            }
            unitNode.addChild(sprite)

            if unit.kind == .archer, unit.attackCooldown > 0.6 {
                let arrow = SKSpriteNode(texture: art.texture("fx_arrow"))
                arrow.size = CGSize(width: 12, height: 4)
                arrow.position = CGPoint(x: sprite.position.x + 8, y: sprite.position.y + 6)
                arrow.zPosition = 4.2
                unitNode.addChild(arrow)
            }
            if unit.attackCooldown > 0.75 {
                let spark = SKSpriteNode(texture: art.texture("fx_spark"))
                spark.size = CGSize(width: 12, height: 12)
                spark.position = CGPoint(x: sprite.position.x + 6, y: sprite.position.y + 8)
                spark.zPosition = 4.3
                unitNode.addChild(spark)
            }
        }
    }

    private func animateWater(time: TimeInterval) {
        let frame = Int(time * 3) % 4
        guard frame != lastWaterFrame else { return }
        lastWaterFrame = frame
        let texture = art.texture("water_\(frame)")
        for sprite in waterSprites {
            sprite.texture = texture
        }
    }

    private func terrainTexture(map: GameMap, at point: GridPoint) -> SKTexture {
        let h = abs(point.x &* 73856093 ^ point.y &* 19349663)
        switch map.terrain(at: point) {
        case .plains: return art.texture("grass_\(h % 8)")
        case .forest: return art.texture("forest_\(h % 4)")
        case .mountains: return art.texture("mountain_\(mask(map: map, at: point) { $0 == .mountains || $0 == .coal || $0 == .iron || $0 == .gold })")
        case .water: return art.texture("water_0")
        case .coal: return art.texture("coal_\(h % 3)")
        case .iron: return art.texture("iron_\(h % 3)")
        case .gold: return art.texture("gold_\(h % 3)")
        }
    }

    private func landMask(map: GameMap, at point: GridPoint) -> Int {
        mask(map: map, at: point) { $0 != .water }
    }

    private func mask(map: GameMap, at point: GridPoint, matches: (Terrain) -> Bool) -> Int {
        var value = 0
        let dirs = [GridPoint(point.x, point.y + 1), GridPoint(point.x + 1, point.y), GridPoint(point.x, point.y - 1), GridPoint(point.x - 1, point.y)]
        for (bit, neighbor) in dirs.enumerated() {
            if !map.inBounds(neighbor) || matches(map.terrain(at: neighbor)) {
                value |= 1 << bit
            }
        }
        return value
    }
}
