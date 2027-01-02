import SceneKit
import SiegeWarsCore
import UIKit

@MainActor
final class Battle3DScene: Scene3DWorld {
    let scnScene = SCNScene()
    var sessionProvider: (() -> GameSession?)?
    private let lighting = Lighting3DRig()
    private let library = Model3DLibrary.shared
    private let terrainRoot = SCNNode()
    private let waterRoot = SCNNode()
    private let natureRoot = SCNNode()
    private let buildingRoot = SCNNode()
    private let unitRoot = SCNNode()
    private let overlayRoot = SCNNode()
    private let fogRoot = SCNNode()
    private var fogNode: SCNNode?
    private var fogSignature = ""
    private var mapSeed: UInt64?
    private var buildingSignature = ""
    private var unitNodes: [Int: SCNNode] = [:]
    private var unitClips: [Int: String] = [:]
    private var dragStart: CGPoint?
    private var dragStartWorld: SCNVector3?
    private var pendingFocus: (x: Double, z: Double)?
    private var didCenter = false
    private var heightfield: Heightfield3D.Field?
    private var heightfieldSeed: UInt64?

    var locksOneFingerPan: Bool { true }

    init() {
        lighting.install(in: scnScene)
        [terrainRoot, waterRoot, natureRoot, buildingRoot, unitRoot, overlayRoot, fogRoot].forEach {
            scnScene.rootNode.addChildNode($0)
        }
        terrainRoot.name = "terrain3D"
        Task.detached(priority: .userInitiated) {
            await Model3DLibrary.shared.loadIfNeeded()
        }
    }

    func attach(sessionProvider: @escaping () -> GameSession?) {
        self.sessionProvider = sessionProvider
    }

    func tick(time: TimeInterval, viewSize: CGSize) {
        guard let battle = sessionProvider?()?.engine.battle else { return }
        if library.isReady, natureRoot.childNodes.isEmpty {
            mapSeed = nil
        }
        rebuildIfNeeded(battle)
        if !didCenter {
            didCenter = true
            pendingFocus = preferredFocus()
        }
        refreshBuildings(battle)
        refreshUnits(battle)
        refreshFog(battle)
        _ = time
        _ = viewSize
    }

    func syncCamera(_ pose: Camera3DMath.Pose, gesturing: Bool) {
        lighting.follow(
            focus: SCNVector3(Float(pose.focusX), 2, Float(pose.focusZ)),
            distance: pose.distance,
            gameTime: sessionProvider?()?.state.gameTime ?? 0
        )
        _ = gesturing
    }

    func preferredFocus() -> (x: Double, z: Double) {
        guard let battle = sessionProvider?()?.engine.battle else {
            let mid = Heightfield3D.worldSize(mapSize: Catalog.mapSize) * 0.5
            return (mid, mid)
        }
        if let castle = battle.buildings.first(where: { $0.kind == .castle }) {
            return (
                Heightfield3D.worldX(gridX: Double(castle.origin.x) + 3),
                Heightfield3D.worldZ(gridY: Double(castle.origin.y) + 3)
            )
        }
        let mid = Heightfield3D.worldSize(mapSize: battle.map.size) * 0.5
        return (mid, mid)
    }

    func takePendingFocus() -> (x: Double, z: Double)? {
        let focus = pendingFocus
        pendingFocus = nil
        return focus
    }

    func cameraLookAtY(focusX: Double, focusZ: Double) -> Double {
        guard let battle = sessionProvider?()?.engine.battle else {
            return Heightfield3D.waterLevel
        }
        return cachedField(for: battle.map).height(
            gridX: Heightfield3D.gridX(worldX: focusX),
            gridY: Heightfield3D.gridY(worldZ: focusZ)
        )
    }

    func handleTap(at viewPoint: CGPoint, viewSize: CGSize, pose: Camera3DMath.Pose, lookAtY: Double) {
        guard let session = sessionProvider?(), let battle = session.engine.battle else { return }
        let field = cachedField(for: battle.map)
        guard let hit = Scene3DHit.battle(
            at: viewPoint,
            viewSize: viewSize,
            pose: pose,
            lookAtY: lookAtY,
            battle: battle,
            field: field
        ) else { return }
        if let unitID = hit.battleUnitID,
           let unit = battle.units.first(where: { $0.id == unitID }),
           unit.isAttacker, unit.hp > 0 {
            session.engine.selectBattleUnits([unit.id])
            session.bump()
        } else if let unit = battle.units.first(where: { $0.isAttacker && $0.hp > 0 && Int($0.x.rounded()) == hit.tile.x && Int($0.y.rounded()) == hit.tile.y }) {
            session.engine.selectBattleUnits([unit.id])
            session.bump()
        } else if !battle.selectedIDs.isEmpty {
            session.engine.commandBattle(target: hit.tile)
            session.bump()
        }
    }

