import SpriteKit
import SiegeWarsCore
import UIKit

final class CastleMapScene: SKScene {
    var sessionProvider: (() -> GameSession?)?
    private let tileW = IsoLayout.mapTileWidth
    private let tileH = IsoLayout.mapTileHeight
    private let art = MedievalArtCache.shared

    private let terrainNode = SKNode()
    private let pathNode = SKNode()
    private let shoreNode = SKNode()
    private let propNode = SKNode()
    private let overlayNode = SKNode()
    private var cameraNode = SKCameraNode()
    private var vignette: SKSpriteNode?

    private var lastPan: CGPoint?
    private var didPan = false
    private var draggingRelocation = false
    private var mapSeed: UInt64?
    private var treeSignature: [Bool] = []
    private var buildingSignature = ""
    private var pathSignature = ""
    private var waterSprites: [SKSpriteNode] = []
    private var unitSprites: [Int: SKSpriteNode] = [:]
    private var lastWaterFrame = -1

    override func didMove(to view: SKView) {
        backgroundColor = MedievalPalette.void
        anchorPoint = .zero
        art.preload()
        [terrainNode, pathNode, shoreNode, propNode, overlayNode].forEach(addChild)
        camera = cameraNode
        addChild(cameraNode)
        cameraNode.position = IsoLayout.gridToIso(x: 50, y: 50, tileWidth: tileW, tileHeight: tileH)
        cameraNode.setScale(1.15)
        attachVignette()
        rebuildWorld(force: true)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        attachVignette()
    }

    override func update(_ currentTime: TimeInterval) {
        guard let session = sessionProvider?() else { return }
        rebuildWorld(force: false)
        refreshBuildings(session)
        refreshUnits(session, time: currentTime)
        refreshOverlay(session)
        animateAtmosphere(time: currentTime)
        IsoLayout.clampCamera(cameraNode, mapSize: session.state.map.size, tileWidth: tileW, tileHeight: tileH, viewSize: size)
    }

