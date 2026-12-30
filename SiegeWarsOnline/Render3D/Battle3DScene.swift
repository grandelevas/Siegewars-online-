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
        [terrainRoot, waterRoot, natureRoot, buildingRoot, unitRoot, overlayRoot].forEach {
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
        _ = time
        _ = viewSize
    }

    func syncCamera(_ pose: Camera3DMath.Pose, gesturing: Bool) {
        lighting.follow(focus: SCNVector3(Float(pose.focusX), 2, Float(pose.focusZ)), distance: pose.distance)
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
                dragStartWorld = World3D.tileCenter(map: battle.map, tile)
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
                let endWorld = World3D.tileCenter(map: battle.map, endTile)
                let minX = min(startWorld.x, endWorld.x)
                let maxX = max(startWorld.x, endWorld.x)
                let minZ = min(startWorld.z, endWorld.z)
                let maxZ = max(startWorld.z, endWorld.z)
                let ids = battle.units.filter { unit in
                    guard unit.isAttacker, unit.hp > 0 else { return false }
                    let pos = World3D.position(map: battle.map, gridX: unit.x + 0.5, gridY: unit.y + 0.5)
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
        let terrain = Terrain3DBuilder.build(map: battle.map, buildings: [])
        terrain.childNodes.forEach { terrainRoot.addChildNode($0) }
        waterRoot.addChildNode(Water3DBuilder.build(map: battle.map))
        guard library.isReady else { return }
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
            node.position = World3D.position(map: battle.map, gridX: tree.x, gridY: tree.y)
            natureRoot.addChildNode(node)
        }
        for y in battle.deployZoneMinY..<battle.map.size {
            for x in 0..<battle.map.size where battle.map.terrain(at: GridPoint(x, y)) != .water {
                let marker = SCNCylinder(radius: 1.2, height: 0.03)
                marker.firstMaterial?.diffuse.contents = UIColor(red: 0.25, green: 0.45, blue: 0.9, alpha: 0.28)
                let node = SCNNode(geometry: marker)
                node.position = World3D.tileCenter(map: battle.map, GridPoint(x, y), lift: 0.05)
                overlayRoot.addChildNode(node)
            }
        }
    }

    private func refreshBuildings(_ battle: BattleState) {
        let signature = battle.buildings.map { "\($0.id):\($0.hp)" }.joined(separator: "|") + " ready:\(library.isReady) rev:\(library.revision)"
        guard signature != buildingSignature else { return }
        buildingSignature = signature
        buildingRoot.childNodes.forEach { $0.removeFromParentNode() }
        for building in battle.buildings where building.hp > 0 {
            guard let model = library.instantiateStatic("buildings/\(building.kind.rawValue)") else {
                library.requestLoad("buildings/\(building.kind.rawValue)")
                let width = (building.tiles.map(\.x).max() ?? building.origin.x) - building.origin.x + 1
                let height = (building.tiles.map(\.y).max() ?? building.origin.y) - building.origin.y + 1
                let size = GridSize(width, height)
                let box = SCNBox(
                    width: CGFloat(max(size.width, 1)) * CGFloat(Heightfield3D.metersPerTile) * 0.72,
                    height: building.kind == .castle ? 6.4 : 3.2,
                    length: CGFloat(max(size.height, 1)) * CGFloat(Heightfield3D.metersPerTile) * 0.72,
                    chamferRadius: 0.12
                )
                box.firstMaterial?.diffuse.contents = UIColor(red: 0.58, green: 0.46, blue: 0.32, alpha: 1)
                let placeholder = SCNNode(geometry: box)
                placeholder.position = World3D.footprintCenter(map: battle.map, origin: building.origin, size: size)
                placeholder.position.y += building.kind == .castle ? 3.2 : 1.6
                placeholder.castsShadow = true
                buildingRoot.addChildNode(placeholder)
                continue
            }
            let width = (building.tiles.map(\.x).max() ?? building.origin.x) - building.origin.x + 1
            let height = (building.tiles.map(\.y).max() ?? building.origin.y) - building.origin.y + 1
            let size = GridSize(width, height)
            model.position = World3D.footprintCenter(map: battle.map, origin: building.origin, size: size)
            model.eulerAngles.y = Float(building.rotation % 4) * (Float.pi / 2)
            let damage = 1 - Float(building.hp) / Float(max(1, building.maxHP))
            if damage > 0.2 {
                Material3D.prepareLoadedMaterials(
                    on: model,
                    wind: false,
                    tint: UIColor(red: 0.55, green: 0.22, blue: 0.16, alpha: 1)
                )
            }
            buildingRoot.addChildNode(model)
        }
    }

    private func refreshUnits(_ battle: BattleState) {
        var seen = Set<Int>()
        for unit in battle.units where unit.hp > 0 {
            seen.insert(unit.id)
            let node = unitNodes[unit.id] ?? makeUnit(unit)
            unitNodes[unit.id] = node
            node.position = World3D.groundedPosition(
                map: battle.map,
                gridX: unit.x + 0.5,
                gridY: unit.y + 0.5,
                node: node,
                field: cachedField(for: battle.map)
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
                    let ring = SCNTorus(ringRadius: 0.55, pipeRadius: 0.045)
                    ring.firstMaterial?.emission.contents = UIColor(red: 0.95, green: 0.82, blue: 0.28, alpha: 1)
                    let torus = SCNNode(geometry: ring)
                    torus.name = "selectRing"
                    SCNTransaction.begin()
                    SCNTransaction.disableActions = true
                    node.addChildNode(torus)
                    SCNTransaction.commit()
                }
            } else if let ring = node.childNode(withName: "selectRing", recursively: false) {
                SCNTransaction.begin()
                SCNTransaction.disableActions = true
                ring.removeFromParentNode()
                SCNTransaction.commit()
            }
            if !unit.isAttacker {
                Material3D.prepareLoadedMaterials(on: node, wind: false, tint: UIColor(red: 0.85, green: 0.28, blue: 0.22, alpha: 1))
            }
        }
        for (id, node) in unitNodes where !seen.contains(id) {
            node.removeFromParentNode()
            unitNodes.removeValue(forKey: id)
            unitClips.removeValue(forKey: id)
        }
    }

    private func makeUnit(_ unit: BattleUnit) -> SCNNode {
        let node = library.instantiateSkinned("characters/\(unit.kind.rawValue)") ?? SCNNode(geometry: SCNCapsule(capRadius: 0.22, height: 1.5))
        node.name = "battle-unit-\(unit.id)"
        unitRoot.addChildNode(node)
        library.playCharacterClip(unit.kind == .swordsman ? "ShieldIdle" : "CombatIdle", on: node, female: false)
        return node
    }
}