    func handleDrag(at viewPoint: CGPoint, viewSize: CGSize, pose: Camera3DMath.Pose, lookAtY: Double, began: Bool, ended: Bool) {
        guard let session = sessionProvider?(), let battle = session.engine.battle else { return }
        let field = cachedField(for: battle.map)
        if began {
            dragStart = viewPoint
            if let tile = Scene3DHit.terrainTile(
                at: viewPoint,
                viewSize: viewSize,
                pose: pose,
                lookAtY: lookAtY,
                map: battle.map,
                field: field
            ) {
                dragStartWorld = World3D.tileCenter(field: field, tile)
            }
            return
        }
        if ended, let start = dragStart {
            let dx = viewPoint.x - start.x
            let dy = viewPoint.y - start.y
            if hypot(dx, dy) > 18, let startWorld = dragStartWorld,
               let endTile = Scene3DHit.terrainTile(
                at: viewPoint,
                viewSize: viewSize,
                pose: pose,
                lookAtY: lookAtY,
                map: battle.map,
                field: field
               ) {
                let endWorld = World3D.tileCenter(field: field, endTile)
                let minX = min(startWorld.x, endWorld.x)
                let maxX = max(startWorld.x, endWorld.x)
                let minZ = min(startWorld.z, endWorld.z)
                let maxZ = max(startWorld.z, endWorld.z)
                let ids = battle.units.filter { unit in
                    guard unit.isAttacker, unit.hp > 0 else { return false }
                    let pos = World3D.position(field: field, gridX: unit.x + 0.5, gridY: unit.y + 0.5)
                    return pos.x >= minX && pos.x <= maxX && pos.z >= minZ && pos.z <= maxZ
                }.map(\.id)
                session.engine.selectBattleUnits(ids)
                session.bump()
            } else {
                handleTap(at: viewPoint, viewSize: viewSize, pose: pose, lookAtY: lookAtY)
            }
            dragStart = nil
            dragStartWorld = nil
        }
    }

    private func cachedField(for map: GameMap) -> Heightfield3D.Field {
        if let heightfield, heightfieldSeed == map.seed, heightfield.mapSize == map.size {
            return heightfield
        }
        let field = Heightfield3D.Field(map: map)
        heightfield = field
        heightfieldSeed = map.seed
        return field
    }

    private func rebuildIfNeeded(_ battle: BattleState) {
        guard mapSeed != battle.map.seed || terrainRoot.childNodes.isEmpty else { return }
        mapSeed = battle.map.seed
        terrainRoot.childNodes.forEach { $0.removeFromParentNode() }
        waterRoot.childNodes.forEach { $0.removeFromParentNode() }
        natureRoot.childNodes.forEach { $0.removeFromParentNode() }
        overlayRoot.childNodes.forEach { $0.removeFromParentNode() }
        let terrain = Terrain3DBuilder.build(map: battle.map, buildings: [])
        terrainRoot.addChildNode(terrain)
        waterRoot.addChildNode(Water3DBuilder.build(map: battle.map))
        fogRoot.childNodes.forEach { $0.removeFromParentNode() }
        let fog = Fog3DOverlay.build(map: battle.map)
        fogRoot.addChildNode(fog)
        fogNode = fog
        fogSignature = ""
        guard library.isReady else { return }
        let field = cachedField(for: battle.map)
        for tree in battle.map.treeEntities {
            let key: String
            if tree.stage == .stump {
                key = "nature/stump"
            } else if tree.species == .oak {
                key = "nature/oak_\(1 + tree.id % 5)"
            } else if tree.species == .spruce {
                key = "nature/spruce_\(1 + tree.id % 2)"
            } else {
                key = "nature/pine_\(1 + tree.id % 4)"
            }
            guard let node = library.instantiateStatic(key) else { continue }
            node.position = World3D.position(field: field, gridX: tree.x, gridY: tree.y)
            node.castsShadow = tree.stage != .sapling
            natureRoot.addChildNode(node)
        }
        overlayRoot.addChildNode(deployOverlay(battle: battle, field: field))
    }

