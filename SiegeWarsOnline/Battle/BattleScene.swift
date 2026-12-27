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
    private var vignette: SKSpriteNode?
    private var cameraGesturing = false
    private var cameraGestureCount = 0
    private var suppressBattleAction = false
    private var inertiaVelocity = CGPoint.zero
    private var lastUpdateTime: TimeInterval = 0
    private let terrainPainter = TerrainPainter()
    private var unitSprites: [Int: SKNode] = [:]
    private var treeSprites: [Int: SKSpriteNode] = [:]
    private var unitGround: [(x: CGFloat, y: CGFloat)] = []
    private let animator = ActorAnimator()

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
        cameraNode.setScale(IsoLayout.defaultBattleCameraScale)
        attachVignette()
        rebuildTerrainIfNeeded(force: true)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        attachVignette()
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdateTime > 0 ? min(1.0 / 20.0, currentTime - lastUpdateTime) : 1.0 / 60.0
        lastUpdateTime = currentTime
        animator.beginFrame(currentTime)
        rebuildTerrainIfNeeded(force: false)
        refreshBattle(time: currentTime)
        fadeCanopiesForUnits()
        if let battle = sessionProvider?()?.engine.battle {
            tickInertia(dt: dt, mapSize: battle.map.size)
            terrainPainter.updateVisible(camera: cameraNode.position, viewSize: size, cameraScale: cameraNode.xScale)
            terrainPainter.tick(time: currentTime)
            IsoLayout.clampCamera(cameraNode, mapSize: battle.map.size, tileWidth: tileW, tileHeight: tileH, viewSize: size)
        }
    }

    func beginCameraGesture() {
        cameraGestureCount += 1
        cameraGesturing = true
        suppressBattleAction = true
        inertiaVelocity = .zero
        dragStart = nil
    }

    func panByViewDelta(_ translation: CGPoint) {
        let delta = CameraMath.cameraDelta(
            fromViewTranslation: Double(translation.x),
            ty: Double(translation.y),
            cameraScale: Double(cameraNode.xScale)
        )
        cameraNode.position.x += CGFloat(delta.x)
        cameraNode.position.y += CGFloat(delta.y)
        clampCameraNow()
    }

    func zoom(by pinchScale: CGFloat, focusInView: CGPoint, viewSize: CGSize) {
        guard pinchScale.isFinite, pinchScale > 0.01 else { return }
        let oldScale = cameraNode.xScale
        let next = CGFloat(
            CameraMath.zoomScale(
                current: Double(oldScale),
                pinchScale: Double(pinchScale),
                min: Double(IsoLayout.minBattleCameraScale),
                max: Double(IsoLayout.maxBattleCameraScale)
            )
        )
        let focusOffsetX = focusInView.x - viewSize.width * 0.5
        let focusOffsetY = viewSize.height * 0.5 - focusInView.y
        let moved = CameraMath.cameraPositionAfterZoom(
            cameraX: Double(cameraNode.position.x),
            cameraY: Double(cameraNode.position.y),
            oldScale: Double(oldScale),
            newScale: Double(next),
            focusOffsetX: Double(focusOffsetX),
            focusOffsetY: Double(focusOffsetY)
        )
        cameraNode.position = CGPoint(x: moved.x, y: moved.y)
        cameraNode.setScale(next)
        updateVignetteSize()
        clampCameraNow()
    }

    func endCameraGesture(viewVelocity: CGPoint) {
        cameraGestureCount = max(0, cameraGestureCount - 1)
        guard cameraGestureCount == 0 else { return }
        cameraGesturing = false
        let delta = CameraMath.cameraDelta(
            fromViewTranslation: Double(viewVelocity.x),
            ty: Double(viewVelocity.y),
            cameraScale: Double(cameraNode.xScale)
        )
        inertiaVelocity = CGPoint(x: delta.x, y: delta.y)
        if hypot(inertiaVelocity.x, inertiaVelocity.y) < 40 {
            inertiaVelocity = .zero
        }
        clampCameraNow()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        inertiaVelocity = .zero
        dragStart = touches.first?.location(in: world)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if cameraGesturing || suppressBattleAction {
            suppressBattleAction = false
            dragStart = nil
            return
        }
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
                    let iso = IsoLayout.gridToIso(x: CGFloat(unit.x) + 0.5, y: CGFloat(unit.y) + 0.5, tileWidth: tileW, tileHeight: tileH)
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

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        suppressBattleAction = false
        dragStart = nil
    }

    private func attachVignette() {
        vignette?.removeFromParent()
        let node = SKSpriteNode(texture: art.texture("fx_vignette"))
        node.zPosition = 80
        node.alpha = 0.55
        cameraNode.addChild(node)
        vignette = node
        updateVignetteSize()
    }

    private func updateVignetteSize() {
        let scale = max(cameraNode.xScale, 0.0001)
        vignette?.size = CGSize(width: size.width * scale * 1.15, height: size.height * scale * 1.15)
    }

    private func tickInertia(dt: TimeInterval, mapSize: Int) {
        guard !cameraGesturing else { return }
        let speed = hypot(inertiaVelocity.x, inertiaVelocity.y)
        guard speed > 12 else {
            inertiaVelocity = .zero
            return
        }
        cameraNode.position.x += inertiaVelocity.x * CGFloat(dt)
        cameraNode.position.y += inertiaVelocity.y * CGFloat(dt)
        let decay = CGFloat(pow(0.08, dt))
        inertiaVelocity.x *= decay
        inertiaVelocity.y *= decay
        IsoLayout.clampCamera(cameraNode, mapSize: mapSize, tileWidth: tileW, tileHeight: tileH, viewSize: size)
    }

    private func clampCameraNow() {
        guard let battle = sessionProvider?()?.engine.battle else { return }
        IsoLayout.clampCamera(
            cameraNode,
            mapSize: battle.map.size,
            tileWidth: tileW,
            tileHeight: tileH,
            viewSize: size
        )
    }

    private func rebuildTerrainIfNeeded(force: Bool) {
        guard let battle = sessionProvider?()?.engine.battle else { return }
        if !force, mapSeed == battle.map.seed { return }
        mapSeed = battle.map.seed
        terrainNode.removeAllChildren()
        propNode.children.filter { $0.name == "worldProp" }.forEach { $0.removeFromParent() }
        treeSprites.removeAll()
        animator.reset()
        let map = battle.map
        terrainPainter.rebuild(map: map, buildings: battle.buildings, tileWidth: tileW, tileHeight: tileH)
        terrainNode.addChild(terrainPainter.node)
        terrainPainter.updateVisible(camera: cameraNode.position, viewSize: size, cameraScale: cameraNode.xScale)
        for massif in MountainRange.massifs(on: map) where !MountainRange.coversTrail(map: map, massif: massif) {
            let name = massif.peak ? "mountain_massif_peak" : "mountain_massif_ridge"
            let mountain = SKSpriteNode(texture: art.texture(name))
            mountain.anchorPoint = art.anchor(name)
            let width = tileW * massif.widthTiles
            mountain.size = CGSize(width: width, height: width * aspect(name))
            mountain.position = IsoLayout.gridToIso(x: massif.x, y: massif.y, tileWidth: tileW, tileHeight: tileH)
            mountain.zPosition = IsoLayout.depth(x: massif.x, y: massif.y, layer: 0.18)
            mountain.name = "worldProp"
            propNode.addChild(mountain)
        }
        for y in 0..<map.size {
            for x in 0..<map.size {
                let point = GridPoint(x, y)
                let position = IsoLayout.tileCenter(point, tileWidth: tileW, tileHeight: tileH)
                if map.terrain(at: point) == .stone {
                    addRock(name: "prop_stone", at: point, position: position)
                } else if map.terrain(at: point) == .gold {
                    addRock(name: "prop_gold", at: point, position: position)
                } else if map.terrain(at: point) == .iron {
                    addRock(name: "prop_iron", at: point, position: position)
                } else if map.terrain(at: point) == .coal {
                    addRock(name: "prop_coal", at: point, position: position)
                }
            }
        }
        for tree in map.treeEntities {
            let name: String
            if tree.stage == .stump {
                name = "tree_stump"
            } else if tree.species == .oak {
                name = "tree_oak_lush"
            } else if tree.species == .spruce {
                name = "tree_spruce_slender"
            } else {
                name = tree.id % 2 == 0 ? "tree_pine_tall" : "tree_pine_mossy"
            }
            let sprite = SKSpriteNode(texture: art.texture(name))
            sprite.anchorPoint = art.anchor(name)
            sprite.size = CGSize(width: tileW * 1.35, height: tileW * 1.35 * aspect(name))
            sprite.position = IsoLayout.gridToIso(x: CGFloat(tree.x), y: CGFloat(tree.y), tileWidth: tileW, tileHeight: tileH)
            sprite.zPosition = IsoLayout.depth(x: CGFloat(tree.x), y: CGFloat(tree.y), layer: 0.3)
            sprite.name = "worldProp"
            propNode.addChild(sprite)
            treeSprites[tree.id] = sprite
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

        fxNode.children.filter { $0.name == "battleFX" }.forEach { $0.removeFromParent() }
        var seen = Set<Int>()
        unitGround.removeAll(keepingCapacity: true)
        for unit in battle.units where unit.hp > 0 {
            seen.insert(unit.id)
            let suffix = unit.isAttacker ? "" : "_enemy"
            let gx = CGFloat(unit.x) + 0.5
            let gy = CGFloat(unit.y) + 0.5
            unitGround.append((gx, gy))
            let sprite = unitSprites[unit.id] ?? makeBattleUnitSprite(id: unit.id)
            let iso = IsoLayout.gridToIso(x: gx, y: gy, tileWidth: tileW, tileHeight: tileH)
            let walking = unit.destX != nil || unit.destY != nil
            let agent = VisualAgent(
                id: unit.id,
                x: unit.x,
                y: unit.y,
                kind: .soldier,
                selected: unit.selected,
                facing: unit.facing,
                moving: walking,
                action: walking ? .walk : .idle
            )
            _ = animator.apply(
                node: sprite,
                id: unit.id,
                target: iso,
                gridX: gx,
                gridY: gy,
                time: time,
                agent: agent,
                tileHeight: tileH
            )
            let name = "unit_\(unit.kind.rawValue)\(suffix)_base"
            let size = CGSize(width: 44, height: 44 * aspect(name))
            if CharacterRig.needsRebuild(sprite, textureName: name, size: size) {
                sprite.childNode(withName: "rig")?.removeFromParent()
                sprite.addChild(CharacterRig.make(textureName: name, size: size))
            }
            if unit.kind != .archer, unit.attackCooldown > 0.55 {
                sprite.position.x += 4
            }

            if unit.kind == .archer, unit.attackCooldown > 0.45, let targetID = unit.targetUnitID,
               let target = battle.units.first(where: { $0.id == targetID }) {
                let arrow = SKSpriteNode(texture: art.texture("fx_arrow"))
                arrow.size = CGSize(width: 16, height: 5)
                let t = CGFloat(min(1, max(0, (0.8 - unit.attackCooldown) / 0.35)))
                let dest = IsoLayout.gridToIso(x: CGFloat(target.x) + 0.5, y: CGFloat(target.y) + 0.5, tileWidth: tileW, tileHeight: tileH)
                arrow.position = CGPoint(x: iso.x + (dest.x - iso.x) * t, y: iso.y + 10 + (dest.y - iso.y) * t)
                arrow.zRotation = atan2(dest.y - iso.y, dest.x - iso.x)
                arrow.zPosition = sprite.zPosition + 0.2
                arrow.name = "battleFX"
                fxNode.addChild(arrow)
            }
            if unit.attackCooldown > 0.7 {
                let spark = SKSpriteNode(texture: art.texture("fx_spark"))
                spark.size = CGSize(width: 14, height: 14)
                spark.position = CGPoint(x: sprite.position.x + 6, y: sprite.position.y + 12)
                spark.zPosition = sprite.zPosition + 0.3
                spark.name = "battleFX"
                if unit.lastAmbush || unit.lastAspect != .front {
                    spark.color = unit.lastAmbush || unit.lastAspect == .rear ? MedievalPalette.crimson : MedievalPalette.gold
                    spark.colorBlendFactor = 0.7
                    let text = unit.lastAmbush ? "Zasadzka!" : (unit.lastAspect == .rear ? "Tył!" : "Flanka!")
                    let label = SKLabelNode(text: text)
                    label.fontSize = 10
                    label.fontName = "AvenirNext-Bold"
                    label.fontColor = MedievalPalette.gold
                    label.position = CGPoint(x: sprite.position.x, y: sprite.position.y + 22)
                    label.zPosition = sprite.zPosition + 0.4
                    label.name = "battleFX"
                    fxNode.addChild(label)
                }
                fxNode.addChild(spark)
            }
        }
        animator.forgetMissing(seen)
        for (id, sprite) in unitSprites where !seen.contains(id) {
            sprite.removeFromParent()
            unitSprites.removeValue(forKey: id)
        }
    }

    private func makeBattleUnitSprite(id: Int) -> SKNode {
        let sprite = SKNode()
        sprite.name = "battleUnit"
        propNode.addChild(sprite)
        unitSprites[id] = sprite
        return sprite
    }

    private func fadeCanopiesForUnits() {
        guard let battle = sessionProvider?()?.engine.battle else { return }
        for (id, tree) in treeSprites {
            guard let entity = battle.map.treeEntities.first(where: { $0.id == id }),
                  entity.stage == .mature || entity.stage == .growing else {
                tree.alpha = 1
                continue
            }
            let treeDepth = CGFloat(entity.x + entity.y)
            let covered = unitGround.contains { unit in
                let near = hypot(unit.x - CGFloat(entity.x), unit.y - CGFloat(entity.y)) < 1.15
                let behind = (unit.x + unit.y) < treeDepth - 0.05
                return near && behind
            }
            let target: CGFloat = covered ? 0.46 : 1
            tree.alpha += (target - tree.alpha) * 0.28
        }
    }

    private func addRock(name: String, at point: GridPoint, position: CGPoint) {
        let rock = SKSpriteNode(texture: art.texture(name))
        rock.anchorPoint = art.anchor(name)
        rock.size = CGSize(width: tileW * 1.15, height: tileW * 1.15 * aspect(name))
        rock.position = position
        rock.zPosition = IsoLayout.depth(x: CGFloat(point.x) + 0.5, y: CGFloat(point.y) + 0.5, layer: 0.25)
        rock.name = "worldProp"
        propNode.addChild(rock)
    }

    private func aspect(_ name: String) -> CGFloat {
        let size = art.texture(name).size()
        return size.height / max(size.width, 1)
    }
}
