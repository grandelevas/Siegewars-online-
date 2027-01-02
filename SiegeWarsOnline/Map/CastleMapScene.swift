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
    private let decorNode = SKNode()
    private var cameraNode = SKCameraNode()
    private var vignette: SKSpriteNode?
    private var goldenHour: SKSpriteNode?

    private var lastPan: CGPoint?
    private var didPan = false
    private var draggingGhost = false
    private var lastGhostDragTile: GridPoint?
    private var suppressTap = false
    private var cameraGesturing = false
    private var cameraGestureCount = 0
    private var inertiaVelocity = CGPoint.zero
    private var lastUpdateTime: TimeInterval = 0
    private var mapSeed: UInt64?
    private var treeSignature = ""
    private var buildingSignature = ""
    private var pathSignature = ""
    private var overlaySignature = ""
    private let terrainPainter = TerrainPainter()
    private var unitSprites: [Int: SKNode] = [:]
    private var treeSprites: [Int: SKSpriteNode] = [:]
    private var unitGround: [(x: CGFloat, y: CGFloat)] = []
    private let animator = ActorAnimator()
    private var lastFelledCount = 0

    var locksOneFingerPan: Bool {
        guard let session = sessionProvider?() else { return false }
        return ghostIsActive(session)
    }

    override func didMove(to view: SKView) {
        backgroundColor = MedievalPalette.void
        anchorPoint = .zero
        art.preload()
        [terrainNode, pathNode, shoreNode, decorNode, propNode, overlayNode].forEach(addChild)
        camera = cameraNode
        addChild(cameraNode)
        cameraNode.position = IsoLayout.gridToIso(x: 50, y: 50, tileWidth: tileW, tileHeight: tileH)
        cameraNode.setScale(IsoLayout.defaultMapCameraScale)
        attachVignette()
        rebuildWorld(force: true)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        attachVignette()
    }

    override func update(_ currentTime: TimeInterval) {
        guard let session = sessionProvider?() else { return }
        let dt = lastUpdateTime > 0 ? min(1.0 / 20.0, currentTime - lastUpdateTime) : 1.0 / 60.0
        lastUpdateTime = currentTime
        animator.beginFrame(currentTime)
        rebuildWorld(force: false)
        refreshBuildings(session)
        refreshUnits(session, time: currentTime)
        fadeCanopiesForUnits()
        refreshOverlay(session)
        tickInertia(dt: dt, mapSize: session.state.map.size)
        terrainPainter.updateVisible(camera: cameraNode.position, viewSize: size, cameraScale: cameraNode.xScale)
        terrainPainter.tick(time: currentTime)
        IsoLayout.clampCamera(cameraNode, mapSize: session.state.map.size, tileWidth: tileW, tileHeight: tileH, viewSize: size)
        let grid = IsoLayout.isoToGrid(cameraNode.position, tileWidth: tileW, tileHeight: tileH)
        let tile = GridPoint(Int(grid.x.rounded()), Int(grid.y.rounded()))
        if !cameraGesturing, hypot(inertiaVelocity.x, inertiaVelocity.y) < 12, tile != session.cameraCenterTile {
            Task { @MainActor in
                session.cameraCenterTile = tile
            }
        }
        if session.state.phase == .mapSelect && session.previewOrigin == nil {
            Task { @MainActor in
                session.beginCastlePreviewIfNeeded()
            }
        }
    }

    func beginCameraGesture() {
        cameraGestureCount += 1
        cameraGesturing = true
        suppressTap = true
        inertiaVelocity = .zero
        didPan = true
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
                min: Double(IsoLayout.minMapCameraScale),
                max: Double(IsoLayout.maxMapCameraScale)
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
        lastPan = touches.first?.location(in: view)
        didPan = cameraGesturing
        draggingGhost = false
        guard let touch = touches.first, let session = sessionProvider?() else { return }
        if ghostIsActive(session) {
            let location = touch.location(in: terrainNode)
            let point = IsoLayout.tile(at: location, tileWidth: tileW, tileHeight: tileH)
            if previewContains(session, point: point) || nearGhost(session, point: point) {
                draggingGhost = true
                session.beginBuildingDrag(fingerTile: point, hitBuildingID: session.state.building(at: point)?.id)
                lastGhostDragTile = point
            } else if session.layoutEditMode, let building = session.state.building(at: point) {
                draggingGhost = true
                session.beginBuildingDrag(fingerTile: point, hitBuildingID: building.id)
                lastGhostDragTile = point
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let last = lastPan else { return }
        let current = touch.location(in: view)
        let dx = current.x - last.x
        let dy = current.y - last.y
        if draggingGhost {
            if hypot(dx, dy) > 2 {
                didPan = true
                let location = touch.location(in: terrainNode)
                let point = IsoLayout.tile(at: location, tileWidth: tileW, tileHeight: tileH)
                if lastGhostDragTile != point {
                    lastGhostDragTile = point
                    Task { @MainActor in
                        self.sessionProvider?()?.dragBuilding(to: point)
                    }
                }
                lastPan = current
            }
            return
        }
        if hypot(dx, dy) > 8 {
            didPan = true
            suppressTap = true
        }
        lastPan = current
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let session = sessionProvider?() else { return }
        let location = touch.location(in: terrainNode)
        let point = IsoLayout.tile(at: location, tileWidth: tileW, tileHeight: tileH)
        if draggingGhost {
            Task { @MainActor in
                session.dragBuilding(to: point)
                session.endBuildingDrag()
            }
            lastPan = nil
            draggingGhost = false
            didPan = false
            suppressTap = false
            return
        }
        if didPan || suppressTap || cameraGesturing {
            lastPan = nil
            didPan = false
            suppressTap = false
            return
        }
        if ghostIsActive(session) {
            lastPan = nil
            didPan = false
            return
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
        draggingGhost = false
        suppressTap = false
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
        guard let session = sessionProvider?() else { return }
        IsoLayout.clampCamera(
            cameraNode,
            mapSize: session.state.map.size,
            tileWidth: tileW,
            tileHeight: tileH,
            viewSize: size
        )
    }

    private func ghostIsActive(_ session: GameSession) -> Bool {
        session.placingKind != nil || session.state.phase == .mapSelect || session.relocatingBuildingID != nil
    }

    private func previewContains(_ session: GameSession, point: GridPoint) -> Bool {
        guard let origin = session.previewOrigin else { return false }
        if let building = session.relocatingBuilding {
            let tiles = Placement.footprintTiles(kind: building.kind, origin: origin, rotation: session.relocatingRotation)
            return tiles.contains(point)
        }
        let kind = session.placingKind ?? (session.state.phase == .mapSelect ? .castle : nil)
        guard let kind else { return false }
        let tiles = Placement.footprintTiles(kind: kind, origin: origin, rotation: session.placingRotation)
        return tiles.contains(point)
    }

    private func nearGhost(_ session: GameSession, point: GridPoint) -> Bool {
        guard let origin = session.previewOrigin else { return false }
        return origin.manhattan(to: point) <= 2
    }

    private func attachVignette() {
        vignette?.removeFromParent()
        goldenHour?.removeFromParent()
        let node = SKSpriteNode(texture: art.texture("fx_vignette"))
        node.zPosition = 80
        node.alpha = 0.42
        cameraNode.addChild(node)
        vignette = node
        let glow = SKSpriteNode(color: UIColor(red: 1.0, green: 0.86, blue: 0.52, alpha: 1), size: .zero)
        glow.zPosition = 79
        glow.alpha = 0.10
        glow.blendMode = .add
        cameraNode.addChild(glow)
        goldenHour = glow
        updateVignetteSize()
    }

    private func updateVignetteSize() {
        let scale = max(cameraNode.xScale, 0.0001)
        vignette?.size = CGSize(width: size.width * scale * 1.15, height: size.height * scale * 1.15)
        goldenHour?.size = CGSize(width: size.width * scale * 1.2, height: size.height * scale * 1.2)
    }

    private func rebuildWorld(force: Bool) {
        guard let session = sessionProvider?() else { return }
        let map = session.state.map
        let signature = map.treeEntities.map { "\($0.id):\($0.stage.rawValue):\(Int($0.x * 10)):\(Int($0.y * 10))" }.joined(separator: "|")
        if !force, mapSeed == map.seed, treeSignature == signature {
            refreshPaths(session)
            return
        }
        mapSeed = map.seed
        treeSignature = signature
        terrainNode.removeAllChildren()
        shoreNode.removeAllChildren()
        decorNode.removeAllChildren()
        pathNode.removeAllChildren()
        pathSignature = ""
        propNode.children.filter { $0.name == "worldProp" || $0.name == "tree" }.forEach { $0.removeFromParent() }
        treeSprites.removeAll()

        terrainPainter.rebuild(map: map, buildings: session.state.buildings, tileWidth: tileW, tileHeight: tileH)
        terrainNode.addChild(terrainPainter.node)
        terrainPainter.updateVisible(camera: cameraNode.position, viewSize: size, cameraScale: cameraNode.xScale)

        for massif in MountainRange.massifs(on: map) where !MountainRange.coversTrail(map: map, massif: massif) {
            addMassif(massif)
        }
        addPassFraming(map: map)

        for y in 0..<map.size {
            for x in 0..<map.size {
                let point = GridPoint(x, y)
                if map.terrain(at: point) == .stone {
                    addDeposit(at: point, name: "prop_stone", label: "Kamień")
                } else if map.terrain(at: point) == .gold {
                    addDeposit(at: point, name: "prop_gold", label: "Złoto")
                } else if map.terrain(at: point) == .iron {
                    addDeposit(at: point, name: "prop_iron", label: "Żelazo")
                } else if map.terrain(at: point) == .coal {
                    addDeposit(at: point, name: "prop_coal", label: "Węgiel")
                }
            }
        }
        for tree in map.treeEntities {
            addTreeEntity(tree)
        }
        let stumps = map.treeEntities.filter { $0.stage == .stump }.count
        if stumps > lastFelledCount {
            shakeNearbyTrees()
        }
        lastFelledCount = stumps
        refreshPaths(session)
    }

    private func refreshPaths(_ session: GameSession) {
        let signature = session.state.buildings.map { "\($0.id):\($0.origin.x),\($0.origin.y),\($0.rotation)" }.joined(separator: "|")
        guard signature != pathSignature else { return }
        pathSignature = signature
        terrainPainter.refreshPaths(map: session.state.map, buildings: session.state.buildings)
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
            let groundX = CGFloat(building.origin.x) + CGFloat(size.width)
            let groundY = CGFloat(building.origin.y) + CGFloat(size.height)
            node.zPosition = IsoLayout.depth(x: groundX, y: groundY, layer: 0.35)

            let dirt = SKSpriteNode(texture: art.texture("dirt_decal"))
            dirt.size = CGSize(width: CGFloat(size.width + size.height) * tileW * 0.42, height: CGFloat(size.width + size.height) * tileH * 0.55)
            dirt.alpha = 0.55
            dirt.zPosition = -2
            dirt.position = CGPoint(x: 0, y: -tileH * 0.15)
            node.addChild(dirt)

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

            addDropShadow(to: node, width: CGFloat(size.width + size.height) * tileW * 0.28)
            propNode.addChild(node)

            if building.phase == .active {
                addAtmosphere(for: building)
            }
        }
    }

    private func refreshUnits(_ session: GameSession, time: TimeInterval) {
        var seen = Set<Int>()
        unitGround.removeAll(keepingCapacity: true)
        for var agent in session.engine.visualAgents() {
            seen.insert(agent.id)
            if session.selectedFieldUnitID != nil, agent.id == 20_000 + (session.selectedFieldUnitID ?? -1) {
                agent.selected = true
            }
            if session.selectedHunterID != nil, agent.id == session.selectedHunterID {
                agent.selected = true
            }
            let ground = groundGrid(for: agent)
            unitGround.append(ground)
            let sprite = unitSprites[agent.id] ?? makeUnitSprite(id: agent.id)
            let iso = IsoLayout.gridToIso(x: ground.0, y: ground.1, tileWidth: tileW, tileHeight: tileH)
            let frame = animator.apply(
                node: sprite,
                id: agent.id,
                target: iso,
                gridX: ground.0,
                gridY: ground.1,
                time: time,
                agent: agent,
                tileHeight: tileH
            )
            let textureName = unitTextureName(for: agent, frame: frame, walking: animator.isWalking(agent.id))
            dressUnit(sprite, agent: agent, textureName: textureName)
            if agent.action == .chop, Int(time * 9) % 3 == 0 {
                spawnChip(at: sprite.position)
            }
            if agent.hasDonkey {
                let donkeyID = agent.id + 100_000
                seen.insert(donkeyID)
                let donkey = unitSprites[donkeyID] ?? makeUnitSprite(id: donkeyID)
                var donkeyAgent = agent
                donkeyAgent.kind = .donkey
                let donkeyGround = (ground.0 - 0.22, ground.1 + 0.08)
                unitGround.append(donkeyGround)
                let donkeyFrame = animator.apply(
                    node: donkey,
                    id: donkeyID,
                    target: CGPoint(x: iso.x - 18, y: iso.y - 4),
                    gridX: donkeyGround.0,
                    gridY: donkeyGround.1,
                    time: time,
                    agent: donkeyAgent,
                    tileHeight: tileH
                )
                let donkeyName = unitTextureName(for: donkeyAgent, frame: donkeyFrame, walking: animator.isWalking(donkeyID))
                dressUnit(donkey, agent: donkeyAgent, textureName: donkeyName)
            }
        }
        animator.forgetMissing(seen)

        if let castle = session.state.buildings.first(where: { $0.kind == .castle && $0.phase == .active }) {
            for (index, soldier) in session.state.soldiers.enumerated() {
                let sid = 50_000 + soldier.id
                seen.insert(sid)
                let sprite = unitSprites[sid] ?? makeUnitSprite(id: sid)
                let name = "unit_\(soldier.kind.rawValue)_base"
                var idleAgent = VisualAgent(id: sid, x: 0, y: 0, kind: .soldier)
                idleAgent.selected = false
                dressUnit(sprite, agent: idleAgent, textureName: name)
                CharacterRig.apply(rig: sprite.childNode(withName: "rig") ?? sprite, stridePhase: 0, walking: false, time: 0, id: sid, working: false)
                if sprite.childNode(withName: "shadow") == nil {
                    let shadow = SKSpriteNode(texture: art.texture("contact_shadow"))
                    shadow.size = CGSize(width: 26, height: 10)
                    shadow.position = CGPoint(x: 0, y: 1)
                    shadow.zPosition = -1
                    shadow.name = "shadow"
                    sprite.addChild(shadow)
                }
                if let defenseID = soldier.assignedDefenseBuildingID,
                   let defense = session.state.building(id: defenseID) {
                    let gx = CGFloat(defense.origin.x) + 0.5
                    let gy = CGFloat(defense.origin.y) + 0.5
                    sprite.position = buildingCenter(defense)
                    sprite.zPosition = IsoLayout.depth(x: gx, y: gy, layer: 0.6)
                    unitGround.append((gx, gy))
                } else {
                    let col = index % 6
                    let row = index / 6
                    let gx = CGFloat(castle.origin.x + 1 + col) + 0.5
                    let gy = CGFloat(castle.origin.y - 1 - row) + 0.5
                    sprite.position = IsoLayout.gridToIso(x: gx, y: gy, tileWidth: tileW, tileHeight: tileH)
                    sprite.zPosition = IsoLayout.depth(x: gx, y: gy, layer: 0.55)
                    unitGround.append((gx, gy))
                }
            }
        }

        for (id, sprite) in unitSprites where !seen.contains(id) {
            sprite.removeFromParent()
            unitSprites.removeValue(forKey: id)
        }
    }

    private func fadeCanopiesForUnits() {
        for (id, tree) in treeSprites {
            guard let session = sessionProvider?(),
                  let entity = session.state.map.treeEntities.first(where: { $0.id == id }),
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

    private func refreshOverlay(_ session: GameSession) {
        let pulseBucket = session.placingKind.flatMap { DepositKind.matching(building: $0) } == nil
            ? 0
            : Int(Date().timeIntervalSince1970 * 6)
        let signature = [
            "\(session.placingKind?.rawValue ?? "-")",
            "\(session.placingRotation)",
            "\(session.previewOrigin?.x ?? -1),\(session.previewOrigin?.y ?? -1)",
            "\(session.selectedBuildingID ?? -1)",
            "\(session.relocatingBuildingID ?? -1)",
            "\(session.relocatingRotation)",
            "\(session.layoutEditMode)",
            "\(session.waypoint?.x ?? -1),\(session.waypoint?.y ?? -1)",
            "\(session.placementPreviewIsValid)",
            "\(session.relocationPreviewIsValid)",
            "\(pulseBucket)"
        ].joined(separator: "|")
        guard signature != overlaySignature else { return }
        overlaySignature = signature
        overlayNode.removeAllChildren()
        if let kind = session.placingKind, DepositKind.matching(building: kind) != nil {
            addDepositHighlights(session, kind: kind)
        }
        if let zone = session.selectedBuildingID.flatMap({ session.state.plantingZone(for: $0) }) {
            addPlantingRing(zone)
        }
        if let waypoint = session.waypoint {
            let marker = SKSpriteNode(texture: art.texture("iso_select_ring"))
            marker.size = IsoLayout.diamondSize(tileWidth: tileW, tileHeight: tileH)
            marker.position = tileCenter(waypoint)
            marker.zPosition = 16
            overlayNode.addChild(marker)
        }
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
        let valid = session.placementPreviewIsValid
        addFootprintHighlights(origin: origin, size: size, valid: valid, to: overlayNode, z: 16)
        addPlacementGhost(kind: kind, origin: origin, rotation: session.placingRotation, size: size, valid: valid)
    }

    private func addDepositHighlights(_ session: GameSession, kind: BuildingKind) {
        let tiles = Deposits.highlightTiles(for: kind, on: session.state.map)
        let pulse = 0.45 + 0.35 * abs(sin(Date().timeIntervalSince1970 * 3))
        for tile in tiles {
            let diamond = SKSpriteNode(texture: art.texture("iso_select_ok"))
            diamond.size = IsoLayout.diamondSize(tileWidth: tileW, tileHeight: tileH)
            diamond.position = tileCenter(tile)
            diamond.alpha = CGFloat(pulse)
            diamond.zPosition = 14
            overlayNode.addChild(diamond)
        }
    }

    private func addPlantingRing(_ zone: PlantingZone) {
        let ring = SKShapeNode(circleOfRadius: CGFloat(zone.radius) * tileW * 0.55)
        ring.strokeColor = MedievalPalette.moss
        ring.lineWidth = 3
        ring.fillColor = MedievalPalette.moss.withAlphaComponent(0.12)
        ring.position = tileCenter(zone.center)
        ring.zPosition = 14
        overlayNode.addChild(ring)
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

    private func addAtmosphere(for building: Building) {
        let center = buildingCenter(building)
        let depth = IsoLayout.depth(
            x: CGFloat(building.origin.x) + CGFloat(building.footprint.width),
            y: CGFloat(building.origin.y) + CGFloat(building.footprint.height),
            layer: 0.8
        )
        switch building.kind {
        case .castle, .defenseTower, .hunter, .woodcutter, .forester:
            addChimneySmoke(at: center, depth: depth)
            if building.kind == .castle || building.kind == .defenseTower {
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
            }
        case .bakery, .ironSmelter, .goldSmelter, .weaponsmith, .armorer, .sawmill, .mill:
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

    private func addTreeEntity(_ entity: TreeEntity) {
        let name = treeTextureName(entity)
        let scale: CGFloat
        switch entity.stage {
        case .sapling: scale = 0.62
        case .growing: scale = 1.05
        case .mature: scale = entity.species == .oak ? 1.55 : 1.42
        case .stump: scale = 0.55
        }
        let tree = makeAnchoredSprite(name)
        tree.size = CGSize(width: tileW * scale, height: tileW * scale * aspect(name))
        tree.position = IsoLayout.gridToIso(x: CGFloat(entity.x), y: CGFloat(entity.y), tileWidth: tileW, tileHeight: tileH)
        tree.zPosition = IsoLayout.depth(x: CGFloat(entity.x), y: CGFloat(entity.y), layer: 0.3)
        tree.name = "tree"
        if entity.stage == .sapling {
            tree.color = MedievalPalette.moss
            tree.colorBlendFactor = 0.25
        }
        if entity.stage != .stump {
            let sway = 0.018 + CGFloat(entity.id % 5) * 0.003
            tree.run(.repeatForever(.sequence([
                .rotate(toAngle: sway, duration: 1.6 + Double(entity.id % 4) * 0.12),
                .rotate(toAngle: -sway, duration: 1.7 + Double(entity.id % 3) * 0.1)
            ])))
        }
        addDropShadow(to: tree, width: tileW * scale * 0.42)
        propNode.addChild(tree)
        treeSprites[entity.id] = tree
    }

    private func treeTextureName(_ entity: TreeEntity) -> String {
        switch entity.stage {
        case .sapling: return "tree_sapling"
        case .stump: return "tree_stump"
        case .growing, .mature:
            switch entity.species {
            case .pine: return entity.id % 2 == 0 ? "tree_pine_tall" : "tree_pine_mossy"
            case .spruce: return "tree_spruce_slender"
            case .oak: return "tree_oak_lush"
            }
        }
    }

    private func addDropShadow(to node: SKNode, width: CGFloat) {
        let shadow = SKSpriteNode(texture: art.texture("contact_shadow"))
        shadow.size = CGSize(width: max(18, width), height: max(8, width * 0.34))
        shadow.position = CGPoint(x: 4, y: 2)
        shadow.zPosition = -1
        shadow.alpha = 0.7
        shadow.name = "dropShadow"
        node.addChild(shadow)
    }

    private func addChimneySmoke(at center: CGPoint, depth: CGFloat) {
        for i in 0..<3 {
            let smoke = SKSpriteNode(texture: art.texture("fx_smoke_\(i % 4)"))
            smoke.size = CGSize(width: 14, height: 18)
            smoke.position = CGPoint(x: center.x + 6, y: center.y + tileH * 2.1)
            smoke.zPosition = depth
            smoke.name = "fx"
            smoke.alpha = 0.0
            smoke.run(.repeatForever(.sequence([
                .wait(forDuration: Double(i) * 0.45),
                .fadeAlpha(to: 0.55, duration: 0.2),
                .group([
                    .moveBy(x: 3, y: 16, duration: 1.8),
                    .fadeAlpha(to: 0.0, duration: 1.8),
                    .scale(to: 1.35, duration: 1.8)
                ]),
                .moveBy(x: -3, y: -16, duration: 0),
                .scale(to: 1.0, duration: 0)
            ])))
            propNode.addChild(smoke)
        }
    }

    private func addDeposit(at point: GridPoint, name: String, label: String) {
        let deposit = makeAnchoredSprite(name)
        deposit.size = CGSize(width: tileW * 1.15, height: tileW * 1.15 * aspect(name))
        deposit.position = tileCenter(point)
        deposit.zPosition = IsoLayout.depth(x: CGFloat(point.x) + 0.5, y: CGFloat(point.y) + 0.5, layer: 0.25)
        deposit.name = "worldProp"
        addDropShadow(to: deposit, width: tileW * 0.8)
        propNode.addChild(deposit)
        if name == "prop_gold" {
            let sparkle = SKSpriteNode(texture: art.texture("fx_sparkle"))
            sparkle.size = CGSize(width: 12, height: 12)
            sparkle.position = CGPoint(x: tileCenter(point).x + 8, y: tileCenter(point).y + 12)
            sparkle.zPosition = IsoLayout.depth(x: CGFloat(point.x) + 0.5, y: CGFloat(point.y) + 0.5, layer: 0.72)
            sparkle.name = "worldProp"
            sparkle.run(.repeatForever(.sequence([
                .fadeAlpha(to: 0.2, duration: 0.45),
                .fadeAlpha(to: 1.0, duration: 0.45)
            ])))
            propNode.addChild(sparkle)
        }
        if cameraNode.xScale < 0.95 {
            let badge = SKLabelNode(text: label)
            badge.fontName = "AvenirNext-DemiBold"
            badge.fontSize = 12
            badge.fontColor = .white
            badge.position = CGPoint(x: tileCenter(point).x, y: tileCenter(point).y + tileH * 1.7)
            badge.zPosition = IsoLayout.depth(x: CGFloat(point.x) + 0.5, y: CGFloat(point.y) + 0.5, layer: 0.7)
            badge.name = "worldProp"
            propNode.addChild(badge)
        }
    }

    private func shakeNearbyTrees() {
        for child in propNode.children where child.name == "tree" {
            child.run(.sequence([
                .rotate(byAngle: 0.04, duration: 0.05),
                .rotate(byAngle: -0.08, duration: 0.08),
                .rotate(byAngle: 0.04, duration: 0.05)
            ]))
        }
    }

    private func spawnChip(at position: CGPoint) {
        let chip = SKSpriteNode(color: UIColor(red: 0.62, green: 0.42, blue: 0.18, alpha: 1), size: CGSize(width: 4, height: 3))
        chip.position = position
        chip.zPosition = 30
        chip.name = "fx"
        propNode.addChild(chip)
        chip.run(.sequence([
            .group([
                .moveBy(x: CGFloat.random(in: -10...10), y: 12, duration: 0.28),
                .fadeOut(withDuration: 0.28)
            ]),
            .removeFromParent()
        ]))
    }

    private func addMassif(_ massif: MountainRange.Massif) {
        let name = massif.peak ? "mountain_massif_peak" : "mountain_massif_ridge"
        let mountain = makeAnchoredSprite(name)
        let width = tileW * massif.widthTiles
        mountain.size = CGSize(width: width, height: width * aspect(name))
        mountain.position = IsoLayout.gridToIso(x: massif.x, y: massif.y, tileWidth: tileW, tileHeight: tileH)
        mountain.zPosition = IsoLayout.depth(x: massif.x, y: massif.y, layer: 0.18)
        mountain.name = "worldProp"
        addDropShadow(to: mountain, width: width * 0.55)
        propNode.addChild(mountain)
    }

    private func addPassFraming(map: GameMap) {
        for y in 0..<map.size {
            for x in 0..<map.size {
                let point = GridPoint(x, y)
                guard map.terrain(at: point) == .mountainTrail else { continue }
                let besideMountain = point.neighbors8.contains { map.inBounds($0) && map.terrain(at: $0) == .mountains }
                guard besideMountain, hash(point, salt: 19) % 2 == 0 else { continue }
                let rockName = "rock_\(hash(point, salt: 5) % 4)"
                let rock = makeAnchoredSprite(rockName)
                rock.size = CGSize(width: tileW * 0.62, height: tileW * 0.62 * aspect(rockName))
                let side: CGFloat = hash(point, salt: 8) % 2 == 0 ? 16 : -16
                rock.position = CGPoint(x: tileCenter(point).x + side, y: tileCenter(point).y + 6)
                rock.zPosition = IsoLayout.depth(x: CGFloat(point.x) + 0.5, y: CGFloat(point.y) + 0.5, layer: 0.22)
                rock.name = "worldProp"
                propNode.addChild(rock)
            }
        }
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

    private func makeUnitSprite(id: Int) -> SKNode {
        let sprite = SKNode()
        sprite.name = "unit"
        propNode.addChild(sprite)
        unitSprites[id] = sprite
        return sprite
    }

    private func dressUnit(_ node: SKNode, agent: VisualAgent, textureName: String) {
        let size = unitSize(for: agent, aspect: aspect(textureName.hasSuffix("_base") ? textureName : CharacterRig.baseTextureName(textureName)))
        if CharacterRig.isHumanTexture(textureName) || agent.kind == .carrier || agent.kind == .worker || agent.kind == .hunter || agent.kind == .scout || agent.kind == .soldier || agent.kind == .forester {
            let base = CharacterRig.baseTextureName(textureName)
            if CharacterRig.needsRebuild(node, textureName: base, size: size) {
                node.childNode(withName: "rig")?.removeFromParent()
                node.childNode(withName: "body")?.removeFromParent()
                let rig = CharacterRig.make(textureName: base, size: size)
                node.addChild(rig)
            }
        } else {
            node.childNode(withName: "rig")?.removeFromParent()
            let body = (node.childNode(withName: "body") as? SKSpriteNode) ?? {
                let sprite = SKSpriteNode()
                sprite.name = "body"
                node.addChild(sprite)
                return sprite
            }()
            body.texture = art.texture(textureName)
            body.anchorPoint = art.anchor(textureName)
            body.size = agent.kind == .donkey ? CGSize(width: 54, height: 54 * aspect(textureName)) : size
        }
    }

    private func makeAnchoredSprite(_ name: String) -> SKSpriteNode {
        let sprite = SKSpriteNode(texture: art.texture(name))
        sprite.anchorPoint = art.anchor(name)
        return sprite
    }

    private func groundGrid(for agent: VisualAgent) -> (CGFloat, CGFloat) {
        switch agent.kind {
        case .deer, .rabbit:
            // Wildlife simulation already stores tile-centered coordinates.
            return (CGFloat(agent.x), CGFloat(agent.y))
        case .carrier, .worker, .hunter, .forester, .scout, .soldier, .donkey:
            // Walkers store tile indices; shift onto the same ground plane as trees.
            return (CGFloat(agent.x) + 0.5, CGFloat(agent.y) + 0.5)
        }
    }

    private func unitTextureName(for agent: VisualAgent, frame: Int, walking: Bool) -> String {
        let prefix: String
        switch agent.kind {
        case .carrier: prefix = "unit_carrier"
        case .worker: prefix = "unit_woodcutter"
        case .forester: prefix = "unit_worker"
        case .hunter: prefix = "unit_hunter"
        case .donkey: prefix = "unit_donkey"
        case .scout: prefix = "unit_scout"
        case .soldier: prefix = "unit_swordsman"
        case .deer: prefix = "wildlife_deer"
        case .rabbit: prefix = "wildlife_rabbit"
        }
        if walking {
            return "\(prefix)_walk_\(frame)"
        }
        return "\(prefix)_base"
    }

    private func unitSize(for agent: VisualAgent, aspect: CGFloat) -> CGSize {
        let width: CGFloat
        switch agent.kind {
        case .donkey: width = 58
        case .deer: width = 56
        case .rabbit: width = 30
        case .carrier, .worker, .scout, .soldier, .hunter, .forester: width = 46
        }
        return CGSize(width: width, height: width * aspect)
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