    /// One merged mesh for the deploy zone instead of a cylinder node per tile.
    private func deployOverlay(battle: BattleState, field: Heightfield3D.Field) -> SCNNode {
        var positions: [SCNVector3] = []
        var indices: [UInt32] = []
        let segments = 10
        let radius: Float = 1.2
        for y in battle.deployZoneMinY..<battle.map.size {
            for x in 0..<battle.map.size where battle.map.terrain(at: GridPoint(x, y)) != .water {
                let center = World3D.tileCenter(field: field, GridPoint(x, y), lift: 0.05)
                let base = UInt32(positions.count)
                positions.append(center)
                for segment in 0..<segments {
                    let angle = Float(segment) / Float(segments) * Float.pi * 2
                    positions.append(
                        SCNVector3(
                            center.x + cos(angle) * radius,
                            center.y,
                            center.z + sin(angle) * radius
                        )
                    )
                }
                for segment in 0..<segments {
                    let next = (segment + 1) % segments
                    indices.append(contentsOf: [base, base + 1 + UInt32(segment), base + 1 + UInt32(next)])
                }
            }
        }
        let geometry = SCNGeometry(
            sources: [SCNGeometrySource(vertices: positions)],
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
        )
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(red: 0.25, green: 0.45, blue: 0.9, alpha: 0.28)
        material.lightingModel = .constant
        material.transparency = 0.28
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.name = "deployOverlay"
        node.castsShadow = false
        return node
    }

    private func refreshBuildings(_ battle: BattleState) {
        let signature = battle.buildings.map { building in
            let explored = battle.fog.isExplored(x: Double(building.origin.x) + 0.5, y: Double(building.origin.y) + 0.5) || battle.scoutReveal.contains(building.id)
            let visible = battle.fog.isVisible(x: Double(building.origin.x) + 0.5, y: Double(building.origin.y) + 0.5)
            return "\(building.id):\(building.hp):\(explored):\(visible)"
        }.joined(separator: "|") + " ready:\(library.isReady) rev:\(library.revision)"
        guard signature != buildingSignature else { return }
        buildingSignature = signature
        buildingRoot.childNodes.forEach { $0.removeFromParentNode() }
        for building in battle.buildings where building.hp > 0 {
            let explored = battle.fog.isExplored(x: Double(building.origin.x) + 0.5, y: Double(building.origin.y) + 0.5) || battle.scoutReveal.contains(building.id)
            guard explored else { continue }
            let width = (building.tiles.map(\.x).max() ?? building.origin.x) - building.origin.x + 1
            let height = (building.tiles.map(\.y).max() ?? building.origin.y) - building.origin.y + 1
            let size = GridSize(width, height)
            if building.kind == .wall {
                let connections = WallLink.neighbors(at: building.origin, occupancy: WallMesh3D.occupancy(from: battle.buildings))
                let wall = WallMesh3D.makeWallNode(library: library, connections: connections)
                wall.position = World3D.footprintCenter(field: cachedField(for: battle.map), origin: building.origin, size: size)
                if !battle.fog.isVisible(x: Double(building.origin.x) + 0.5, y: Double(building.origin.y) + 0.5) {
                    wall.opacity = 0.55
                }
                GroundMarkers3D.attachContactShadow(to: wall, radius: 1.3, y: 0.05)
                buildingRoot.addChildNode(wall)
                continue
            }
            if building.kind == .defenseTower {
                let tower = SCNNode()
                if let model = library.instantiateStatic("buildings/defenseTower") {
                    tower.addChildNode(model)
                } else {
                    library.requestLoad("buildings/defenseTower")
                }
                let faces = WallLink.towerFaceConnections(
                    origin: building.origin,
                    size: size,
                    occupancy: WallMesh3D.occupancy(from: battle.buildings)
                )
                tower.addChildNode(WallMesh3D.makeTowerConnectors(library: library, faces: faces))
                tower.position = World3D.footprintCenter(field: cachedField(for: battle.map), origin: building.origin, size: size)
                if !battle.fog.isVisible(x: Double(building.origin.x) + 0.5, y: Double(building.origin.y) + 0.5) {
                    tower.opacity = 0.55
                }
                GroundMarkers3D.attachContactShadow(to: tower, radius: 1.6, y: 0.05)
                buildingRoot.addChildNode(tower)
                continue
            }
            guard let model = library.instantiateStatic("buildings/\(building.kind.rawValue)") else {
                library.requestLoad("buildings/\(building.kind.rawValue)")
                let box = SCNBox(
                    width: CGFloat(max(size.width, 1)) * CGFloat(Heightfield3D.metersPerTile) * 0.72,
                    height: building.kind == .castle ? 6.4 : 3.2,
                    length: CGFloat(max(size.height, 1)) * CGFloat(Heightfield3D.metersPerTile) * 0.72,
                    chamferRadius: 0.12
                )
                box.firstMaterial?.diffuse.contents = UIColor(red: 0.58, green: 0.46, blue: 0.32, alpha: 1)
                let placeholder = SCNNode(geometry: box)
                placeholder.position = World3D.footprintCenter(field: cachedField(for: battle.map), origin: building.origin, size: size)
                placeholder.position.y += building.kind == .castle ? 3.2 : 1.6
                placeholder.castsShadow = true
                if !battle.fog.isVisible(x: Double(building.origin.x) + 0.5, y: Double(building.origin.y) + 0.5) {
                    placeholder.opacity = 0.55
                }
                GroundMarkers3D.attachContactShadow(to: placeholder, radius: 1.6, y: -1.5)
                buildingRoot.addChildNode(placeholder)
                continue
            }
            model.position = World3D.footprintCenter(field: cachedField(for: battle.map), origin: building.origin, size: size)
            model.eulerAngles.y = Float(building.rotation % 4) * (Float.pi / 2)
            let damage = 1 - Float(building.hp) / Float(max(1, building.maxHP))
            if damage > 0.2 {
                Material3D.prepareLoadedMaterials(
                    on: model,
                    wind: false,
                    tint: UIColor(red: 0.55, green: 0.22, blue: 0.16, alpha: 1)
                )
            }
            if !battle.fog.isVisible(x: Double(building.origin.x) + 0.5, y: Double(building.origin.y) + 0.5) {
                model.opacity = 0.55
            }
            GroundMarkers3D.attachContactShadow(to: model, radius: CGFloat(max(size.width, size.height)) * 1.3, y: 0.05)
            BuildingLevel3D.decorate(model, kind: building.kind, level: building.level, footprint: size)
            buildingRoot.addChildNode(model)
        }
    }