    func zoom(by scale: CGFloat) {
        let next = min(3.2, max(0.55, cameraNode.xScale / scale))
        cameraNode.setScale(next)
        attachVignette()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        lastPan = touches.first?.location(in: self)
        didPan = false
        draggingRelocation = false
        guard let touch = touches.first, let session = sessionProvider?() else { return }
        if session.layoutEditMode, session.relocatingBuildingID != nil {
            let location = touch.location(in: terrainNode)
            let point = IsoLayout.tile(at: location, tileWidth: tileW, tileHeight: tileH)
            if let building = session.relocatingBuilding,
               building.tiles.contains(point) || previewContains(session, point: point) {
                draggingRelocation = true
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let last = lastPan else { return }
        let current = touch.location(in: self)
        let dx = current.x - last.x
        let dy = current.y - last.y
        if draggingRelocation {
            if hypot(dx, dy) > 2 {
                didPan = true
                let location = touch.location(in: terrainNode)
                let point = IsoLayout.tile(at: location, tileWidth: tileW, tileHeight: tileH)
                Task { @MainActor in
                    self.sessionProvider?()?.updatePreview(point)
                }
                lastPan = current
            }
            return
        }
        if hypot(dx, dy) > 6 {
            didPan = true
            cameraNode.position.x -= dx
            cameraNode.position.y -= dy
            lastPan = current
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let session = sessionProvider?() else { return }
        let location = touch.location(in: terrainNode)
        let point = IsoLayout.tile(at: location, tileWidth: tileW, tileHeight: tileH)
        if draggingRelocation {
            Task { @MainActor in
                session.updatePreview(point)
            }
            lastPan = nil
            draggingRelocation = false
            didPan = false
            return
        }
        if didPan {
            lastPan = nil
            didPan = false
            return
        }
        if session.placingKind != nil || session.state.phase == .mapSelect || session.layoutEditMode {
            Task { @MainActor in
                session.updatePreview(point)
            }
        }
        Task { @MainActor in
            session.tapTile(point)
        }
        lastPan = nil
        didPan = false
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        lastPan = nil
        didPan = false
        draggingRelocation = false
    }

    private func previewContains(_ session: GameSession, point: GridPoint) -> Bool {
        guard let origin = session.previewOrigin, let building = session.relocatingBuilding else { return false }
        let tiles = Placement.footprintTiles(kind: building.kind, origin: origin, rotation: session.relocatingRotation)
        return tiles.contains(point)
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

    private func rebuildWorld(force: Bool) {
        guard let session = sessionProvider?() else { return }
        let map = session.state.map
        if !force, mapSeed == map.seed, treeSignature == map.trees {
            refreshPaths(session)
            return
        }
        mapSeed = map.seed
        treeSignature = map.trees
        terrainNode.removeAllChildren()
        shoreNode.removeAllChildren()
        propNode.children.filter { $0.name == "worldProp" }.forEach { $0.removeFromParent() }
        waterSprites.removeAll()

        for y in 0..<map.size {
            for x in 0..<map.size {
                let point = GridPoint(x, y)
                let sprite = SKSpriteNode(texture: terrainTexture(map: map, at: point))
                sprite.size = IsoLayout.diamondSize(tileWidth: tileW, tileHeight: tileH)
                sprite.position = tileCenter(point)
                sprite.zPosition = 0
                terrainNode.addChild(sprite)
                if map.terrain(at: point) == .water {
                    waterSprites.append(sprite)
                    let mask = landMask(map: map, at: point)
                    if mask != 0 {
                        let shore = SKSpriteNode(texture: art.texture("shore_\(mask)"))
                        shore.size = sprite.size
                        shore.position = sprite.position
                        shore.zPosition = 0.4
                        shoreNode.addChild(shore)
                    }
                    if hash(point, salt: 23) % 4 == 0 {
                        let sparkle = SKSpriteNode(texture: art.texture("fx_sparkle"))
                        sparkle.size = CGSize(width: 8, height: 8)
                        sparkle.position = CGPoint(x: sprite.position.x + 4, y: sprite.position.y + 3)
                        sparkle.zPosition = 0.55
                        sparkle.run(.repeatForever(.sequence([
                            .fadeAlpha(to: 0.15, duration: 0.5),
                            .fadeAlpha(to: 0.95, duration: 0.5)
                        ])))
                        shoreNode.addChild(sparkle)
                    }
                }
                if map.hasTree(at: point) {
                    addTrees(at: point)
                } else if map.terrain(at: point) == .mountains {
                    addMountain(at: point, name: "prop_mountain")
                } else if map.terrain(at: point) == .gold {
                    addMountain(at: point, name: "prop_gold")
                } else if map.terrain(at: point) == .iron {
                    addMountain(at: point, name: "prop_iron")
                } else if map.terrain(at: point) == .coal {
                    addMountain(at: point, name: "prop_coal")
                } else if map.terrain(at: point) == .mountains || map.terrain(at: point).isOre,
                          hash(point, salt: 7) % 5 == 0 {
                    let rockName = "rock_\(hash(point, salt: 3) % 4)"
                    let rock = makeAnchoredSprite(rockName)
                    rock.size = CGSize(width: tileW * 0.7, height: tileW * 0.7 * aspect(rockName))
                    rock.position = tileCenter(point)
                    rock.zPosition = IsoLayout.depth(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5, layer: 0.2)
                    rock.name = "worldProp"
                    propNode.addChild(rock)
                }
            }
        }
        refreshPaths(session)
    }

    private func refreshPaths(_ session: GameSession) {
        let signature = session.state.buildings.map { "\($0.id):\($0.origin.x),\($0.origin.y),\($0.rotation)" }.joined(separator: "|")
        guard signature != pathSignature else { return }
        pathSignature = signature
        pathNode.removeAllChildren()
        var occupied = Set<GridPoint>()
        for building in session.state.buildings {
            for tile in building.tiles {
                occupied.insert(tile)
                for n in tile.neighbors8 where session.state.map.inBounds(n) {
                    occupied.insert(n)
                }
            }
        }
        for point in occupied where session.state.map.terrain(at: point) == .plains {
            let path = SKSpriteNode(texture: art.texture("path_\(hash(point, salt: 11) % 4)"))
            path.size = IsoLayout.diamondSize(tileWidth: tileW, tileHeight: tileH)
            path.position = tileCenter(point)
            path.zPosition = 0.6
            path.alpha = 0.94
            pathNode.addChild(path)
        }
    }

    private func refreshBuildings(_ session: GameSession) {
        let signature = session.state.buildings.map {
            "\($0.id):\($0.kind.rawValue):\($0.phase.rawValue):\($0.rotation):\($0.level):\(Int($0.progress * 20)):\($0.hp):\($0.origin.x),\($0.origin.y)"
        }.joined(separator: "|") + " sel:\(session.selectedBuildingID ?? -1) reloc:\(session.relocatingBuildingID ?? -1)"
        guard signature != buildingSignature else { return }
        buildingSignature = signature
        propNode.children.filter { $0.name == "building" || $0.name == "fx" }.forEach { $0.removeFromParent() }

        for building in session.state.buildings {
            if session.layoutEditMode, session.relocatingBuildingID == building.id {
                continue
            }
            let node = SKNode()
            node.name = "building"
            node.position = buildingCenter(building)
            let size = building.footprint
            node.zPosition = IsoLayout.depth(
                x: CGFloat(building.origin.x) + CGFloat(size.width),
                y: CGFloat(building.origin.y) + CGFloat(size.height),
                layer: 0.35
            )

            if building.phase == .constructing || building.phase == .upgrading || building.phase == .demolishing {
                let key = scaffoldKey(for: size)
                let scaffold = SKSpriteNode(texture: art.texture("scaffold_\(key)"))
                scaffold.size = CGSize(
                    width: CGFloat(IsoProjection.footprintDiamondWidth(width: size.width, height: size.height, tileWidth: Double(tileW))),
                    height: tileH * CGFloat(size.width + size.height) * 0.85
                )
                node.addChild(scaffold)
                addProgressBar(to: node, progress: building.progress, width: scaffold.size.width * 0.55)
            } else if building.kind == .wall {
                let mask = wallMask(session.state, at: building.origin)
                let wall = makeAnchoredSprite("wall_\(mask)")
                wall.size = IsoLayout.buildingSpriteSize(footprint: size, texture: wall.texture ?? art.texture("wall_0"), tileWidth: tileW)
                node.addChild(wall)
            } else if building.kind == .gate {
                let name = size.width >= size.height ? "bld_gate_h" : "bld_gate_v"
                let gate = makeAnchoredSprite(name)
                gate.size = IsoLayout.buildingSpriteSize(footprint: size, texture: gate.texture ?? art.texture(name), tileWidth: tileW)
                node.addChild(gate)
            } else {
                let name = "bld_\(building.kind.rawValue)_r\(building.rotation % 4)"
                let sprite = makeAnchoredSprite(name)
                sprite.size = IsoLayout.buildingSpriteSize(footprint: size, texture: sprite.texture ?? art.texture(name), tileWidth: tileW)
                node.addChild(sprite)
            }

            propNode.addChild(node)

            if building.phase == .active {
                addAtmosphere(for: building)
            }
        }
    }

    private func refreshUnits(_ session: GameSession, time: TimeInterval) {
        var seen = Set<Int>()
        let frame = Int(time * 6) % 4
        for agent in session.engine.visualAgents() {
            seen.insert(agent.id)
            let sprite = unitSprites[agent.id] ?? makeUnitSprite(id: agent.id)
            let textureName = unitTextureName(for: agent, frame: frame)
            sprite.texture = art.texture(textureName)
            sprite.anchorPoint = art.anchor(textureName)
            sprite.size = unitSize(for: agent)
            let bob = CGFloat((frame % 2) == 0 ? 0.4 : 0)
            let iso = IsoLayout.gridToIso(x: CGFloat(agent.x) + 0.5, y: CGFloat(agent.y) + 0.5, tileWidth: tileW, tileHeight: tileH)
            sprite.position = CGPoint(x: iso.x, y: iso.y + bob)
            sprite.zPosition = IsoLayout.depth(x: CGFloat(agent.x) + 0.5, y: CGFloat(agent.y) + 0.5, layer: 0.55)
            if agent.hasDonkey {
                let donkeyID = agent.id + 100_000
                seen.insert(donkeyID)
                let donkey = unitSprites[donkeyID] ?? makeUnitSprite(id: donkeyID)
                let donkeyName = "unit_donkey_\(frame)"
                donkey.texture = art.texture(donkeyName)
                donkey.anchorPoint = art.anchor(donkeyName)
                donkey.size = CGSize(width: 28, height: 24)
                donkey.position = CGPoint(x: sprite.position.x - 14, y: sprite.position.y - 4)
                donkey.zPosition = sprite.zPosition - 0.05
            }
        }

        if let castle = session.state.buildings.first(where: { $0.kind == .castle && $0.phase == .active }) {
            for (index, soldier) in session.state.soldiers.enumerated() {
                let sid = 50_000 + soldier.id
                seen.insert(sid)
                let sprite = unitSprites[sid] ?? makeUnitSprite(id: sid)
                let name = "unit_\(soldier.kind.rawValue)_\(frame)"
                sprite.texture = art.texture(name)
                sprite.anchorPoint = art.anchor(name)
                sprite.size = CGSize(width: 26, height: 32)
                if let defenseID = soldier.assignedDefenseBuildingID,
                   let defense = session.state.building(id: defenseID) {
                    sprite.position = buildingCenter(defense)
                    sprite.zPosition = IsoLayout.depth(
                        x: CGFloat(defense.origin.x) + 0.5,
                        y: CGFloat(defense.origin.y) + 0.5,
                        layer: 0.6
                    )
                } else {
                    let col = index % 6
                    let row = index / 6
                    let gx = CGFloat(castle.origin.x + 1 + col) + 0.5
                    let gy = CGFloat(castle.origin.y - 1 - row) + 0.5
                    sprite.position = IsoLayout.gridToIso(x: gx, y: gy, tileWidth: tileW, tileHeight: tileH)
                    sprite.zPosition = IsoLayout.depth(x: gx, y: gy, layer: 0.55)
                }
            }
        }

        for (id, sprite) in unitSprites where !seen.contains(id) {
            sprite.removeFromParent()
            unitSprites.removeValue(forKey: id)
        }
    }

    private func refreshOverlay(_ session: GameSession) {
        overlayNode.removeAllChildren()
        if session.layoutEditMode {
            if let selectedID = session.relocatingBuildingID ?? session.selectedBuildingID,
               let selected = session.state.building(id: selectedID) {
                addFootprintHighlights(origin: selected.origin, size: selected.footprint, valid: true, to: overlayNode, z: 15)
            }
            if let building = session.relocatingBuilding, let origin = session.previewOrigin {
                let size = Catalog.definition(for: building.kind).footprint.rotated(session.relocatingRotation)
                let valid = session.relocationPreviewIsValid
                addFootprintHighlights(origin: origin, size: size, valid: valid, to: overlayNode, z: 16)
                addPlacementGhost(
                    kind: building.kind,
                    origin: origin,
                    rotation: session.relocatingRotation,
                    size: size,
                    valid: valid
                )
            }
            return
        }

        if let selectedID = session.selectedBuildingID,
           let selected = session.state.building(id: selectedID) {
            addFootprintHighlights(origin: selected.origin, size: selected.footprint, valid: true, to: overlayNode, z: 15)
        }
        guard let origin = session.previewOrigin,
              let kind = session.placingKind ?? (session.state.phase == .mapSelect ? .castle : nil) else { return }
        let size = Catalog.definition(for: kind).footprint.rotated(session.placingRotation)
        let valid = Placement.validate(kind: kind, origin: origin, rotation: session.placingRotation, state: session.state) == nil
        addFootprintHighlights(origin: origin, size: size, valid: valid, to: overlayNode, z: 16)
        addPlacementGhost(kind: kind, origin: origin, rotation: session.placingRotation, size: size, valid: valid)
    }

    private func addPlacementGhost(kind: BuildingKind, origin: GridPoint, rotation: Int, size: GridSize, valid: Bool) {
        let ghost: SKSpriteNode
        if kind == .wall {
            ghost = makeAnchoredSprite("wall_0")
        } else if kind == .gate {
            ghost = makeAnchoredSprite(size.width >= size.height ? "bld_gate_h" : "bld_gate_v")
        } else {
            ghost = makeAnchoredSprite("bld_\(kind.rawValue)_r\(rotation % 4)")
        }
        ghost.size = IsoLayout.buildingSpriteSize(footprint: size, texture: ghost.texture ?? art.texture("bld_castle_r0"), tileWidth: tileW)
        ghost.position = IsoLayout.footprintCenter(origin: origin, size: size, tileWidth: tileW, tileHeight: tileH)
        ghost.alpha = 0.72
        ghost.color = valid ? MedievalPalette.moss : MedievalPalette.crimson
        ghost.colorBlendFactor = 0.4
        ghost.zPosition = 17
        overlayNode.addChild(ghost)
    }

    private func animateAtmosphere(time: TimeInterval) {
        let waterFrame = Int(time * 3) % 4
        if waterFrame != lastWaterFrame {
            lastWaterFrame = waterFrame
            let texture = art.texture("water_\(waterFrame)")
            for sprite in waterSprites {
                sprite.texture = texture
            }
        }
    }

    private func addAtmosphere(for building: Building) {
        let center = buildingCenter(building)
        let depth = IsoLayout.depth(
            x: CGFloat(building.origin.x) + CGFloat(building.footprint.width),
            y: CGFloat(building.origin.y) + CGFloat(building.footprint.height),
            layer: 0.8
        )
        switch building.kind {
        case .castle, .defenseTower:
            let ember = SKSpriteNode(texture: art.texture("fx_ember_0"))
            ember.size = CGSize(width: 10, height: 10)
            ember.position = CGPoint(x: center.x, y: center.y + tileH * 2.2)
            ember.zPosition = depth
            ember.name = "fx"
            ember.run(.repeatForever(.sequence([
                .fadeAlpha(to: 0.45, duration: 0.18),
                .fadeAlpha(to: 1.0, duration: 0.22)
            ])))
            propNode.addChild(ember)
        case .bakery, .ironSmelter, .goldSmelter, .weaponsmith, .armorer:
            let smoke = SKSpriteNode(texture: art.texture("fx_smoke_0"))
            smoke.size = CGSize(width: 16, height: 20)
            smoke.position = CGPoint(x: center.x + 8, y: center.y + tileH * 2.4)
            smoke.zPosition = depth
            smoke.name = "fx"
            smoke.alpha = 0.7
            smoke.run(.repeatForever(.group([
                .sequence([
                    .moveBy(x: 2, y: 10, duration: 1.6),
                    .moveBy(x: -2, y: -10, duration: 0)
                ]),
                .sequence([
                    .fadeAlpha(to: 0.15, duration: 1.6),
                    .fadeAlpha(to: 0.7, duration: 0)
                ])
            ])))
            propNode.addChild(smoke)
        default:
            break
        }
    }

    private func addTrees(at point: GridPoint) {
        let kinds = ["pine", "oak", "spruce"]
        let count = 1 + hash(point, salt: 5) % 2
        for i in 0..<count {
            let kind = kinds[hash(point, salt: 8 + i) % 3]
            let variant = hash(point, salt: 13 + i) % 4
            let name = "tree_\(kind)_\(variant)"
            let tree = makeAnchoredSprite(name)
            let scale: CGFloat = kind == "oak" ? 1.2 : 1.08
            tree.size = CGSize(width: tileW * scale, height: tileW * scale * aspect(name))
            let ox = CGFloat((hash(point, salt: 21 + i) % 7) - 3)
            let oy = CGFloat((hash(point, salt: 31 + i) % 5) - 2)
            let gx = CGFloat(point.x) + 0.5 + ox / tileW
            let gy = CGFloat(point.y) + 0.5 + oy / tileH
            tree.position = IsoLayout.gridToIso(x: gx, y: gy, tileWidth: tileW, tileHeight: tileH)
            tree.zPosition = IsoLayout.depth(x: gx, y: gy, layer: 0.3)
            tree.name = "worldProp"
            propNode.addChild(tree)
        }
    }

    private func addMountain(at point: GridPoint, name: String) {
        let mountain = makeAnchoredSprite(name)
        mountain.size = CGSize(width: tileW * 1.35, height: tileW * 1.35 * aspect(name))
        mountain.position = tileCenter(point)
        mountain.zPosition = IsoLayout.depth(x: CGFloat(point.x) + 0.5, y: CGFloat(point.y) + 0.5, layer: 0.25)
        mountain.name = "worldProp"
        propNode.addChild(mountain)
    }

    private func addFootprintHighlights(origin: GridPoint, size: GridSize, valid: Bool, to parent: SKNode, z: CGFloat) {
        let texture = art.texture(valid ? "iso_select_ok" : "iso_select_bad")
        for dy in 0..<size.height {
            for dx in 0..<size.width {
                let tile = GridPoint(origin.x + dx, origin.y + dy)
                let diamond = SKSpriteNode(texture: texture)
                diamond.size = IsoLayout.diamondSize(tileWidth: tileW, tileHeight: tileH)
                diamond.position = tileCenter(tile)
                diamond.zPosition = z
                parent.addChild(diamond)
            }
        }
    }

    private func addProgressBar(to node: SKNode, progress: Double, width: CGFloat) {
        let back = SKSpriteNode(color: UIColor(white: 0.08, alpha: 0.85), size: CGSize(width: width, height: 4))
        back.position = CGPoint(x: 0, y: -tileH * 0.9)
        back.zPosition = 2
        node.addChild(back)
        let fillWidth = max(2, width * CGFloat(min(1, max(0, progress))))
        let fill = SKSpriteNode(color: MedievalPalette.gold, size: CGSize(width: fillWidth, height: 3))
        fill.anchorPoint = CGPoint(x: 0, y: 0.5)
        fill.position = CGPoint(x: -width / 2, y: -tileH * 0.9)
        fill.zPosition = 2.1
        node.addChild(fill)
    }

    private func makeUnitSprite(id: Int) -> SKSpriteNode {
        let sprite = SKSpriteNode()
        sprite.name = "unit"
        propNode.addChild(sprite)
        unitSprites[id] = sprite
        return sprite
    }

    private func makeAnchoredSprite(_ name: String) -> SKSpriteNode {
        let sprite = SKSpriteNode(texture: art.texture(name))
        sprite.anchorPoint = art.anchor(name)
        return sprite
    }

    private func unitTextureName(for agent: VisualAgent, frame: Int) -> String {
        switch agent.kind {
        case .carrier: return "unit_carrier_\(frame)"
        case .worker: return "unit_worker_\(frame)"
        case .donkey: return "unit_donkey_\(frame)"
        case .scout: return "unit_scout_\(frame)"
        case .soldier: return "unit_swordsman_\(frame)"
        }
    }

    private func unitSize(for agent: VisualAgent) -> CGSize {
        switch agent.kind {
        case .donkey: return CGSize(width: 30, height: 26)
        case .carrier, .worker, .scout, .soldier: return CGSize(width: 24, height: 30)
        }
    }

    private func terrainTexture(map: GameMap, at point: GridPoint) -> SKTexture {
        let h = hash(point, salt: 1)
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
        neighborMask(map: map, at: point) { $0 != .water }
    }

    private func neighborMask(map: GameMap, at point: GridPoint, matches: (Terrain) -> Bool) -> Int {
        var mask = 0
        let dirs = [GridPoint(point.x, point.y + 1), GridPoint(point.x + 1, point.y), GridPoint(point.x, point.y - 1), GridPoint(point.x - 1, point.y)]
        for (bit, neighbor) in dirs.enumerated() {
            if !map.inBounds(neighbor) || matches(map.terrain(at: neighbor)) {
                mask |= 1 << bit
            }
        }
        return mask
    }

    private func wallMask(_ state: GameState, at point: GridPoint) -> Int {
        var mask = 0
        let dirs = [GridPoint(point.x, point.y + 1), GridPoint(point.x + 1, point.y), GridPoint(point.x, point.y - 1), GridPoint(point.x - 1, point.y)]
        for (bit, neighbor) in dirs.enumerated() {
            if let building = state.building(at: neighbor),
               building.kind == .wall || building.kind == .gate || building.kind == .defenseTower || building.kind == .castle {
                mask |= 1 << bit
            }
        }
        return mask
    }

    private func scaffoldKey(for size: GridSize) -> String {
        "\(size.width)x\(size.height)"
    }

    private func buildingCenter(_ building: Building) -> CGPoint {
        IsoLayout.footprintCenter(origin: building.origin, size: building.footprint, tileWidth: tileW, tileHeight: tileH)
    }

    private func tileCenter(_ point: GridPoint) -> CGPoint {
        IsoLayout.tileCenter(point, tileWidth: tileW, tileHeight: tileH)
    }

    private func aspect(_ name: String) -> CGFloat {
        let size = art.texture(name).size()
        return size.height / max(size.width, 1)
    }

    private func hash(_ point: GridPoint, salt: Int) -> Int {
        abs(point.x &* 73856093 ^ point.y &* 19349663 ^ salt &* 83492791)
    }
}

private extension Terrain {
    var isOre: Bool {
        self == .coal || self == .iron || self == .gold
    }
}
