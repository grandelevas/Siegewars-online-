import SpriteKit
import SiegeWarsCore
import UIKit

final class CastleMapScene: SKScene {
    var sessionProvider: (() -> GameSession?)?
    private let tileSize: CGFloat = 24
    private let art = MedievalArtCache.shared

    private let terrainNode = SKNode()
    private let pathNode = SKNode()
    private let shoreNode = SKNode()
    private let treeNode = SKNode()
    private let buildingNode = SKNode()
    private let unitNode = SKNode()
    private let fxNode = SKNode()
    private let overlayNode = SKNode()
    private var cameraNode = SKCameraNode()
    private var vignette: SKSpriteNode?

    private var lastPan: CGPoint?
    private var mapSeed: UInt64?
    private var treeSignature: [Bool] = []
    private var buildingSignature = ""
    private var pathSignature = ""
    private var waterSprites: [SKSpriteNode] = []
    private var millSails: [SKSpriteNode] = []
    private var unitSprites: [Int: SKSpriteNode] = [:]
    private var lastWaterFrame = -1
    private var lastSailFrame = -1

    override func didMove(to view: SKView) {
        backgroundColor = MedievalPalette.void
        anchorPoint = .zero
        art.preload()
        [terrainNode, pathNode, shoreNode, treeNode, buildingNode, unitNode, fxNode, overlayNode].forEach(addChild)
        camera = cameraNode
        addChild(cameraNode)
        cameraNode.position = CGPoint(x: 50 * tileSize, y: 50 * tileSize)
        cameraNode.setScale(1.35)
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
    }