    private func refreshUnits(_ battle: BattleState) {
        var seen = Set<Int>()
        let field = cachedField(for: battle.map)
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        for unit in battle.units where unit.hp > 0 {
            if !unit.isAttacker && !battle.fog.isVisible(x: unit.x, y: unit.y) {
                continue
            }
            seen.insert(unit.id)
            let node = resolvedUnit(unit)
            unitNodes[unit.id] = node
            node.position = World3D.groundedPosition(
                map: battle.map,
                gridX: unit.x + 0.5,
                gridY: unit.y + 0.5,
                node: node,
                field: field
            )
            node.eulerAngles.y = World3D.yawFacing(dx: cos(unit.facing), dy: sin(unit.facing))
            let moving = unit.destX != nil || unit.destY != nil
            let clip: String
            if unit.attackCooldown > 0.55 {
                switch unit.kind {
                case .swordsman: clip = "SwordAttack"
                case .spearman: clip = "SpearThrust"
                case .archer: clip = "BowShoot"
                }
            } else if moving {
                clip = "Walk"
            } else {
                clip = unit.kind == .swordsman ? "ShieldIdle" : "CombatIdle"
            }
            let tiles = unit.kind == .archer ? Catalog.battleArcherSpeed : Catalog.battleMeleeSpeed
            let speed = clip == "Walk" ? CGFloat(Catalog.walkPlaybackSpeed(tilesPerSecond: tiles)) : 1
            library.playCharacterClip(clip, on: node, female: false, speed: speed)
            unitClips[unit.id] = clip
            if unit.selected {
                if node.childNode(withName: "selectRing", recursively: false) == nil {
                    let torus = GroundMarkers3D.selectionRing(radius: 0.7)
                    torus.name = "selectRing"
                    torus.position.y = 0.05
                    node.addChildNode(torus)
                }
            } else if let ring = node.childNode(withName: "selectRing", recursively: false) {
                ring.removeFromParentNode()
            }
        }
        for (id, node) in unitNodes where !seen.contains(id) {
            node.removeFromParentNode()
            unitNodes.removeValue(forKey: id)
            unitClips.removeValue(forKey: id)
        }
        SCNTransaction.commit()
    }

    private func resolvedUnit(_ unit: BattleUnit) -> SCNNode {
        if let existing = unitNodes[unit.id], !library.isFallbackPerson(existing) {
            return existing
        }
        unitNodes[unit.id]?.removeFromParentNode()
        return makeUnit(unit)
    }

    private func makeUnit(_ unit: BattleUnit) -> SCNNode {
        let node: SCNNode
        if let skinned = library.instantiateSkinned("characters/\(unit.kind.rawValue)") {
            node = skinned
        } else {
            node = SCNNode(geometry: SCNCapsule(capRadius: 0.22, height: 1.5))
            library.markFallbackPerson(node)
        }
        node.name = "battle-unit-\(unit.id)"
        if !unit.isAttacker {
            Material3D.prepareLoadedMaterials(on: node, wind: false, tint: UIColor(red: 0.85, green: 0.28, blue: 0.22, alpha: 1))
        }
        GroundMarkers3D.attachContactShadow(to: node, radius: 0.58, y: 0.03)
        unitRoot.addChildNode(node)
        library.playCharacterClip(unit.kind == .swordsman ? "ShieldIdle" : "CombatIdle", on: node, female: false)
        return node
    }

    private func refreshFog(_ battle: BattleState) {
        let signature = "\(battle.fog.contentHash)"
        guard signature != fogSignature, let fogNode else { return }
        fogSignature = signature
        Fog3DOverlay.apply(battle.fog, to: fogNode)
    }
}
