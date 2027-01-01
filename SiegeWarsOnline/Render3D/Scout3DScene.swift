import SceneKit
import SiegeWarsCore
import UIKit

@MainActor
final class Scout3DScene: Scene3DWorld {
    let scnScene = SCNScene()
    var sessionProvider: (() -> GameSession?)?
    private let lighting = Lighting3DRig()
    private let library = Model3DLibrary.shared
    private let terrainRoot = SCNNode()
    private let waterRoot = SCNNode()
    private let natureRoot = SCNNode()
    private let buildingRoot = SCNNode()
    private let unitRoot = SCNNode()
    private let fogRoot = SCNNode()
    private var mapSeed: UInt64?
    private var fogNode: SCNNode?
    private var fogSignature = ""
    private var buildingSignature = ""
    private var unitNodes: [Int: SCNNode] = [:]
    private var pendingFocus: (x: Double, z: Double)?
    private var lastTick: TimeInterval = 0
    private var heightfield: Heightfield3D.Field?
    private var heightfieldSeed: UInt64?

    var locksOneFingerPan: Bool { false }
    var followsFocus: Bool { true }

    init() {
        lighting.install(in: scnScene)
        [terrainRoot, waterRoot, natureRoot, buildingRoot, unitRoot, fogRoot].forEach {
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
        guard let session = sessionProvider?(), var scout = session.engine.scout else { return }
        let dt = lastTick > 0 ? min(1.0 / 20.0, time - lastTick) : 1.0 / 60.0
        lastTick = time
        session.engine.steerScout(
            stickX: session.scoutStickX,
            stickY: session.scoutStickY,
            yaw: session.scoutCameraYaw,
            dt: dt
        )
        scout = session.engine.scout ?? scout
        rebuildIfNeeded(scout)
        refreshBuildings(scout)
        refreshUnits(scout)
        refreshFog(scout)
        if session.pendingCameraTile == nil, Date() >= session.cameraOverrideUntil {
            pendingFocus = (
                Heightfield3D.worldX(gridX: scout.x + 0.5),
                Heightfield3D.worldZ(gridY: scout.y + 0.5)
            )
        }
        _ = viewSize
    }

    func syncCamera(_ pose: Camera3DMath.Pose, gesturing: Bool) {
        lighting.follow(
            focus: SCNVector3(Float(pose.focusX), 2, Float(pose.focusZ)),
            distance: pose.distance,
            gameTime: sessionProvider?()?.state.gameTime ?? 0
        )
        sessionProvider?()?.scoutCameraYaw = pose.yaw
        _ = gesturing
    }

    func preferredFocus() -> (x: Double, z: Double) {
        guard let scout = sessionProvider?()?.engine.scout else {
            let mid = Heightfield3D.worldSize(mapSize: Catalog.mapSize) * 0.5
            return (mid, mid)
        }
        return (
            Heightfield3D.worldX(gridX: scout.x + 0.5),
            Heightfield3D.worldZ(gridY: scout.y + 0.5)
        )
    }

    func takePendingFocus() -> (x: Double, z: Double)? {
        let focus = pendingFocus
        pendingFocus = nil
        return focus
    }

    func cameraLookAtY(focusX: Double, focusZ: Double) -> Double {
        guard let scout = sessionProvider?()?.engine.scout else {
            return Heightfield3D.waterLevel
        }
        if heightfield == nil || heightfieldSeed != scout.opponent.map.seed {
            heightfield = Heightfield3D.Field(map: scout.opponent.map)
            heightfieldSeed = scout.opponent.map.seed
        }
        return heightfield?.height(
            gridX: Heightfield3D.gridX(worldX: focusX),
            gridY: Heightfield3D.gridY(worldZ: focusZ)
        ) ?? Heightfield3D.waterLevel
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

    func handleTap(at viewPoint: CGPoint, viewSize: CGSize, pose: Camera3DMath.Pose, lookAtY: Double) {
        _ = viewPoint
        _ = viewSize
        _ = pose
        _ = lookAtY
    }

    func handleDrag(at viewPoint: CGPoint, viewSize: CGSize, pose: Camera3DMath.Pose, lookAtY: Double, began: Bool, ended: Bool) {
        _ = viewPoint
        _ = viewSize
        _ = pose
        _ = lookAtY
        _ = began
        _ = ended
    }

    private func rebuildIfNeeded(_ scout: ScoutState) {
        let map = scout.opponent.map
        guard mapSeed != map.seed || terrainRoot.childNodes.isEmpty else { return }
        mapSeed = map.seed
        terrainRoot.childNodes.forEach { $0.removeFromParentNode() }
        waterRoot.childNodes.forEach { $0.removeFromParentNode() }
        natureRoot.childNodes.forEach { $0.removeFromParentNode() }
        fogRoot.childNodes.forEach { $0.removeFromParentNode() }
        let terrain = Terrain3DBuilder.build(map: map, buildings: scout.opponent.buildings)
        terrainRoot.addChildNode(terrain)
        waterRoot.addChildNode(Water3DBuilder.build(map: map))
        let fog = Fog3DOverlay.build(map: map)
        fogRoot.addChildNode(fog)
        fogNode = fog
        fogSignature = ""
        buildingSignature = ""
        heightfield = Heightfield3D.Field(map: map)
        heightfieldSeed = map.seed
        guard library.isReady else { return }
        for tree in map.treeEntities {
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
            node.position = World3D.position(map: map, gridX: tree.x, gridY: tree.y)
            natureRoot.addChildNode(node)
        }
    }

    private func refreshBuildings(_ scout: ScoutState) {
        let signature = scout.opponent.buildings.map { building in
            let explored = scout.fog.isExplored(x: Double(building.center.x) + 0.5, y: Double(building.center.y) + 0.5)
            return "\(building.id):\(explored):\(scout.markedBuildingIDs.contains(building.id))"
        }.joined(separator: "|") + " ready:\(library.isReady) rev:\(library.revision)"
        guard signature != buildingSignature else { return }
        buildingSignature = signature
        buildingRoot.childNodes.forEach { $0.removeFromParentNode() }
        let map = scout.opponent.map
        for building in scout.opponent.buildings {
            let explored = scout.fog.isExplored(x: Double(building.center.x) + 0.5, y: Double(building.center.y) + 0.5)
            guard explored else { continue }
            let width = (building.tiles.map(\.x).max() ?? building.origin.x) - building.origin.x + 1
            let height = (building.tiles.map(\.y).max() ?? building.origin.y) - building.origin.y + 1
            let size = GridSize(width, height)
            let node: SCNNode
            if building.kind == .wall {
                let connections = WallLink.neighbors(
                    at: building.origin,
                    occupancy: WallMesh3D.occupancy(from: scout.opponent.buildings)
                )
                node = WallMesh3D.makeWallNode(library: library, connections: connections)
            } else if building.kind == .defenseTower {
                let tower = SCNNode()
                if let model = library.instantiateStatic("buildings/defenseTower") {
                    tower.addChildNode(model)
                } else {
                    library.requestLoad("buildings/defenseTower")
                }
                let faces = WallLink.towerFaceConnections(
                    origin: building.origin,
                    size: size,
                    occupancy: WallMesh3D.occupancy(from: scout.opponent.buildings)
                )
                tower.addChildNode(WallMesh3D.makeTowerConnectors(library: library, faces: faces))
                node = tower
            } else if let model = library.instantiateStatic("buildings/\(building.kind.rawValue)") {
                node = model
                node.eulerAngles.y = Float(building.rotation % 4) * (Float.pi / 2)
            } else {
                library.requestLoad("buildings/\(building.kind.rawValue)")
                let box = SCNBox(
                    width: CGFloat(max(size.width, 1)) * CGFloat(Heightfield3D.metersPerTile) * 0.72,
                    height: building.kind == .castle ? 6.4 : 3.2,
                    length: CGFloat(max(size.height, 1)) * CGFloat(Heightfield3D.metersPerTile) * 0.72,
                    chamferRadius: 0.12
                )
                box.firstMaterial?.diffuse.contents = UIColor(red: 0.58, green: 0.46, blue: 0.32, alpha: 1)
                node = SCNNode(geometry: box)
                node.position.y += building.kind == .castle ? 3.2 : 1.6
                node.eulerAngles.y = Float(building.rotation % 4) * (Float.pi / 2)
            }
            node.position = World3D.footprintCenter(map: map, origin: building.origin, size: size)
            if !scout.fog.isVisible(x: Double(building.center.x) + 0.5, y: Double(building.center.y) + 0.5) {
                node.opacity = 0.55
            }
            if scout.markedBuildingIDs.contains(building.id) {
                let ring = SCNTorus(ringRadius: 1.4, pipeRadius: 0.08)
                ring.firstMaterial?.emission.contents = UIColor(red: 0.95, green: 0.82, blue: 0.28, alpha: 1)
                let marker = SCNNode(geometry: ring)
                marker.position.y = 0.2
                node.addChildNode(marker)
            }
            GroundMarkers3D.attachContactShadow(to: node, radius: CGFloat(max(size.width, size.height)) * 1.2, y: 0.05)
            if building.kind != .wall {
                BuildingLevel3D.decorate(node, kind: building.kind, level: building.level, footprint: size)
            }
            buildingRoot.addChildNode(node)
        }
    }

    private func refreshUnits(_ scout: ScoutState) {
        var seen = Set<Int>()
        let map = scout.opponent.map
        let scoutID = 1
        seen.insert(scoutID)
        let scoutNode = resolvedScoutNode()
        unitNodes[scoutID] = scoutNode
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        scoutNode.position = World3D.groundedPosition(
            map: map,
            gridX: scout.x + 0.5,
            gridY: scout.y + 0.5,
            node: scoutNode,
            field: cachedField(for: map)
        )
        scoutNode.eulerAngles.y = World3D.yawFacing(dx: cos(scout.facing), dy: sin(scout.facing))
        scoutNode.opacity = scout.hiddenInForest || scout.stealth ? 0.55 : 1
        SCNTransaction.commit()
        let scoutSpeed = scout.stealth ? Catalog.scoutStealthSpeed : Catalog.scoutWalkSpeed
        let stickX = sessionProvider?()?.scoutStickX ?? 0
        let stickY = sessionProvider?()?.scoutStickY ?? 0
        let moving = hypot(stickX, stickY) > 0.08
        let scoutClip: String
        if scout.stealth {
            scoutClip = moving ? "CrouchWalk" : "CrouchIdle"
        } else {
            scoutClip = moving ? "Walk" : "Idle"
        }
        library.playCharacterClip(
            scoutClip,
            on: scoutNode,
            female: false,
            speed: moving ? CGFloat(Catalog.walkPlaybackSpeed(tilesPerSecond: scoutSpeed)) : 1
        )

        for patrol in ScoutEngine.patrols(state: scout) {
            let visible = scout.fog.isVisible(x: patrol.x, y: patrol.y)
            guard visible else { continue }
            let pid = 1000 + patrol.id
            seen.insert(pid)
            let node = resolvedPatrolNode(kind: patrol.kind, id: pid)
            unitNodes[pid] = node
            SCNTransaction.begin()
            SCNTransaction.disableActions = true
            node.position = World3D.groundedPosition(
                map: map,
                gridX: patrol.x + 0.5,
                gridY: patrol.y + 0.5,
                node: node,
                field: cachedField(for: map)
            )
            node.eulerAngles.y = World3D.yawFacing(dx: cos(patrol.facing), dy: sin(patrol.facing))
            SCNTransaction.commit()
            library.playCharacterClip(
                "Walk",
                on: node,
                female: false,
                speed: CGFloat(Catalog.walkPlaybackSpeed(tilesPerSecond: Catalog.soldierWalkSpeed))
            )
        }

        for (id, node) in unitNodes where !seen.contains(id) {
            node.removeFromParentNode()
            unitNodes.removeValue(forKey: id)
        }
    }

    private func refreshFog(_ scout: ScoutState) {
        let signature = "\(scout.fog.visibleCount):\(scout.fog.exploredCount):\(Int(scout.x * 4)):\(Int(scout.y * 4))"
        guard signature != fogSignature, let fogNode else { return }
        fogSignature = signature
        Fog3DOverlay.apply(scout.fog, to: fogNode)
    }

    private func resolvedScoutNode() -> SCNNode {
        if let existing = unitNodes[1], !library.isFallbackPerson(existing) {
            return existing
        }
        unitNodes[1]?.removeFromParentNode()
        return makeScoutNode()
    }

    private func resolvedPatrolNode(kind: UnitKind, id: Int) -> SCNNode {
        if let existing = unitNodes[id], !library.isFallbackPerson(existing) {
            return existing
        }
        unitNodes[id]?.removeFromParentNode()
        return makePatrolNode(kind: kind, id: id)
    }

    private func makeScoutNode() -> SCNNode {
        let node = library.instantiateSkinned("characters/scout") ?? fallbackPerson()
        node.name = "scout-unit"
        GroundMarkers3D.attachContactShadow(to: node, radius: 0.55, y: 0.03)
        unitRoot.addChildNode(node)
        return node
    }

    private func makePatrolNode(kind: UnitKind, id: Int) -> SCNNode {
        let node = library.instantiateSkinned("characters/\(kind.rawValue)") ?? fallbackPerson()
        node.name = "patrol-\(id)"
        Material3D.prepareLoadedMaterials(on: node, wind: false, tint: UIColor(red: 0.85, green: 0.28, blue: 0.22, alpha: 1))
        GroundMarkers3D.attachContactShadow(to: node, radius: 0.55, y: 0.03)
        unitRoot.addChildNode(node)
        return node
    }

    private func fallbackPerson() -> SCNNode {
        let capsule = SCNCapsule(capRadius: 0.22, height: 1.5)
        capsule.firstMaterial?.diffuse.contents = UIColor(red: 0.45, green: 0.32, blue: 0.22, alpha: 1)
        let node = SCNNode(geometry: capsule)
        node.position.y = 0.75
        library.markFallbackPerson(node)
        return node
    }
}
