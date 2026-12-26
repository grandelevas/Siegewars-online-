import SpriteKit
import SiegeWarsCore
import UIKit

final class BattleScene: SKScene {
    var sessionProvider: (() -> GameSession?)?
    private let tileW = IsoLayout.battleTileWidth
    private let tileH = IsoLayout.battleTileHeight
    private let art = MedievalArtCache.shared
    private var world = SKNode()
    private var terrainNode = SKNode()
    private var propNode = SKNode()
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
        world.addChild(propNode)
        world.addChild(fxNode)
        camera = cameraNode
        addChild(cameraNode)
        cameraNode.position = IsoLayout.gridToIso(x: 50, y: 40, tileWidth: tileW, tileHeight: tileH)
        cameraNode.setScale(1.25)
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
        if let battle = sessionProvider?()?.engine.battle {
            IsoLayout.clampCamera(cameraNode, mapSize: battle.map.size, tileWidth: tileW, tileHeight: tileH, viewSize: size)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        dragStart = touches.first?.location(in: world)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let session = sessionProvider?(), let battle = session.engine.battle, let touch = touches.first else { return }
        let location = touch.location(in: world)
        let point = IsoLayout.tile(at: location, tileWidth: tileW, tileHeight: tileH)
        if let start = dragStart {
            let end = location
            if hypot(end.x - start.x, end.y - start.y) > 18 {
                let minX = min(start.x, end.x)
                let maxX = max(start.x, end.x)
                let minY = min(start.y, end.y)
                let maxY = max(start.y, end.y)
                let ids = battle.units.filter { unit in
                    guard unit.isAttacker, unit.hp > 0 else { return false }
                    let iso = IsoLayout.gridToIso(x: CGFloat(unit.x), y: CGFloat(unit.y), tileWidth: tileW, tileHeight: tileH)
                    return iso.x >= minX && iso.x <= maxX && iso.y >= minY && iso.y <= maxY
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
        node.alpha = 0.55
        cameraNode.addChild(node)
        vignette = node
    }

    private func rebuildTerrainIfNeeded(force: Bool) {
        guard let battle = sessionProvider?()?.engine.battle else { return }
        if !force, mapSeed == battle.map.seed { return }
        mapSeed = battle.map.seed
        terrainNode.removeAllChildren()
        propNode.children.filter { $0.name == "worldProp" }.forEach { $0.removeFromParent() }
        waterSprites.removeAll()
        let map = battle.map
        for y in 0..<map.size {
            for x in 0..<map.size {
                let point = GridPoint(x, y)
                let sprite = SKSpriteNode(texture: terrainTexture(map: map, at: point))
                sprite.size = IsoLayout.diamondSize(tileWidth: tileW, tileHeight: tileH)
                sprite.position = IsoLayout.tileCenter(point, tileWidth: tileW, tileHeight: tileH)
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
                    let name = "tree_pine_\(abs(x * 13 + y) % 4)"
                    let tree = SKSpriteNode(texture: art.texture(name))
                    tree.anchorPoint = art.anchor(name)
                    tree.size = CGSize(width: tileW * 1.05, height: tileW * 1.05 * aspect(name))
                    tree.position = sprite.position
                    tree.zPosition = IsoLayout.depth(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5, layer: 0.3)
                    tree.name = "worldProp"
                    propNode.addChild(tree)
                } else if map.terrain(at: point) == .mountains {
                    addRock(name: "prop_mountain", at: point, position: sprite.position)
                } else if map.terrain(at: point) == .gold {
                    addRock(name: "prop_gold", at: point, position: sprite.position)
                } else if map.terrain(at: point) == .iron {
                    addRock(name: "prop_iron", at: point, position: sprite.position)
                } else if map.terrain(at: point) == .coal {
                    addRock(name: "prop_coal", at: point, position: sprite.position)
                }
            }
        }
        for y in battle.deployZoneMinY..<map.size {
            for x in 0..<map.size where map.terrain(at: GridPoint(x, y)) != .water {
                let zone = SKSpriteNode(texture: art.texture("iso_select_ok"))
                zone.size = IsoLayout.diamondSize(tileWidth: tileW, tileHeight: tileH)
                zone.position = IsoLayout.tileCenter(GridPoint(x, y), tileWidth: tileW, tileHeight: tileH)
                zone.alpha = 0.28
                zone.zPosition = 0.8
                terrainNode.addChild(zone)
            }
        }
    }

    private func refreshBattle(time: TimeInterval) {
        guard let battle = sessionProvider?()?.engine.battle else { return }
        let signature = battle.buildings.map { "\($0.id):\($0.hp)" }.joined(separator: "|")
        if signature != buildingSignature {
            buildingSignature = signature
            propNode.children.filter { $0.name == "building" }.forEach { $0.removeFromParent() }
            fxNode.removeAllChildren()
            for building in battle.buildings where building.hp > 0 {
                let widthTiles = (building.tiles.map(\.x).max() ?? building.origin.x) - building.origin.x + 1
                let heightTiles = (building.tiles.map(\.y).max() ?? building.origin.y) - building.origin.y + 1
                let footprint = GridSize(widthTiles, heightTiles)
                let sprite: SKSpriteNode
                if building.kind == .wall {
                    sprite = SKSpriteNode(texture: art.texture("wall_15"))
                    sprite.anchorPoint = art.anchor("wall_15")
                } else if building.kind == .gate {
                    let name = widthTiles >= heightTiles ? "bld_gate_h" : "bld_gate_v"
                    sprite = SKSpriteNode(texture: art.texture(name))
                    sprite.anchorPoint = art.anchor(name)
                } else {
                    let name = "bld_\(building.kind.rawValue)_r\(building.rotation % 4)"
                    sprite = SKSpriteNode(texture: art.texture(name))
                    sprite.anchorPoint = art.anchor(name)
                }
                sprite.size = IsoLayout.buildingSpriteSize(footprint: footprint, texture: sprite.texture ?? art.texture("bld_castle_r0"), tileWidth: tileW)
                sprite.position = IsoLayout.footprintCenter(origin: building.origin, size: footprint, tileWidth: tileW, tileHeight: tileH)
                sprite.zPosition = IsoLayout.depth(
                    x: CGFloat(building.origin.x) + CGFloat(widthTiles),
                    y: CGFloat(building.origin.y) + CGFloat(heightTiles),
                    layer: 0.35
                )
                sprite.name = "building"
                let damage = 1 - CGFloat(building.hp) / CGFloat(max(1, building.maxHP))
                sprite.color = UIColor(red: 0.25, green: 0.08, blue: 0.06, alpha: 1)
                sprite.colorBlendFactor = min(0.55, damage * 0.7)
                propNode.addChild(sprite)

                if damage > 0.25 {
                    let fire = SKSpriteNode(texture: art.texture("fx_fire_\(Int(time * 8) % 4)"))
                    fire.size = CGSize(width: 18, height: 18)
                    fire.position = CGPoint(x: sprite.position.x, y: sprite.position.y + tileH)
                    fire.zPosition = sprite.zPosition + 0.4
                    fxNode.addChild(fire)
                    let smoke = SKSpriteNode(texture: art.texture("fx_smoke_\(Int(time * 4) % 4)"))
                    smoke.size = CGSize(width: 20, height: 24)
                    smoke.position = CGPoint(x: sprite.position.x + 4, y: sprite.position.y + tileH * 1.6)
                    smoke.zPosition = sprite.zPosition + 0.5
                    smoke.alpha = 0.75
                    fxNode.addChild(smoke)
                }
            }

            if battle.civiliansHidden, let castle = battle.buildings.first(where: { $0.kind == .castle }) {
                let hide = SKLabelNode(text: "Cywile w zamku")
                hide.fontSize = 11
                hide.fontName = "AvenirNext-DemiBold"
                hide.fontColor = MedievalPalette.parchment
                hide.position = IsoLayout.footprintCenter(
                    origin: castle.origin,
                    size: GridSize(6, 6),
                    tileWidth: tileW,
                    tileHeight: tileH
                )
                hide.zPosition = 40
                fxNode.addChild(hide)
            }
        }

        propNode.children.filter { $0.name == "battleUnit" }.forEach { $0.removeFromParent() }
        let frame = Int(time * 7) % 4
        for unit in battle.units where unit.hp > 0 {
            let suffix = unit.isAttacker ? "" : "_enemy"
            let name = "unit_\(unit.kind.rawValue)\(suffix)_\(frame)"
            let sprite = SKSpriteNode(texture: art.texture(name))
            sprite.anchorPoint = art.anchor(name)
            sprite.size = CGSize(width: 24, height: 30)
            sprite.position = IsoLayout.gridToIso(x: CGFloat(unit.x), y: CGFloat(unit.y), tileWidth: tileW, tileHeight: tileH)
            sprite.zPosition = IsoLayout.depth(x: CGFloat(unit.x), y: CGFloat(unit.y), layer: 0.55)
            sprite.name = "battleUnit"
            if unit.selected {
                let ring = SKSpriteNode(texture: art.texture("iso_select_ring"))
                ring.size = IsoLayout.diamondSize(tileWidth: tileW, tileHeight: tileH)
                ring.zPosition = -1
                sprite.addChild(ring)
            }
            propNode.addChild(sprite)

            if unit.kind == .archer, unit.attackCooldown > 0.6 {
                let arrow = SKSpriteNode(texture: art.texture("fx_arrow"))
                arrow.size = CGSize(width: 12, height: 4)
                arrow.position = CGPoint(x: sprite.position.x + 8, y: sprite.position.y + 10)
                arrow.zPosition = sprite.zPosition + 0.2
                arrow.name = "battleUnit"
                propNode.addChild(arrow)
            }
            if unit.attackCooldown > 0.75 {
                let spark = SKSpriteNode(texture: art.texture("fx_spark"))
                spark.size = CGSize(width: 12, height: 12)
                spark.position = CGPoint(x: sprite.position.x + 6, y: sprite.position.y + 12)
                spark.zPosition = sprite.zPosition + 0.3
                spark.name = "battleUnit"
                propNode.addChild(spark)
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

    private func addRock(name: String, at point: GridPoint, position: CGPoint) {
        let rock = SKSpriteNode(texture: art.texture(name))
        rock.anchorPoint = art.anchor(name)
        rock.size = CGSize(width: tileW * 1.3, height: tileW * 1.3 * aspect(name))
        rock.position = position
        rock.zPosition = IsoLayout.depth(x: CGFloat(point.x) + 0.5, y: CGFloat(point.y) + 0.5, layer: 0.25)
        rock.name = "worldProp"
        propNode.addChild(rock)
    }

    private func terrainTexture(map: GameMap, at point: GridPoint) -> SKTexture {
        let h = abs(point.x &* 73856093 ^ point.y &* 19349663)
        switch map.terrain(at: point) {
        case .plains: return art.texture("grass_0")
        case .forest: return art.texture("forest_0")
        case .mountains: return art.texture("mountain_\(h % 16)")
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

    private func aspect(_ name: String) -> CGFloat {
        let size = art.texture(name).size()
        return size.height / max(size.width, 1)
    }
}