    func zoom(by scale: CGFloat) {
        let next = min(3.2, max(0.55, cameraNode.xScale / scale))
        cameraNode.setScale(next)
        attachVignette()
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
        let location = touch.location(in: terrainNode)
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

    private func attachVignette() {
        vignette?.removeFromParent()
        let node = SKSpriteNode(texture: art.texture("fx_vignette"))
        node.size = CGSize(width: size.width * 1.15, height: size.height * 1.15)
        node.zPosition = 80
        node.alpha = 0.85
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
        treeNode.removeAllChildren()
        waterSprites.removeAll()

        for y in 0..<map.size {
            for x in 0..<map.size {
                let point = GridPoint(x, y)
                let sprite = SKSpriteNode(texture: terrainTexture(map: map, at: point))
                sprite.size = CGSize(width: tileSize, height: tileSize)
                sprite.position = position(for: point)
                sprite.zPosition = 0
                terrainNode.addChild(sprite)
                if map.terrain(at: point) == .water {
                    waterSprites.append(sprite)
                    let mask = landMask(map: map, at: point)
                    if mask != 0 {
                        let shore = SKSpriteNode(texture: art.texture("shore_\(mask)"))
                        shore.size = CGSize(width: tileSize, height: tileSize)
                        shore.position = sprite.position
                        shore.zPosition = 0.4
                        shoreNode.addChild(shore)
                    }
                    if hash(point, salt: 19) % 5 == 0 {
                        let fish = SKSpriteNode(texture: art.texture("fish_ripple"))
                        fish.size = CGSize(width: tileSize, height: tileSize)
                        fish.position = sprite.position
                        fish.zPosition = 0.5
                        fish.alpha = 0.8
                        shoreNode.addChild(fish)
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
                } else if map.terrain(at: point) == .mountains || map.terrain(at: point).isOre,
                          hash(point, salt: 7) % 4 == 0 {
                    let rock = SKSpriteNode(texture: art.texture("rock_\(hash(point, salt: 3) % 4)"))
                    rock.size = CGSize(width: tileSize * 0.55, height: tileSize * 0.42)
                    rock.position = CGPoint(x: sprite.position.x + 3, y: sprite.position.y - 2)
                    rock.zPosition = 1.2
                    treeNode.addChild(rock)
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
            path.size = CGSize(width: tileSize, height: tileSize)
            path.position = position(for: point)
            path.zPosition = 0.6
            path.alpha = 0.92
            pathNode.addChild(path)
        }
    }

    private func refreshBuildings(_ session: GameSession) {
        let signature = session.state.buildings.map {
            "\($0.id):\($0.kind.rawValue):\($0.phase.rawValue):\($0.rotation):\($0.level):\(Int($0.progress * 20)):\($0.hp)"
        }.joined(separator: "|") + " sel:\(session.selectedBuildingID ?? -1)"
        guard signature != buildingSignature else { return }
        buildingSignature = signature
        buildingNode.removeAllChildren()
        fxNode.removeAllChildren()
        millSails.removeAll()

        for building in session.state.buildings {
            let node = SKNode()
            node.position = buildingCenter(building)
            node.zPosition = 2 + CGFloat(building.origin.y) * 0.001
            let size = building.footprint
            let spriteSize = CGSize(width: CGFloat(size.width) * tileSize + 8, height: CGFloat(size.height) * tileSize + 8)

            if building.phase == .constructing || building.phase == .upgrading || building.phase == .demolishing {
                let key = scaffoldKey(for: size)
                let scaffold = SKSpriteNode(texture: art.texture("scaffold_\(key)"))
                scaffold.size = spriteSize
                node.addChild(scaffold)
                addProgressBar(to: node, progress: building.progress, width: spriteSize.width * 0.7)
            } else if building.kind == .wall {
                let mask = wallMask(session.state, at: building.origin)
                let wall = SKSpriteNode(texture: art.texture("wall_\(mask)"))
                wall.size = CGSize(width: tileSize + 2, height: tileSize + 2)
                node.addChild(wall)
            } else if building.kind == .gate {
                let name = size.width >= size.height ? "bld_gate_h" : "bld_gate_v"
                let gate = SKSpriteNode(texture: art.texture(name))
                gate.size = spriteSize
                node.addChild(gate)
            } else {
                let sprite = SKSpriteNode(texture: art.texture("bld_\(building.kind.rawValue)_r\(building.rotation % 4)"))
                sprite.size = spriteSize
                node.addChild(sprite)
                if building.kind == .mill {
                    let sails = SKSpriteNode(texture: art.texture("mill_sails_0"))
                    sails.size = spriteSize
                    sails.zPosition = 0.2
                    sails.zRotation = -CGFloat(building.rotation % 4) * CGFloat.pi / 2
                    node.addChild(sails)
                    millSails.append(sails)
                }
            }

            if building.id == session.selectedBuildingID {
                let ring = SKSpriteNode(texture: art.texture("fx_select"))
                ring.size = CGSize(width: spriteSize.width * 0.9, height: spriteSize.height * 0.9)
                ring.zPosition = 1
                node.addChild(ring)
            }

            buildingNode.addChild(node)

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
            sprite.texture = unitTexture(for: agent, frame: frame)
            sprite.size = unitSize(for: agent)
            sprite.position = CGPoint(
                x: CGFloat(agent.x) * tileSize + tileSize / 2,
                y: CGFloat(agent.y) * tileSize + tileSize / 2 + CGFloat((frame % 2) == 0 ? 0.6 : 0)
            )
            sprite.zPosition = 5
            if agent.hasDonkey {
                let donkeyID = agent.id + 100_000
                seen.insert(donkeyID)
                let donkey = unitSprites[donkeyID] ?? makeUnitSprite(id: donkeyID)
                donkey.texture = art.texture("unit_donkey_\(frame)")
                donkey.size = CGSize(width: 18, height: 15)
                donkey.position = CGPoint(x: sprite.position.x - 10, y: sprite.position.y - 2)
                donkey.zPosition = 4.9
            }
        }

        // Stationed soldiers near the castle / assigned defenses.
        if let castle = session.state.buildings.first(where: { $0.kind == .castle && $0.phase == .active }) {
            for (index, soldier) in session.state.soldiers.enumerated() {
                let sid = 50_000 + soldier.id
                seen.insert(sid)
                let sprite = unitSprites[sid] ?? makeUnitSprite(id: sid)
                sprite.texture = art.texture("unit_\(soldier.kind.rawValue)_\(frame)")
                sprite.size = CGSize(width: 14, height: 17)
                if let defenseID = soldier.assignedDefenseBuildingID,
                   let defense = session.state.building(id: defenseID) {
                    sprite.position = buildingCenter(defense)
                } else {
                    let col = index % 6
                    let row = index / 6
                    sprite.position = CGPoint(
                        x: CGFloat(castle.origin.x + 1 + col) * tileSize,
                        y: CGFloat(castle.origin.y - 1 - row) * tileSize
                    )
                }
                sprite.zPosition = 5
            }
        }

        for (id, sprite) in unitSprites where !seen.contains(id) {
            sprite.removeFromParent()
            unitSprites.removeValue(forKey: id)
        }
    }

    private func refreshOverlay(_ session: GameSession) {
        overlayNode.removeAllChildren()
        guard let origin = session.previewOrigin,
              let kind = session.placingKind ?? (session.state.phase == .mapSelect ? .castle : nil) else { return }
        let size = Catalog.definition(for: kind).footprint.rotated(session.placingRotation)
        let valid = Placement.validate(kind: kind, origin: origin, rotation: session.placingRotation, state: session.state) == nil
        let ghost: SKSpriteNode
        if kind == .wall {
            ghost = SKSpriteNode(texture: art.texture("wall_0"))
        } else if kind == .gate {
            ghost = SKSpriteNode(texture: art.texture(size.width >= size.height ? "bld_gate_h" : "bld_gate_v"))
        } else {
            ghost = SKSpriteNode(texture: art.texture("bld_\(kind.rawValue)_r\(session.placingRotation % 4)"))
        }
        ghost.size = CGSize(width: CGFloat(size.width) * tileSize + 8, height: CGFloat(size.height) * tileSize + 8)
        ghost.position = CGPoint(
            x: (CGFloat(origin.x) + CGFloat(size.width) / 2) * tileSize,
            y: (CGFloat(origin.y) + CGFloat(size.height) / 2) * tileSize
        )
        ghost.alpha = 0.7
        ghost.color = valid ? MedievalPalette.moss : MedievalPalette.crimson
        ghost.colorBlendFactor = 0.45
        ghost.zPosition = 6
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
        let sailFrame = Int(time * 4) % 4
        if sailFrame != lastSailFrame {
            lastSailFrame = sailFrame
            let texture = art.texture("mill_sails_\(sailFrame)")
            for sails in millSails {
                sails.texture = texture
            }
        }
    }

    private func addAtmosphere(for building: Building) {
        let center = buildingCenter(building)
        switch building.kind {
        case .castle, .defenseTower:
            let ember = SKSpriteNode(texture: art.texture("fx_ember_0"))
            ember.size = CGSize(width: 10, height: 10)
            ember.position = CGPoint(x: center.x, y: center.y + tileSize)
            ember.zPosition = 3.2
            ember.run(.repeatForever(.sequence([
                .fadeAlpha(to: 0.45, duration: 0.18),
                .fadeAlpha(to: 1.0, duration: 0.22)
            ])))
            fxNode.addChild(ember)
        case .bakery, .ironSmelter, .goldSmelter, .weaponsmith, .armorer:
            let smoke = SKSpriteNode(texture: art.texture("fx_smoke_0"))
            smoke.size = CGSize(width: 16, height: 20)
            smoke.position = CGPoint(x: center.x + 8, y: center.y + tileSize * 0.8)
            smoke.zPosition = 3.3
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
            fxNode.addChild(smoke)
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
            let tree = SKSpriteNode(texture: art.texture("tree_\(kind)_\(variant)"))
            let scale: CGFloat = kind == "oak" ? 1.15 : 1.05
            tree.size = CGSize(width: tileSize * scale, height: tileSize * (kind == "spruce" ? 1.35 : 1.2))
            let ox = CGFloat((hash(point, salt: 21 + i) % 7) - 3)
            let oy = CGFloat((hash(point, salt: 31 + i) % 5) - 2)
            tree.position = CGPoint(x: position(for: point).x + ox, y: position(for: point).y + oy + 4)
            tree.zPosition = 1.4 + CGFloat(point.y) * 0.001
            treeNode.addChild(tree)
        }
    }

    private func addProgressBar(to node: SKNode, progress: Double, width: CGFloat) {
        let back = SKSpriteNode(color: UIColor(white: 0.08, alpha: 0.85), size: CGSize(width: width, height: 4))
        back.position = CGPoint(x: 0, y: -tileSize * 0.7)
        back.zPosition = 2
        node.addChild(back)
        let fillWidth = max(2, width * CGFloat(min(1, max(0, progress))))
        let fill = SKSpriteNode(color: MedievalPalette.gold, size: CGSize(width: fillWidth, height: 3))
        fill.anchorPoint = CGPoint(x: 0, y: 0.5)
        fill.position = CGPoint(x: -width / 2, y: -tileSize * 0.7)
        fill.zPosition = 2.1
        node.addChild(fill)
    }

    private func makeUnitSprite(id: Int) -> SKSpriteNode {
        let sprite = SKSpriteNode()
        unitNode.addChild(sprite)
        unitSprites[id] = sprite
        return sprite
    }

    private func unitTexture(for agent: VisualAgent, frame: Int) -> SKTexture {
        switch agent.kind {
        case .carrier: return art.texture("unit_carrier_\(frame)")
        case .worker: return art.texture("unit_worker_\(frame)")
        case .donkey: return art.texture("unit_donkey_\(frame)")
        case .scout: return art.texture("unit_scout_\(frame)")
        case .soldier: return art.texture("unit_swordsman_\(frame)")
        }
    }

    private func unitSize(for agent: VisualAgent) -> CGSize {
        switch agent.kind {
        case .donkey: return CGSize(width: 18, height: 15)
        case .carrier, .worker, .scout, .soldier: return CGSize(width: 13, height: 16)
        }
    }

    private func terrainTexture(map: GameMap, at point: GridPoint) -> SKTexture {
        let h = hash(point, salt: 1)
        switch map.terrain(at: point) {
        case .plains: return art.texture("grass_\(h % 8)")
        case .forest: return art.texture("forest_\(h % 4)")
        case .mountains: return art.texture("mountain_\(mountainMask(map: map, at: point))")
        case .water: return art.texture("water_0")
        case .coal: return art.texture("coal_\(h % 3)")
        case .iron: return art.texture("iron_\(h % 3)")
        case .gold: return art.texture("gold_\(h % 3)")
        }
    }

    private func mountainMask(map: GameMap, at point: GridPoint) -> Int {
        neighborMask(map: map, at: point) { terrain in
            terrain == .mountains || terrain.isOre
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
        let size = building.footprint
        return CGPoint(
            x: (CGFloat(building.origin.x) + CGFloat(size.width) / 2) * tileSize,
            y: (CGFloat(building.origin.y) + CGFloat(size.height) / 2) * tileSize
        )
    }

    private func position(for point: GridPoint) -> CGPoint {
        CGPoint(x: CGFloat(point.x) * tileSize + tileSize / 2, y: CGFloat(point.y) * tileSize + tileSize / 2)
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
