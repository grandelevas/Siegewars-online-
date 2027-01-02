import SceneKit
import SiegeWarsCore
import UIKit

@MainActor
final class Castle3DScene: Scene3DWorld {
    let scnScene = SCNScene()
    var sessionProvider: (() -> GameSession?)?
    private let lighting = Lighting3DRig()
    private let library = Model3DLibrary.shared
    private let terrainRoot = SCNNode()
    private let waterRoot = SCNNode()
    private let natureRoot = SCNNode()
    private let wheatRoot = SCNNode()
    private let buildingRoot = SCNNode()
    private let unitRoot = SCNNode()
    private let overlayRoot = SCNNode()
    private let depositHighlightRoot = SCNNode()
    private let ghostRoot = SCNNode()
    private let wallGhostRoot = SCNNode()
    private let statusRoot = SCNNode()
    private let markerRoot = SCNNode()
    private var wallGhostPool: [SCNNode] = []
    private var wallGhostSignature = ""
    private var lastBuildingDragTile: GridPoint?
    private var depositHighlightKind: BuildingKind?
    private var depositHighlightSeed: UInt64?
    private var cachedGhostNode: SCNNode?
    private var cachedGhostKind: BuildingKind?
    private var cachedGhostRotation = -1
    private var cachedGhostValid: Bool?
    private var cachedGhostOrigin: GridPoint?
    private var cachedGhostMarkerColor: UIColor?
    private var ghostMarkerPool: [SCNNode] = []
    private var mapSeed: UInt64?
    private var treeSignature = ""
    private var buildingSignature = ""
    private var buildingNodes: [Int: SCNNode] = [:]
    private var buildingNodeSignatures: [Int: String] = [:]
    private var overlaySignature = ""
    private var statusSignature = ""
    private var markerSignature = ""
    private var pathSignature = ""
    private var wheatSignature = ""
    private var wheatStages: [Int: WheatStage] = [:]
    private var lastPathBakeAt = Date.distantPast
    private var modelsReady = false
    private var unitNodes: [Int: SCNNode] = [:]
    private var unitClips: [Int: String] = [:]
    private var unitMotion: [Int: (x: Double, y: Double, time: TimeInterval)] = [:]
    private var unitMinY: [Int: Float] = [:]
    private var lastCullTime: TimeInterval = 0
    private var pendingFocus: (x: Double, z: Double)?
    private var centeredOnCastle = false
    private var heightfield: Heightfield3D.Field?
    private var heightfieldSeed: UInt64?
    private var cullTile = GridPoint(50, 50)

    var locksOneFingerPan: Bool { false }

    func capturesBuildingDrag(at viewPoint: CGPoint, viewSize: CGSize, pose: Camera3DMath.Pose, lookAtY: Double) -> Bool {
        guard let session = sessionProvider?() else { return false }
        let field = cachedField(for: session.state.map)
        if session.placingKind == .wall {
            return true
        }
        if ghostIsActive(session), hitsGhost(session: session, at: viewPoint, viewSize: viewSize, pose: pose, lookAtY: lookAtY, field: field) {
            return true
        }
        if session.layoutEditMode {
            guard let hit = Scene3DHit.village(
                at: viewPoint,
                viewSize: viewSize,
                pose: pose,
                lookAtY: lookAtY,
                state: session.state,
                field: field
            ) else { return false }
            return hit.buildingID != nil
        }
        return false
    }

    init() {
        lighting.install(in: scnScene)
        [terrainRoot, waterRoot, natureRoot, wheatRoot, buildingRoot, unitRoot, overlayRoot, depositHighlightRoot, ghostRoot, wallGhostRoot, statusRoot, markerRoot].forEach {
            scnScene.rootNode.addChildNode($0)
        }
        depositHighlightRoot.name = "depositHighlightRoot"
        ghostRoot.name = "ghostRoot"
        wallGhostRoot.name = "wallGhostRoot"
        terrainRoot.name = "terrain3D"
        Task.detached(priority: .userInitiated) { [weak self] in
            await Model3DLibrary.shared.loadIfNeeded()
            await MainActor.run {
                self?.modelsReady = Model3DLibrary.shared.isReady
                self?.treeSignature = ""
                self?.buildingSignature = ""
            }
        }
    }

    func attach(sessionProvider: @escaping () -> GameSession?) {
        self.sessionProvider = sessionProvider
    }

    func tick(time: TimeInterval, viewSize: CGSize) {
        guard let session = sessionProvider?() else { return }
        if library.isReady { modelsReady = true }
        if session.isSkippingTime || session.isCatchingUp {
            _ = viewSize
            return
        }
        rebuildWorldIfNeeded(session)
        refreshWheat(session)
        recenterOnVillageIfNeeded(session)
        refreshBuildings(session, time: time)
        refreshUnits(session, time: time)
        refreshDepositHighlights(session)
        refreshOverlay(session)
        refreshBuildingGhost(session)
        refreshWallLineGhost(session)
        refreshStatusOverlays(session)
        refreshGroundMarkers(session)
        followGroundMarkers(session)
        spinAnimatedParts(time: time)
        if time - lastCullTime >= 0.12 {
            lastCullTime = time
            cullAndPause(session)
        }
        if session.state.phase == .mapSelect && session.previewOrigin == nil {
            session.beginCastlePreviewIfNeeded()
        }
        _ = viewSize
    }

    func cameraFocus(for session: GameSession) -> SCNVector3 {
        World3D.position(
            field: cachedField(for: session.state.map),
            gridX: Double(session.cameraCenterTile.x) + 0.5,
            gridY: Double(session.cameraCenterTile.y) + 0.5
        )
    }

    func preferredFocus() -> (x: Double, z: Double) {
        guard let session = sessionProvider?() else {
            let mid = Heightfield3D.worldSize(mapSize: Catalog.mapSize) * 0.5
            return (mid, mid)
        }
        if let castle = session.state.buildings.first(where: { $0.kind == .castle }) {
            return (
                Heightfield3D.worldX(gridX: Double(castle.center.x) + 0.5),
                Heightfield3D.worldZ(gridY: Double(castle.center.y) + 0.5)
            )
        }
        return (
            Heightfield3D.worldX(gridX: Double(session.cameraCenterTile.x) + 0.5),
            Heightfield3D.worldZ(gridY: Double(session.cameraCenterTile.y) + 0.5)
        )
    }

    func takePendingFocus() -> (x: Double, z: Double)? {
        let focus = pendingFocus
        pendingFocus = nil
        return focus
    }

    func cameraLookAtY(focusX: Double, focusZ: Double) -> Double {
        guard let session = sessionProvider?() else {
            return Heightfield3D.waterLevel
        }
        let field = cachedField(for: session.state.map)
        return field.height(
            gridX: Heightfield3D.gridX(worldX: focusX),
            gridY: Heightfield3D.gridY(worldZ: focusZ)
        )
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

    private func recenterOnVillageIfNeeded(_ session: GameSession) {
        guard let castle = session.state.buildings.first(where: { $0.kind == .castle }) else {
            centeredOnCastle = false
            return
        }
        guard !centeredOnCastle else { return }
        centeredOnCastle = true
        pendingFocus = (
            Heightfield3D.worldX(gridX: Double(castle.center.x) + 0.5),
            Heightfield3D.worldZ(gridY: Double(castle.center.y) + 0.5)
        )
        session.cameraCenterTile = castle.center
    }

    func updateCameraCenter(_ pose: Camera3DMath.Pose, session: GameSession, gesturing: Bool) {
        let tile = Heightfield3D.tile(containingWorldX: pose.focusX, z: pose.focusZ, mapSize: session.state.map.size)
        cullTile = tile
        if !gesturing, tile != session.cameraCenterTile {
            session.cameraCenterTile = tile
        }
        lighting.follow(focus: SCNVector3(Float(pose.focusX), 2, Float(pose.focusZ)), distance: pose.distance, gameTime: session.state.gameTime)
    }

    func handleTap(at viewPoint: CGPoint, viewSize: CGSize, pose: Camera3DMath.Pose, lookAtY: Double) {
        guard let session = sessionProvider?() else { return }
        let field = cachedField(for: session.state.map)
        if session.layoutEditMode {
            guard let hit = Scene3DHit.village(
                at: viewPoint,
                viewSize: viewSize,
                pose: pose,
                lookAtY: lookAtY,
                state: session.state,
                field: field
            ) else { return }
            session.tapTile(hit.tile)
            return
        }
        if session.placingKind == .wall {
            guard let tile = Scene3DHit.terrainTile(
                at: viewPoint,
                viewSize: viewSize,
                pose: pose,
                lookAtY: lookAtY,
                map: session.state.map,
                field: field
            ) else { return }
            session.tapWallLine(tile)
            return
        }
        if ghostIsActive(session) {
            return
        }
        guard let hit = Scene3DHit.village(
            at: viewPoint,
            viewSize: viewSize,
            pose: pose,
            lookAtY: lookAtY,
            state: session.state,
            field: field
        ) else { return }
        session.tapTile(hit.tile)
    }

    func handleDrag(at viewPoint: CGPoint, viewSize: CGSize, pose: Camera3DMath.Pose, lookAtY: Double, began: Bool, ended: Bool) {
        guard let session = sessionProvider?() else { return }
        let field = cachedField(for: session.state.map)
        guard let tile = Scene3DHit.terrainTile(
            at: viewPoint,
            viewSize: viewSize,
            pose: pose,
            lookAtY: lookAtY,
            map: session.state.map,
            field: field
        ) else { return }
        if began {
            lastBuildingDragTile = tile
            var hitID: Int?
            if session.layoutEditMode {
                hitID = Scene3DHit.village(
                    at: viewPoint,
                    viewSize: viewSize,
                    pose: pose,
                    lookAtY: lookAtY,
                    state: session.state,
                    field: field
                )?.buildingID
            }
            session.beginBuildingDrag(fingerTile: tile, hitBuildingID: hitID)
            refreshPlacementPreview(session)
        } else if ended {
            if lastBuildingDragTile != tile {
                session.dragBuilding(to: tile)
            }
            lastBuildingDragTile = nil
            session.endBuildingDrag()
            refreshPlacementPreview(session)
        } else {
            if lastBuildingDragTile == tile {
                return
            }
            lastBuildingDragTile = tile
            session.dragBuilding(to: tile)
            refreshPlacementPreview(session)
        }
    }

    /// Moves the ghost on the gesture thread so placement never waits for a
    /// SwiftUI `revision` publish or the next SceneKit tick.
    private func refreshPlacementPreview(_ session: GameSession) {
        refreshBuildingGhost(session)
        refreshWallLineGhost(session)
    }

    private func hitsGhost(
        session: GameSession,
        at viewPoint: CGPoint,
        viewSize: CGSize,
        pose: Camera3DMath.Pose,
        lookAtY: Double,
        field: Heightfield3D.Field
    ) -> Bool {
        guard let origin = session.previewOrigin else { return false }
        let kind: BuildingKind
        let rotation: Int
        if session.layoutEditMode, let building = session.relocatingBuilding {
            kind = building.kind
            rotation = session.relocatingRotation
        } else if let placing = session.placingKind ?? (session.state.phase == .mapSelect ? .castle : nil) {
            kind = placing
            rotation = placing == .castle ? 0 : session.placingRotation
        } else {
            return false
        }
        let size = Catalog.definition(for: kind).footprint.rotated(rotation)
        if MapPicking.hitsBuildingVolume(
            viewX: Double(viewPoint.x),
            viewY: Double(viewPoint.y),
            viewWidth: Double(viewSize.width),
            viewHeight: Double(viewSize.height),
            pose: pose,
            focusY: lookAtY,
            origin: origin,
            size: size,
            kind: kind,
            field: field
        ) {
            return true
        }
        if let tile = Scene3DHit.terrainTile(
            at: viewPoint,
            viewSize: viewSize,
            pose: pose,
            lookAtY: lookAtY,
            map: session.state.map,
            field: field
        ) {
            return session.ghostContains(tile: tile)
        }
        return false
    }

    func syncCamera(_ pose: Camera3DMath.Pose, gesturing: Bool) {
        guard let session = sessionProvider?() else { return }
        updateCameraCenter(pose, session: session, gesturing: gesturing)
    }

    private func rebuildWorldIfNeeded(_ session: GameSession) {
        let map = session.state.map
        let signature = Self.treeVisualSignature(map)
        let pathSig = DesirePaths.visualSignature(session.state)
            + "|" + session.state.wheatPatches.map { "\($0.tile.x),\($0.tile.y)" }.joined(separator: ",")
        if mapSeed != map.seed || terrainRoot.childNodes.isEmpty {
            mapSeed = map.seed
            terrainRoot.childNodes.forEach { $0.removeFromParentNode() }
            waterRoot.childNodes.forEach { $0.removeFromParentNode() }
            let terrain = Terrain3DBuilder.build(map: map, buildings: session.state.buildings, state: session.state)
            terrainRoot.addChildNode(terrain)
            waterRoot.addChildNode(Water3DBuilder.build(map: map))
            pathSignature = pathSig
            lastPathBakeAt = Date()
            treeSignature = ""
        } else if pathSig != pathSignature, Date().timeIntervalSince(lastPathBakeAt) >= 0.45 {
            pathSignature = pathSig
            lastPathBakeAt = Date()
            if let built = terrainRoot.childNode(withName: "terrain3D", recursively: false) {
                Terrain3DBuilder.refreshPaths(on: built, map: map, buildings: session.state.buildings, state: session.state)
            } else {
                Terrain3DBuilder.refreshPaths(on: terrainRoot, map: map, buildings: session.state.buildings, state: session.state)
            }
        }
        if modelsReady, signature != treeSignature || natureRoot.childNodes.isEmpty {
            rebuildNature(session)
        }
    }

    private func rebuildNature(_ session: GameSession) {
        natureRoot.childNodes.forEach { $0.removeFromParentNode() }
        let map = session.state.map
        treeSignature = Self.treeVisualSignature(map)
        guard library.isReady else { return }
        let field = cachedField(for: map)

        for tree in map.treeEntities {
            if let node = makeTree(tree) {
                node.position = World3D.position(field: field, gridX: tree.x, gridY: tree.y)
                node.name = "tree-\(tree.id)"
                node.setValue(tree.stage == .sapling, forKey: "sapling")
                natureRoot.addChildNode(node)
            }
        }

        for y in 0..<map.size {
            for x in 0..<map.size {
                let point = GridPoint(x, y)
                switch map.terrain(at: point) {
                case .coal:
                    placeNature("nature/deposit_coal", field: field, point: point, scale: 1.15, yaw: Float(x % 7))
                case .iron:
                    placeNature("nature/deposit_iron", field: field, point: point, scale: 1.15, yaw: Float(y % 5))
                case .gold:
                    placeNature("nature/deposit_gold", field: field, point: point, scale: 1.2, yaw: Float((x + y) % 6))
                case .stone:
                    placeNature("nature/rock_\(1 + (x + y) % 3)", field: field, point: point, scale: 1.35, yaw: Float(x % 8) * 0.4)
                default:
                    break
                }
            }
        }

        scatterGroundCover(map: map, field: field)
    }

    private static func treeVisualSignature(_ map: GameMap) -> String {
        var hasher = 2_166_136_261
        hasher = hasher &* 16_777_619 &+ map.treeEntities.count
        for tree in map.treeEntities {
            hasher = hasher &* 16_777_619 &+ tree.id
            hasher = hasher &* 16_777_619 &+ Self.treeStageCode(tree.stage)
            hasher = hasher &* 16_777_619 &+ Int(tree.x * 10)
            hasher = hasher &* 16_777_619 &+ Int(tree.y * 10)
        }
        return "\(map.treeEntities.count):\(hasher)"
    }

    private static func treeStageCode(_ stage: TreeStage) -> Int {
        switch stage {
        case .sapling: return 1
        case .growing: return 2
        case .mature: return 3
        case .stump: return 4
        }
    }

    private func refreshWheat(_ session: GameSession) {
        let patches = session.state.wheatPatches
        let signature = patches.map {
            "\($0.id):\($0.stage.rawValue):\($0.tile.x),\($0.tile.y)"
        }.joined(separator: ",")
        guard signature != wheatSignature else { return }
        wheatSignature = signature
        let map = session.state.map
        var seen = Set<Int>()
        for patch in patches {
            seen.insert(patch.id)
            if wheatStages[patch.id] == patch.stage,
               wheatRoot.childNode(withName: "wheat-\(patch.id)", recursively: false) != nil {
                continue
            }
            wheatRoot.childNode(withName: "wheat-\(patch.id)", recursively: false)?.removeFromParentNode()
            let node = wheatNode(patch)
            node.position = World3D.tileCenter(field: cachedField(for: map), patch.tile, lift: 0.02)
            node.name = "wheat-\(patch.id)"
            wheatRoot.addChildNode(node)
            wheatStages[patch.id] = patch.stage
        }
        for node in wheatRoot.childNodes {
            guard let name = node.name, name.hasPrefix("wheat-"),
                  let id = Int(name.dropFirst(6)),
                  !seen.contains(id) else { continue }
            node.removeFromParentNode()
            wheatStages[id] = nil
        }
    }

    private static let wheatSoilGeometry: SCNBox = {
        let soil = SCNBox(width: 2.2, height: 0.06, length: 2.2, chamferRadius: 0.04)
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(red: 0.42, green: 0.30, blue: 0.16, alpha: 1)
        material.lightingModel = .lambert
        soil.materials = [material]
        return soil
    }()

    private static func wheatStalkGeometry(for stage: WheatStage) -> SCNCylinder {
        let height: CGFloat
        let color: UIColor
        switch stage {
        case .sown:
            height = 0.18
            color = UIColor(red: 0.55, green: 0.62, blue: 0.28, alpha: 1)
        case .sprouts:
            height = 0.55
            color = UIColor(red: 0.38, green: 0.68, blue: 0.22, alpha: 1)
        case .ripe:
            height = 1.05
            color = UIColor(red: 0.86, green: 0.70, blue: 0.22, alpha: 1)
        }
        let stalk = SCNCylinder(radius: 0.035, height: height)
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.lightingModel = .lambert
        stalk.materials = [material]
        return stalk
    }

    private static let wheatSownStalk = wheatStalkGeometry(for: .sown)
    private static let wheatSproutStalk = wheatStalkGeometry(for: .sprouts)
    private static let wheatRipeStalk = wheatStalkGeometry(for: .ripe)

    private func wheatNode(_ patch: WheatPatch) -> SCNNode {
        let root = SCNNode()
        let soilNode = SCNNode(geometry: Self.wheatSoilGeometry)
        soilNode.position.y = 0.03
        soilNode.castsShadow = false
        root.addChildNode(soilNode)
        let stalkCount: Int
        let height: Float
        let geometry: SCNGeometry
        switch patch.stage {
        case .sown:
            stalkCount = 3
            height = 0.18
            geometry = Self.wheatSownStalk
        case .sprouts:
            stalkCount = 6
            height = 0.55
            geometry = Self.wheatSproutStalk
        case .ripe:
            stalkCount = 8
            height = 1.05
            geometry = Self.wheatRipeStalk
        }
        for i in 0..<stalkCount {
            let node = SCNNode(geometry: geometry)
            let angle = Float(i) / Float(max(stalkCount, 1)) * Float.pi * 2
            node.position = SCNVector3(cos(angle) * 0.55, height * 0.5, sin(angle) * 0.55)
            node.castsShadow = false
            root.addChildNode(node)
        }
        root.castsShadow = false
        return root
    }

    private func makeTree(_ tree: TreeEntity) -> SCNNode? {
        if tree.stage == .stump {
            return library.instantiateStatic("nature/stump")
        }
        let key: String
        switch tree.species {
        case .oak:
            key = tree.id % 11 == 0 ? "nature/tree_hero" : "nature/oak_\(1 + tree.id % 5)"
        case .pine:
            key = "nature/pine_\(1 + tree.id % 4)"
        case .spruce:
            key = "nature/spruce_\(1 + tree.id % 2)"
        }
        guard let node = library.instantiateStatic(key) else { return nil }
        let scale: Float
        switch tree.stage {
        case .sapling: scale = 0.28
        case .growing: scale = 0.62
        case .mature: scale = 0.92 + Float(tree.id % 5) * 0.05
        case .stump: scale = 1
        }
        node.scale = SCNVector3(scale, scale, scale)
        node.eulerAngles.y = Float(tree.id % 12) * Float(0.5)
        node.castsShadow = tree.stage != .sapling
        return node
    }

    private func scatterGroundCover(map: GameMap, field: Heightfield3D.Field) {
        var rng = SeededRNG(seed: map.seed &+ 91)
        let chunks = Heightfield3D.chunkCount(mapSize: map.size)
        for cy in 0..<chunks {
            for cx in 0..<chunks {
                let chunk = SCNNode()
                chunk.name = "foliage-\(cx)-\(cy)"
                let startX = cx * Heightfield3D.chunkTiles
                let startY = cy * Heightfield3D.chunkTiles
                for _ in 0..<18 {
                    let x = startX + rng.int(in: 0..<Heightfield3D.chunkTiles)
                    let y = startY + rng.int(in: 0..<Heightfield3D.chunkTiles)
                    let point = GridPoint(x, y)
                    guard map.inBounds(point) else { continue }
                    let terrain = map.terrain(at: point)
                    if terrain == .water || terrain == .mountains { continue }
                    let key: String
                    if Heightfield3D.isBeach(map: map, point: point) {
                        let beach = ["nature/reeds_1", "nature/reeds_2", "nature/pebble_1", "nature/pebble_2", "nature/pebble_3", "nature/rock_1"]
                        key = beach[rng.int(in: 0..<beach.count)]
                    } else if terrain == .forest {
                        let forest = ["nature/fern", "nature/bush", "nature/mushroom", "nature/plant", "nature/grass_tall", "nature/clover"]
                        key = forest[rng.int(in: 0..<forest.count)]
                    } else if terrain == .mountainTrail {
                        key = rng.bool() ? "nature/rock_2" : "nature/path_stones"
                    } else {
                        let meadow = ["nature/grass_short", "nature/grass_wispy", "nature/flowers_a", "nature/flowers_b", "nature/flower_single_a", "nature/flower_single_b", "nature/bush_flowering", "nature/plant_ground"]
                        key = meadow[rng.int(in: 0..<meadow.count)]
                    }
                    guard let node = library.instantiateStatic(key) else { continue }
                    let ox = 0.2 + Double(rng.int(in: 0..<60)) / 100
                    let oy = 0.2 + Double(rng.int(in: 0..<60)) / 100
                    node.position = World3D.position(field: field, gridX: Double(x) + ox, gridY: Double(y) + oy)
                    node.eulerAngles.y = Float(rng.int(in: 0..<12)) * Float(0.5)
                    node.castsShadow = false
                    chunk.addChildNode(node)
                }
                natureRoot.addChildNode(chunk)
            }
        }
    }

    private func placeNature(_ key: String, field: Heightfield3D.Field, point: GridPoint, scale: Float, yaw: Float) {
        guard let node = library.instantiateStatic(key) else { return }
        node.position = World3D.tileCenter(field: field, point)
        node.scale = SCNVector3(scale, scale, scale)
        node.eulerAngles.y = yaw
        node.castsShadow = false
        natureRoot.addChildNode(node)
    }

    private func refreshBuildings(_ session: GameSession, time: TimeInterval) {
        let reloc = session.relocatingBuildingID ?? -1
        buildingSignature = "reloc:\(reloc) ready:\(library.isReady) rev:\(library.revision) count:\(session.state.buildings.count)"
        var liveIDs = Set<Int>()

        for building in session.state.buildings {
            liveIDs.insert(building.id)
            if session.layoutEditMode, session.relocatingBuildingID == building.id {
                if let existing = buildingNodes.removeValue(forKey: building.id) {
                    existing.removeFromParentNode()
                    buildingNodeSignatures.removeValue(forKey: building.id)
                }
                continue
            }
            let loadedKeys = loadedModelKeys(for: building)
            let requiredKeys = BuildingVisualSync.requiredStaticModelKeys(kind: building.kind, phase: building.phase)
            let nodeSignature = buildingNodeSignature(building, session: session, loadedModelKeys: loadedKeys)
            let existing = buildingNodes[building.id]
            let needsRebuild = BuildingVisualSync.shouldRebuildNode(
                existingSignature: buildingNodeSignatures[building.id],
                newSignature: nodeSignature,
                nodePresent: existing != nil
            ) || BuildingVisualSync.mustRefreshPlaceholder(
                showingFallback: existing.map(nodeShowsFallbackPlaceholder) ?? false,
                requiredKeys: requiredKeys,
                loadedModelKeys: loadedKeys
            )
            if !needsRebuild {
                continue
            }
            existing?.removeFromParentNode()
            let node = makeBuildingNode(building, session: session)
            buildingNodes[building.id] = node
            buildingNodeSignatures[building.id] = nodeSignature
            buildingRoot.addChildNode(node)
        }

        for (id, node) in buildingNodes where !liveIDs.contains(id) {
            node.removeFromParentNode()
            buildingNodes.removeValue(forKey: id)
            buildingNodeSignatures.removeValue(forKey: id)
        }
        _ = time
    }

    private func loadedModelKeys(for building: Building) -> Set<String> {
        Set(
            BuildingVisualSync.requiredStaticModelKeys(kind: building.kind, phase: building.phase)
                .filter { library.hasStaticAsset($0) }
        )
    }

    private func nodeShowsFallbackPlaceholder(_ node: SCNNode) -> Bool {
        if node.name?.hasPrefix("placeholder-") == true {
            return true
        }
        var found = false
        node.enumerateChildNodes { child, stop in
            if child.name?.hasPrefix("placeholder-") == true {
                found = true
                stop.pointee = true
            }
        }
        return found
    }

    private func buildingNodeSignature(_ building: Building, session: GameSession, loadedModelKeys: Set<String>) -> String {
        var wallNeighborToken: String?
        var towerConnectionCount: Int?
        if building.kind == .wall {
            let links = WallLink.neighbors(at: building.origin, state: session.state)
            wallNeighborToken = "\(links.north?.rawValue ?? "-"),\(links.south?.rawValue ?? "-"),\(links.east?.rawValue ?? "-"),\(links.west?.rawValue ?? "-")"
        } else if building.kind == .defenseTower {
            let faces = WallLink.towerFaceConnections(
                origin: building.origin,
                size: building.footprint,
                occupancy: WallMesh3D.occupancy(from: session.state.buildings)
            )
            towerConnectionCount = faces.connectionCount
        }
        return BuildingVisualSync.nodeSignature(
            id: building.id,
            kind: building.kind,
            phase: building.phase,
            rotation: building.rotation,
            level: building.level,
            origin: building.origin,
            wallNeighborToken: wallNeighborToken,
            towerConnectionCount: towerConnectionCount,
            loadedModelKeys: loadedModelKeys
        )
    }

    private func makeBuildingNode(_ building: Building, session: GameSession) -> SCNNode {
        let node = SCNNode()
        node.name = "building-\(building.id)"
        let size = building.footprint
        node.position = World3D.footprintCenter(field: cachedField(for: session.state.map), origin: building.origin, size: size)
        if building.kind == .wall {
            let constructing = building.phase == .constructing || building.phase == .upgrading || building.phase == .demolishing
            let connections = WallLink.neighbors(at: building.origin, state: session.state)
            node.addChildNode(WallMesh3D.makeWallNode(library: library, connections: connections, constructing: constructing))
        } else if building.kind == .defenseTower {
            let constructing = building.phase == .constructing || building.phase == .upgrading || building.phase == .demolishing
            if let model = library.instantiateStatic("buildings/defenseTower") {
                fit(model, footprint: size, fill: 1.02)
                node.addChildNode(model)
                if building.phase == .active {
                    BuildingLevel3D.decorate(node, kind: building.kind, level: building.level, footprint: size)
                }
            } else {
                library.requestLoad("buildings/defenseTower")
                node.addChildNode(placeholderBuilding(footprint: size, kind: building.kind))
            }
            let faces = WallLink.towerFaceConnections(
                origin: building.origin,
                size: size,
                occupancy: WallMesh3D.occupancy(from: session.state.buildings)
            )
            node.addChildNode(WallMesh3D.makeTowerConnectors(library: library, faces: faces, constructing: constructing))
            if constructing {
                node.opacity = 0.78
            }
        } else {
            node.eulerAngles.y = Float(building.rotation % 4) * (Float.pi / 2)
            if building.phase == .constructing || building.phase == .upgrading || building.phase == .demolishing {
                if let scaffold = library.instantiateStatic("buildings/construction") {
                    fit(scaffold, footprint: size)
                    node.addChildNode(scaffold)
                } else {
                    library.requestLoad("buildings/construction")
                    node.addChildNode(placeholderBuilding(footprint: size, kind: building.kind))
                }
            } else if let model = library.instantiateStatic("buildings/\(building.kind.rawValue)") {
                fit(model, footprint: size)
                node.addChildNode(model)
                if building.phase == .active {
                    addBuildingLife(to: model, kind: building.kind)
                    scatterProps(around: node, kind: building.kind, seed: building.id)
                    addFarmAnimals(around: node, kind: building.kind, map: session.state.map)
                    BuildingLevel3D.decorate(node, kind: building.kind, level: building.level, footprint: size)
                }
            } else {
                library.requestLoad("buildings/\(building.kind.rawValue)")
                node.addChildNode(placeholderBuilding(footprint: size, kind: building.kind))
            }
        }
        let shadowRadius = CGFloat(max(size.width, size.height)) * CGFloat(Heightfield3D.metersPerTile) * 0.42
        GroundMarkers3D.attachContactShadow(to: node, radius: max(shadowRadius, 1.1), y: 0.05)
        return node
    }

    private func placeholderBuilding(footprint: GridSize, kind: BuildingKind) -> SCNNode {
        let width = CGFloat(max(footprint.width, 1)) * CGFloat(Heightfield3D.metersPerTile) * 0.72
        let length = CGFloat(max(footprint.height, 1)) * CGFloat(Heightfield3D.metersPerTile) * 0.72
        let height: CGFloat = kind == .castle ? 6.4 : 3.2
        let box = SCNBox(width: width, height: height, length: length, chamferRadius: 0.12)
        let color: UIColor
        switch kind {
        case .castle:
            color = UIColor(red: 0.62, green: 0.58, blue: 0.50, alpha: 1)
        case .wall, .gate, .defenseTower:
            color = UIColor(red: 0.55, green: 0.52, blue: 0.46, alpha: 1)
        default:
            color = UIColor(red: 0.58, green: 0.42, blue: 0.26, alpha: 1)
        }
        box.firstMaterial?.diffuse.contents = color
        box.firstMaterial?.lightingModel = .physicallyBased
        let node = SCNNode(geometry: box)
        node.position.y = Float(height) * 0.5
        node.castsShadow = true
        node.name = "placeholder-\(kind.rawValue)"
        return node
    }

    private func fit(_ node: SCNNode, footprint: GridSize, fill: Float = 0.92) {
        let target = Float(max(footprint.width, footprint.height)) * Float(Heightfield3D.metersPerTile) * fill
        let (minB, maxB) = node.boundingBox
        let width = max(maxB.x - minB.x, maxB.z - minB.z)
        if width > 0.1 {
            let scale = target / width
            node.scale = SCNVector3(scale, scale, scale)
        }
        node.castsShadow = true
    }

    private func addBuildingLife(to model: SCNNode, kind: BuildingKind) {
        if kind == .mill, let sails = model.childNode(withName: "Sails", recursively: true) {
            sails.removeAllActions()
            sails.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: .pi * 2, duration: 5.5)))
        }
        if kind == .waterworks, let wheel = model.childNode(withName: "WaterWheel", recursively: true) {
            wheel.removeAllActions()
            wheel.runAction(.repeatForever(.rotateBy(x: .pi * 2, y: 0, z: 0, duration: 4.2)))
        }
        switch kind {
        case .castle, .bakery, .ironSmelter, .goldSmelter, .weaponsmith, .armorer, .hunter, .woodcutter, .forester:
            model.addChildNode(smokeNode())
        default:
            break
        }
    }

    private func smokeNode() -> SCNNode {
        let particles = SCNParticleSystem()
        particles.birthRate = 6
        particles.particleLifeSpan = 2.4
        particles.particleSize = 0.28
        particles.particleSizeVariation = 0.12
        particles.particleVelocity = 0.55
        particles.particleVelocityVariation = 0.15
        particles.emittingDirection = SCNVector3(0, 1, 0)
        particles.spreadingAngle = 12
        particles.particleColor = UIColor(white: 0.86, alpha: 0.45)
        particles.blendMode = .alpha
        particles.isLightingEnabled = false
        let node = SCNNode()
        node.position = SCNVector3(0.4, 3.4, 0.2)
        node.addParticleSystem(particles)
        node.castsShadow = false
        return node
    }

    private func scatterProps(around node: SCNNode, kind: BuildingKind, seed: Int) {
        let keys: [String]
        switch kind {
        case .woodcutter, .sawmill:
            keys = ["buildings/prop_log_pile", "buildings/prop_plank_pile", "buildings/prop_crate"]
        case .weaponsmith, .armorer:
            keys = ["buildings/prop_anvil", "buildings/prop_workbench", "buildings/prop_weapon_stand"]
        case .barracks:
            keys = ["buildings/prop_training_dummy", "buildings/prop_banner", "buildings/prop_weapon_stand"]
        case .wheatFarm, .pigFarm, .donkeyFarm:
            keys = ["buildings/prop_fence", "buildings/prop_barrel", "buildings/prop_sack"]
        case .castle:
            keys = ["buildings/prop_banner", "buildings/prop_wagon", "buildings/prop_crate"]
        default:
            keys = ["buildings/prop_barrel", "buildings/prop_crate", "buildings/prop_bench"]
        }
        for (index, key) in keys.enumerated() {
            guard let prop = library.instantiateStatic(key) else { continue }
            let angle = Float(seed + index) * 1.7
            prop.position = SCNVector3(cos(angle) * Float(3.4), 0, sin(angle) * Float(3.4))
            prop.eulerAngles.y = angle
            prop.castsShadow = false
            node.addChildNode(prop)
        }
    }

    private func addFarmAnimals(around node: SCNNode, kind: BuildingKind, map: GameMap) {
        let key: String?
        switch kind {
        case .pigFarm: key = "animals/pig"
        case .donkeyFarm: key = "animals/donkey"
        default: key = nil
        }
        guard let key, let animal = library.instantiateSkinned(key) else { return }
        animal.position = SCNVector3(2.2, 0, -1.6)
        animal.castsShadow = false
        library.playEmbeddedClip("Idle", asset: key, on: animal, loop: true)
        node.addChildNode(animal)
        _ = map
    }

    private func refreshUnits(_ session: GameSession, time: TimeInterval) {
        var seen = Set<Int>()
        let field = cachedField(for: session.engine.state.map)
        let map = session.engine.state.map
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        for var agent in session.engine.visualAgents() {
            seen.insert(agent.id)
            if session.selectedFieldUnitID != nil, agent.id == 20_000 + (session.selectedFieldUnitID ?? -1) {
                agent.selected = true
            }
            if session.selectedHunterID != nil, agent.id == session.selectedHunterID {
                agent.selected = true
            }
            if session.selectedPersonID != nil, agent.id == session.selectedPersonID {
                agent.selected = true
            }
            let node = resolvedUnitNode(agent: agent, session: session)
            unitNodes[agent.id] = node
            let gridX = agent.x + 0.5
            let gridY = agent.y + 0.5
            let minY = unitMinY[agent.id] ?? library.cachedModelMinY(on: node)
            unitMinY[agent.id] = minY
            node.position = World3D.groundedPosition(
                map: map,
                gridX: gridX,
                gridY: gridY,
                node: node,
                field: field,
                cachedMinY: minY
            )
            if agent.moving || agent.facing != 0 {
                node.eulerAngles.y = World3D.yawFacing(dx: cos(agent.facing), dy: sin(agent.facing))
            }
            node.opacity = agent.hidden ? 0.38 : 1
            let tilesPerSecond = measuredSpeed(id: agent.id, x: agent.x, y: agent.y, time: time, moving: agent.moving)
            if !library.isLODPaused(node) {
                playClip(for: agent, on: node, tilesPerSecond: tilesPerSecond)
            }
            CarriedGood3D.attach(good: agent.cargo, to: node, donkey: false)
            CarriedGood3D.attachFishingRod(to: node, visible: agent.action == .fish && !agent.moving)
            if agent.selected {
                attachSelection(to: node)
            } else if let ring = node.childNode(withName: "selectRing", recursively: false) {
                ring.removeFromParentNode()
            }
            if agent.hasDonkey {
                let donkeyID = agent.id + 100_000
                seen.insert(donkeyID)
                let donkey = resolvedAnimalNode(key: "animals/donkey", id: donkeyID)
                unitNodes[donkeyID] = donkey
                let donkeyMinY = unitMinY[donkeyID] ?? library.cachedModelMinY(on: donkey)
                unitMinY[donkeyID] = donkeyMinY
                donkey.position = World3D.groundedPosition(
                    map: map,
                    gridX: agent.x + 0.28,
                    gridY: agent.y + 0.42,
                    node: donkey,
                    field: field,
                    cachedMinY: donkeyMinY
                )
                donkey.eulerAngles.y = World3D.yawFacing(dx: cos(agent.facing), dy: sin(agent.facing))
                    + Float(VillageLife.donkeyYawOffset)
                if !library.isLODPaused(donkey) {
                    library.playEmbeddedClip(
                        agent.moving ? "Walk" : "Idle",
                        asset: "animals/donkey",
                        on: donkey,
                        speed: CGFloat(Catalog.walkPlaybackSpeed(tilesPerSecond: Catalog.carrierSpeedDonkey))
                    )
                }
                CarriedGood3D.attach(good: agent.cargo, to: donkey, donkey: true)
            }
        }

        let snapshot = session.engine.state
        if let castle = snapshot.buildings.first(where: { $0.kind == .castle && $0.phase == .active }) {
            for (index, soldier) in snapshot.soldiers.enumerated() {
                let sid = 50_000 + soldier.id
                seen.insert(sid)
                var agent = VisualAgent(id: sid, x: 0, y: 0, kind: .soldier)
                let node = resolvedSoldierNode(kind: soldier.kind, id: sid)
                unitNodes[sid] = node
                let soldierMinY = unitMinY[sid] ?? library.cachedModelMinY(on: node)
                unitMinY[sid] = soldierMinY
                if let defenseID = soldier.assignedDefenseBuildingID, let defense = snapshot.building(id: defenseID) {
                    node.position = World3D.groundedPosition(
                        map: map,
                        gridX: Double(defense.origin.x) + 0.5,
                        gridY: Double(defense.origin.y) + 0.5,
                        node: node,
                        field: field,
                        cachedMinY: soldierMinY
                    )
                    agent.x = Double(defense.origin.x)
                    agent.y = Double(defense.origin.y)
                } else {
                    let col = index % 6
                    let row = index / 6
                    let gx = Double(castle.origin.x + 1 + col) + 0.5
                    let gy = Double(castle.origin.y - 1 - row) + 0.5
                    node.position = World3D.groundedPosition(
                        map: map,
                        gridX: gx,
                        gridY: gy,
                        node: node,
                        field: field,
                        cachedMinY: soldierMinY
                    )
                }
                library.playCharacterClip(idleClip(for: soldier.kind), on: node, female: false)
                if session.selectedSoldierID == soldier.id {
                    attachSelection(to: node)
                } else if let ring = node.childNode(withName: "selectRing", recursively: false) {
                    ring.removeFromParentNode()
                }
            }
        }

        for (id, node) in unitNodes where !seen.contains(id) {
            library.forgetNode(node)
            node.removeFromParentNode()
            unitNodes.removeValue(forKey: id)
            unitClips.removeValue(forKey: id)
            unitMotion.removeValue(forKey: id)
            unitMinY.removeValue(forKey: id)
        }
        SCNTransaction.commit()
    }

    private func measuredSpeed(id: Int, x: Double, y: Double, time: TimeInterval, moving: Bool) -> Double {
        defer { unitMotion[id] = (x, y, time) }
        guard moving, let previous = unitMotion[id] else {
            return moving ? Catalog.carrierSpeedFoot : 0
        }
        let dt = max(1.0 / 120.0, time - previous.time)
        let tiles = hypot(x - previous.x, y - previous.y) / dt
        if tiles.isFinite, tiles > 0.02 {
            return tiles
        }
        return moving ? Catalog.carrierSpeedFoot : 0
    }

    private func resolvedUnitNode(agent: VisualAgent, session: GameSession) -> SCNNode {
        if let existing = unitNodes[agent.id], !library.isFallbackPerson(existing) {
            return existing
        }
        if let existing = unitNodes[agent.id] {
            existing.removeFromParentNode()
        }
        return makeUnitNode(agent: agent, session: session)
    }

    private func resolvedSoldierNode(kind: UnitKind, id: Int) -> SCNNode {
        if let existing = unitNodes[id], !library.isFallbackPerson(existing) {
            return existing
        }
        unitNodes[id]?.removeFromParentNode()
        return makeSoldierNode(kind: kind, id: id)
    }

    private func resolvedAnimalNode(key: String, id: Int) -> SCNNode {
        if let existing = unitNodes[id], !library.isFallbackPerson(existing) {
            return existing
        }
        unitNodes[id]?.removeFromParentNode()
        return makeAnimalNode(key: key, id: id)
    }

    private func makeUnitNode(agent: VisualAgent, session: GameSession) -> SCNNode {
        let key = characterKey(for: agent, session: session)
        let node = library.instantiateSkinned(key) ?? fallbackPerson()
        node.name = "unit-\(agent.id)"
        node.castsShadow = false
        GroundMarkers3D.attachContactShadow(to: node, radius: 0.55, y: 0.03)
        unitRoot.addChildNode(node)
        let female = key.contains("female")
        library.playCharacterClip("Idle", on: node, female: female)
        return node
    }

    private func makeSoldierNode(kind: UnitKind, id: Int) -> SCNNode {
        let node = library.instantiateSkinned("characters/\(kind.rawValue)") ?? fallbackPerson()
        node.name = "unit-\(id)"
        node.castsShadow = false
        GroundMarkers3D.attachContactShadow(to: node, radius: 0.58, y: 0.03)
        unitRoot.addChildNode(node)
        return node
    }

    private func makeAnimalNode(key: String, id: Int) -> SCNNode {
        let node = library.instantiateSkinned(key) ?? fallbackPerson()
        node.name = "unit-\(id)"
        node.castsShadow = false
        GroundMarkers3D.attachContactShadow(to: node, radius: key.contains("rabbit") ? 0.32 : 0.62, y: 0.03)
        unitRoot.addChildNode(node)
        return node
    }

    private func characterKey(for agent: VisualAgent, session: GameSession) -> String {
        switch agent.kind {
        case .scout: return "characters/scout"
        case .soldier:
            if let unit = session.state.fieldUnits.first(where: { 20_000 + $0.id == agent.id }) {
                return "characters/\(unit.kind.rawValue)"
            }
            return "characters/swordsman"
        case .hunter: return "characters/archer"
        case .forester: return "characters/villager_female"
        case .worker:
            if agent.action == .build { return "characters/builder" }
            if let person = session.state.people.first(where: { $0.id == agent.id }) {
                switch person.profession {
                case .woodcutter: return "characters/woodcutter"
                case .stonemason, .coalMiner, .ironMiner, .goldMiner: return "characters/miner"
                case .builder, .weaponsmith, .armorer, .bowyer: return "characters/builder"
                default: return person.id % 2 == 0 ? "characters/villager_male" : "characters/villager_female"
                }
            }
            return "characters/builder"
        case .carrier:
            return agent.id % 3 == 0 ? "characters/villager_male_b" : "characters/villager_male"
        case .donkey: return "animals/donkey"
        case .deer: return agent.id % 2 == 0 ? "animals/deer" : "animals/doe"
        case .rabbit: return "animals/rabbit"
        }
    }

    private func playClip(for agent: VisualAgent, on node: SCNNode, tilesPerSecond: Double) {
        let clip: String
        switch agent.kind {
        case .deer, .rabbit, .donkey:
            guard let session = sessionProvider?() else { return }
            let key = characterKey(for: agent, session: session)
            if agent.kind == .deer, key.hasSuffix("doe") {
                clip = agent.action == .graze ? "Eat" : (agent.moving ? "Run" : "Idle")
                library.playEmbeddedClip(clip, asset: key, on: node, loop: true, speed: agent.moving ? 0.7 : 1)
            } else {
                let animalClip = agent.moving ? "Walk" : (agent.action == .graze ? "Eat" : "Idle")
                clip = animalClip
                library.playEmbeddedClip(animalClip, asset: key, on: node)
            }
            unitClips[agent.id] = clip
            return
        default:
            break
        }

        clip = VillageLife.clipName(for: agent.action, moving: agent.moving, cargo: agent.cargo)
        guard let session = sessionProvider?() else { return }
        let female = characterKey(for: agent, session: session).contains("female")
        let walking = clip == "Walk" || clip == "Carry" || clip == "CrouchWalk"
        let speed = walking ? CGFloat(Catalog.walkPlaybackSpeed(tilesPerSecond: max(tilesPerSecond, 0.2))) : 1
        library.playCharacterClip(clip, on: node, female: female, speed: speed)
        unitClips[agent.id] = clip
    }

    private func idleClip(for kind: UnitKind) -> String {
        switch kind {
        case .swordsman: return "ShieldIdle"
        case .spearman, .archer: return "CombatIdle"
        }
    }

    private func fallbackPerson() -> SCNNode {
        let capsule = SCNCapsule(capRadius: 0.22, height: 1.5)
        capsule.firstMaterial?.diffuse.contents = UIColor(red: 0.45, green: 0.32, blue: 0.22, alpha: 1)
        let node = SCNNode(geometry: capsule)
        node.position.y = 0.75
        library.markFallbackPerson(node)
        return node
    }

    private func attachSelection(to node: SCNNode) {
        if node.childNode(withName: "selectRing", recursively: false) != nil { return }
        let ring = SCNTorus(ringRadius: 0.55, pipeRadius: 0.045)
        ring.firstMaterial?.diffuse.contents = UIColor(red: 0.95, green: 0.82, blue: 0.28, alpha: 1)
        ring.firstMaterial?.emission.contents = UIColor(red: 0.95, green: 0.82, blue: 0.28, alpha: 1)
        let torus = SCNNode(geometry: ring)
        torus.name = "selectRing"
        torus.position.y = 0.05
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        node.addChildNode(torus)
        SCNTransaction.commit()
    }

    private func refreshDepositHighlights(_ session: GameSession) {
        let kind = session.placingKind.flatMap { DepositKind.matching(building: $0) != nil ? $0 : nil }
        let seed = session.engine.state.map.seed
        guard kind != depositHighlightKind || seed != depositHighlightSeed else { return }
        depositHighlightKind = kind
        depositHighlightSeed = seed
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        depositHighlightRoot.childNodes.forEach { $0.removeFromParentNode() }
        if let kind {
            let field = cachedField(for: session.engine.state.map)
            let tiles = Deposits.highlightTiles(for: kind, on: session.engine.state.map)
            if let node = mergedDepositHighlightNode(tiles: tiles, field: field) {
                depositHighlightRoot.addChildNode(node)
            }
        }
        SCNTransaction.commit()
    }

    /// One static mesh for every highlighted deposit tile. Built once per
    /// placement kind so mine/quarry/fisher placement never spawn hundreds of nodes.
    private func mergedDepositHighlightNode(tiles: [GridPoint], field: Heightfield3D.Field) -> SCNNode? {
        guard !tiles.isEmpty else { return nil }
        var positions: [SCNVector3] = []
        var indices: [Int32] = []
        positions.reserveCapacity(tiles.count * 4)
        indices.reserveCapacity(tiles.count * 6)
        let half: Float = 1.15
        for tile in tiles {
            let center = World3D.tileCenter(field: field, tile, lift: 0.07)
            let base = Int32(positions.count)
            positions.append(SCNVector3(center.x - half, center.y, center.z - half))
            positions.append(SCNVector3(center.x + half, center.y, center.z - half))
            positions.append(SCNVector3(center.x + half, center.y, center.z + half))
            positions.append(SCNVector3(center.x - half, center.y, center.z + half))
            indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
        }
        let source = SCNGeometrySource(vertices: positions)
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(sources: [source], elements: [element])
        let material = SCNMaterial()
        let color = UIColor(red: 0.95, green: 0.82, blue: 0.3, alpha: 0.45)
        material.diffuse.contents = color
        material.emission.contents = color
        material.lightingModel = .constant
        material.transparency = 0.45
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.name = "depositHighlights"
        node.castsShadow = false
        return node
    }

    private func refreshBuildingGhost(_ session: GameSession) {
        let kind: BuildingKind?
        let origin: GridPoint?
        let rotation: Int
        let valid: Bool
        if session.layoutEditMode, let building = session.relocatingBuilding, building.kind != .wall, let preview = session.previewOrigin {
            kind = building.kind
            origin = preview
            rotation = session.relocatingRotation
            valid = session.relocationPreviewIsValid
        } else if session.placingKind != .wall,
                  let preview = session.previewOrigin,
                  let placing = session.placingKind ?? (session.state.phase == .mapSelect ? .castle : nil) {
            kind = placing
            origin = preview
            rotation = placing == .castle ? 0 : session.placingRotation
            valid = session.placementPreviewIsValid
        } else {
            kind = nil
            origin = nil
            rotation = 0
            valid = false
        }

        let field = cachedField(for: session.engine.state.map)
        let map = session.engine.state.map
        if let kind, let origin,
           cachedGhostKind == kind,
           cachedGhostRotation == rotation,
           cachedGhostOrigin == origin,
           cachedGhostValid == valid,
           cachedGhostNode != nil {
            return
        }

        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        guard let kind, let origin else {
            ghostRoot.childNodes.forEach { $0.removeFromParentNode() }
            cachedGhostNode = nil
            cachedGhostKind = nil
            cachedGhostRotation = -1
            cachedGhostValid = nil
            cachedGhostOrigin = nil
            cachedGhostMarkerColor = nil
            ghostMarkerPool.forEach { $0.isHidden = true }
            SCNTransaction.commit()
            return
        }

        let size = Catalog.definition(for: kind).footprint.rotated(rotation)
        if cachedGhostKind != kind || cachedGhostRotation != rotation || cachedGhostNode == nil {
            ghostRoot.childNodes.forEach { $0.removeFromParentNode() }
            ghostMarkerPool.removeAll()
            let ghost = library.instantiateStatic("buildings/\(kind.rawValue)") ?? SCNNode(geometry: SCNBox(width: 2, height: 2, length: 2, chamferRadius: 0))
            fit(ghost, footprint: size, fill: kind == .defenseTower ? 1.02 : 0.92)
            Material3D.applyGhost(ghost, valid: valid)
            ghost.name = "ghost"
            ghost.castsShadow = false
            ghostRoot.addChildNode(ghost)
            cachedGhostNode = ghost
            cachedGhostKind = kind
            cachedGhostRotation = rotation
            cachedGhostValid = valid
        } else if cachedGhostValid != valid, let ghost = cachedGhostNode {
            Material3D.applyGhost(ghost, valid: valid)
            cachedGhostValid = valid
        }

        cachedGhostNode?.position = World3D.footprintCenter(field: field, origin: origin, size: size)
        cachedGhostNode?.eulerAngles.y = Float(rotation % 4) * (Float.pi / 2)
        cachedGhostOrigin = origin

        let tiles = Placement.footprintTiles(kind: kind, origin: origin, rotation: rotation).filter { map.inBounds($0) }
        ensureGhostMarkerPool(count: tiles.count, field: field)
        let color = valid ? UIColor(red: 0.3, green: 0.8, blue: 0.35, alpha: 0.4) : UIColor(red: 0.85, green: 0.2, blue: 0.18, alpha: 0.4)
        let recolor = cachedGhostMarkerColor != color
        for (index, tile) in tiles.enumerated() {
            let marker = ghostMarkerPool[index]
            marker.isHidden = false
            marker.position = World3D.tileCenter(field: field, tile, lift: 0.06)
            if recolor {
                marker.geometry?.firstMaterial?.diffuse.contents = color
                marker.geometry?.firstMaterial?.emission.contents = color
            }
        }
        cachedGhostMarkerColor = color
        if ghostMarkerPool.count > tiles.count {
            for index in tiles.count..<ghostMarkerPool.count {
                ghostMarkerPool[index].isHidden = true
            }
        }
        SCNTransaction.commit()
    }

    private func ensureGhostMarkerPool(count: Int, field: Heightfield3D.Field) {
        while ghostMarkerPool.count < count {
            let marker = tileMarker(field: field, tile: GridPoint(0, 0), color: .green)
            marker.name = "ghostMarker"
            marker.castsShadow = false
            ghostRoot.addChildNode(marker)
            ghostMarkerPool.append(marker)
        }
    }

    private func refreshOverlay(_ session: GameSession) {
        let signature = [
            "\(session.selectedBuildingID ?? -1)",
            "\(session.waypoint?.x ?? -1),\(session.waypoint?.y ?? -1)",
            "\(session.layoutEditMode)"
        ].joined(separator: "|")
        guard signature != overlaySignature else { return }
        overlaySignature = signature
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        overlayRoot.childNodes.forEach { $0.removeFromParentNode() }

        if let zone = session.selectedBuildingID.flatMap({ session.state.plantingZone(for: $0) }) {
            overlayRoot.addChildNode(tileMarker(map: session.state.map, tile: zone.center, color: UIColor(red: 0.4, green: 0.7, blue: 0.3, alpha: 0.35), radius: Float(zone.radius) * 1.4))
        }
        if let waypoint = session.waypoint {
            let marker = GroundMarkers3D.moveMarker()
            marker.position = World3D.tileCenter(field: cachedField(for: session.state.map), waypoint, lift: 0.08)
            overlayRoot.addChildNode(marker)
        }
        SCNTransaction.commit()
    }

    /// Lightweight wall-line preview. Reuses pooled `SCNBox` nodes and only
    /// moves them when the hovered tile list actually changes.
    private func refreshWallLineGhost(_ session: GameSession) {
        let plan = session.placingKind == .wall ? session.wallLinePlan : nil
        let relocationTile: GridPoint?
        let relocationValid: Bool
        if session.layoutEditMode, let building = session.relocatingBuilding, building.kind == .wall, let origin = session.previewOrigin {
            relocationTile = origin
            relocationValid = session.relocationPreviewIsValid
        } else {
            relocationTile = nil
            relocationValid = false
        }

        let signature: String
        if let plan {
            signature = "line:\(plan.start.x),\(plan.start.y):\(plan.end.x),\(plan.end.y):\(plan.validTiles.count):\(plan.blockedTiles.count):\(plan.tiles.count)"
        } else if let relocationTile {
            signature = "reloc:\(relocationTile.x),\(relocationTile.y):\(relocationValid)"
        } else {
            signature = ""
        }
        guard signature != wallGhostSignature else { return }
        wallGhostSignature = signature

        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        if let plan {
            let valid = Set(plan.validTiles)
            let tiles = plan.tiles.filter { session.state.map.inBounds($0) }
            ensureWallGhostPool(count: tiles.count)
            let field = cachedField(for: session.engine.state.map)
            for (index, tile) in tiles.enumerated() {
                let node = wallGhostPool[index]
                node.isHidden = false
                node.geometry = valid.contains(tile) ? Self.wallGhostValidGeometry : Self.wallGhostInvalidGeometry
                node.position = World3D.tileCenter(field: field, tile, lift: 1.2)
            }
            hideWallGhosts(from: tiles.count)
        } else if let relocationTile, session.state.map.inBounds(relocationTile) {
            ensureWallGhostPool(count: 1)
            let node = wallGhostPool[0]
            node.isHidden = false
            node.geometry = relocationValid ? Self.wallGhostValidGeometry : Self.wallGhostInvalidGeometry
            node.position = World3D.tileCenter(field: cachedField(for: session.engine.state.map), relocationTile, lift: 1.2)
            hideWallGhosts(from: 1)
        } else {
            hideWallGhosts(from: 0)
        }
        SCNTransaction.commit()
    }

    private func ensureWallGhostPool(count: Int) {
        while wallGhostPool.count < count {
            let node = SCNNode(geometry: Self.wallGhostValidGeometry)
            node.name = "wallGhost"
            node.castsShadow = false
            wallGhostRoot.addChildNode(node)
            wallGhostPool.append(node)
        }
    }

    private func hideWallGhosts(from index: Int) {
        guard index < wallGhostPool.count else { return }
        for i in index..<wallGhostPool.count {
            wallGhostPool[i].isHidden = true
        }
    }

    private static let wallGhostValidMaterial: SCNMaterial = {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor(red: 0.28, green: 0.78, blue: 0.38, alpha: 0.55)
        material.transparency = 0.55
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        return material
    }()

    private static let wallGhostInvalidMaterial: SCNMaterial = {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor(red: 0.86, green: 0.22, blue: 0.2, alpha: 0.55)
        material.transparency = 0.55
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        return material
    }()

    private static let wallGhostValidGeometry: SCNBox = {
        let box = SCNBox(width: 2.4, height: 2.4, length: 1.15, chamferRadius: 0.04)
        box.materials = [wallGhostValidMaterial]
        return box
    }()

    private static let wallGhostInvalidGeometry: SCNBox = {
        let box = SCNBox(width: 2.4, height: 2.4, length: 1.15, chamferRadius: 0.04)
        box.materials = [wallGhostInvalidMaterial]
        return box
    }()

    private func tileMarker(map: GameMap, tile: GridPoint, color: UIColor, radius: Float = 1.35) -> SCNNode {
        tileMarker(field: cachedField(for: map), tile: tile, color: color, radius: radius)
    }

    private func tileMarker(field: Heightfield3D.Field, tile: GridPoint, color: UIColor, radius: Float = 1.35) -> SCNNode {
        let plane = SCNCylinder(radius: CGFloat(radius), height: 0.04)
        plane.firstMaterial?.diffuse.contents = color
        plane.firstMaterial?.emission.contents = color
        let node = SCNNode(geometry: plane)
        node.position = World3D.tileCenter(field: field, tile, lift: 0.06)
        node.castsShadow = false
        return node
    }

    private func refreshStatusOverlays(_ session: GameSession) {
        let state = session.engine.state
        let field = cachedField(for: state.map)
        let night = VillageLife.civiliansAreSleeping(at: state.gameTime)
        let signature = state.buildings.map { building in
            let stall = BuildingMapStatus.stall(for: building, in: state)?.rawValue ?? "-"
            let wait = BuildingMapStatus.constructionWait(for: building, in: state)?.rawValue ?? "-"
            let sleep = BuildingMapStatus.showsSleepBadge(for: building, in: state)
            let progressBucket = building.materialsReady ? Int(building.progress * 10) : 0
            return "\(building.id):\(building.phase.rawValue):\(building.level):\(building.deliveredPlanks):\(building.deliveredStone):\(progressBucket):\(stall):\(wait):\(building.isPaused):\(sleep):\(building.workerIDs.count):\(building.origin.x),\(building.origin.y)"
        }.joined(separator: "|") + "|night:\(night)|pop:\(state.people.count)"
        guard signature != statusSignature else { return }
        statusSignature = signature
        statusRoot.childNodes.forEach { $0.removeFromParentNode() }
        for building in state.buildings {
            if BuildingMapStatus.showsSleepBadge(for: building, in: state) {
                let sleep = GroundMarkers3D.sleepBillboard()
                sleep.position = World3D.footprintCenter(
                    field: field,
                    origin: building.origin,
                    size: building.footprint,
                    lift: GroundMarkers3D.statusLift(for: building)
                )
                statusRoot.addChildNode(sleep)
                continue
            }
            if building.isQueuedConstruction {
                let caption = BuildingMapStatus.constructionCaption(for: building, in: state)
                let waitingOnCarriers = BuildingMapStatus.constructionWait(for: building, in: state) == .missingCarriers
                let fill: UIColor
                if waitingOnCarriers {
                    fill = UIColor(red: 0.62, green: 0.18, blue: 0.12, alpha: 0.90)
                } else if building.materialsReady {
                    fill = UIColor(red: 0.18, green: 0.42, blue: 0.22, alpha: 0.88)
                } else {
                    fill = UIColor(red: 0.28, green: 0.20, blue: 0.10, alpha: 0.88)
                }
                let width: CGFloat = waitingOnCarriers ? 2.8 : (building.materialsReady ? 1.6 : 4.2)
                let label = GroundMarkers3D.statusBillboard(text: caption, fill: fill, width: width)
                var position = World3D.footprintCenter(
                    field: field,
                    origin: building.origin,
                    size: building.footprint,
                    lift: GroundMarkers3D.statusLift(for: building)
                )
                label.position = position
                statusRoot.addChildNode(label)
                if building.materialsReady {
                    let bar = progressBar(progress: building.progress)
                    position.y -= 0.55
                    bar.position = position
                    GroundMarkers3D.prepareOverlay(bar)
                    statusRoot.addChildNode(bar)
                }
            } else if let stall = BuildingMapStatus.stall(for: building, in: state) {
                let lift = GroundMarkers3D.statusLift(for: building)
                switch stall {
                case .paused:
                    let sleep = GroundMarkers3D.sleepBillboard()
                    sleep.position = World3D.footprintCenter(field: field, origin: building.origin, size: building.footprint, lift: lift)
                    statusRoot.addChildNode(sleep)
                    continue
                case .missingWorker:
                    let label = GroundMarkers3D.statusBillboard(
                        text: "Brak pracownika",
                        fill: UIColor(red: 0.55, green: 0.28, blue: 0.12, alpha: 0.86),
                        width: 2.8
                    )
                    label.position = World3D.footprintCenter(field: field, origin: building.origin, size: building.footprint, lift: lift)
                    statusRoot.addChildNode(label)
                case .missingInput:
                    let badge = GroundMarkers3D.missingResourceBillboard()
                    badge.position = World3D.footprintCenter(field: field, origin: building.origin, size: building.footprint, lift: lift)
                    statusRoot.addChildNode(badge)
                }
            }
        }
    }

    private func refreshGroundMarkers(_ session: GameSession) {
        let signature = "b:\(session.selectedBuildingID ?? -1)|u:\(session.selectedFieldUnitID ?? -1)|h:\(session.selectedHunterID ?? -1)|p:\(session.selectedPersonID ?? -1)|s:\(session.selectedSoldierID ?? -1)"
        guard signature != markerSignature else { return }
        markerSignature = signature
        markerRoot.childNodes.forEach { $0.removeFromParentNode() }
        let field = cachedField(for: session.state.map)
        if let id = session.selectedBuildingID, let building = session.state.building(id: id) {
            let radius = CGFloat(max(building.footprint.width, building.footprint.height)) * CGFloat(Heightfield3D.metersPerTile) * 0.48
            let ring = GroundMarkers3D.selectionRing(radius: max(radius, 1.2))
            ring.position = World3D.footprintCenter(field: field, origin: building.origin, size: building.footprint, lift: 0.08)
            markerRoot.addChildNode(ring)
        }
        if let unitID = session.selectedFieldUnitID, let unit = session.state.fieldUnit(id: unitID) {
            let ring = GroundMarkers3D.selectionRing(radius: 0.72)
            ring.position = World3D.position(field: field, gridX: unit.x + 0.5, gridY: unit.y + 0.5, lift: 0.07)
            markerRoot.addChildNode(ring)
        }
        if let hunterID = session.selectedHunterID, let hunter = session.state.people.first(where: { $0.id == hunterID }) {
            let ring = GroundMarkers3D.selectionRing(radius: 0.72)
            ring.position = World3D.position(field: field, gridX: hunter.x + 0.5, gridY: hunter.y + 0.5, lift: 0.07)
            markerRoot.addChildNode(ring)
        }
        if let personID = session.selectedPersonID, session.selectedHunterID == nil, let person = session.state.people.first(where: { $0.id == personID }) {
            let ring = GroundMarkers3D.selectionRing(radius: 0.72)
            ring.position = World3D.position(field: field, gridX: person.x + 0.5, gridY: person.y + 0.5, lift: 0.07)
            markerRoot.addChildNode(ring)
        }
        if session.hasSelectedUnit, let inspection = session.selectedUnitInspection {
            let tag = GroundMarkers3D.nameTagBillboard(text: inspection.roleName)
            tag.name = "unitNameTag"
            if let unitID = session.selectedFieldUnitID, let unit = session.state.fieldUnit(id: unitID) {
                tag.position = World3D.position(field: field, gridX: unit.x + 0.5, gridY: unit.y + 0.5, lift: 2.3)
            } else if let personID = session.selectedHunterID ?? session.selectedPersonID, let person = session.state.people.first(where: { $0.id == personID }) {
                tag.position = World3D.position(field: field, gridX: person.x + 0.5, gridY: person.y + 0.5, lift: 2.3)
            } else {
                tag.position = World3D.tileCenter(field: field, session.state.castle?.center ?? GridPoint(50, 50), lift: 2.6)
            }
            markerRoot.addChildNode(tag)
        }
    }

    private func followGroundMarkers(_ session: GameSession) {
        let field = cachedField(for: session.state.map)
        if let unitID = session.selectedFieldUnitID, let unit = session.state.fieldUnit(id: unitID),
           let ring = markerRoot.childNodes.first(where: { $0.name == "groundSelectRing" && session.selectedBuildingID == nil }) {
            ring.position = World3D.position(field: field, gridX: unit.x + 0.5, gridY: unit.y + 0.5, lift: 0.07)
        }
        if let hunterID = session.selectedHunterID, let hunter = session.state.people.first(where: { $0.id == hunterID }),
           session.selectedBuildingID == nil, session.selectedFieldUnitID == nil,
           let ring = markerRoot.childNodes.first(where: { $0.name == "groundSelectRing" }) {
            ring.position = World3D.position(field: field, gridX: hunter.x + 0.5, gridY: hunter.y + 0.5, lift: 0.07)
        }
        if let personID = session.selectedPersonID, session.selectedHunterID == nil, session.selectedFieldUnitID == nil,
           let person = session.state.people.first(where: { $0.id == personID }),
           let ring = markerRoot.childNodes.first(where: { $0.name == "groundSelectRing" }) {
            ring.position = World3D.position(field: field, gridX: person.x + 0.5, gridY: person.y + 0.5, lift: 0.07)
        }
        if let tag = markerRoot.childNode(withName: "unitNameTag", recursively: false) {
            if let unitID = session.selectedFieldUnitID, let unit = session.state.fieldUnit(id: unitID) {
                tag.position = World3D.position(field: field, gridX: unit.x + 0.5, gridY: unit.y + 0.5, lift: 2.3)
            } else if let personID = session.selectedHunterID ?? session.selectedPersonID, let person = session.state.people.first(where: { $0.id == personID }) {
                tag.position = World3D.position(field: field, gridX: person.x + 0.5, gridY: person.y + 0.5, lift: 2.3)
            }
        }
    }

    private func progressBar(progress: Double) -> SCNNode {
        let width: CGFloat = 1.8
        let clamped = CGFloat(min(max(progress, 0), 1))
        let back = SCNBox(width: width, height: 0.12, length: 0.08, chamferRadius: 0.02)
        back.firstMaterial?.diffuse.contents = UIColor(white: 0.12, alpha: 0.85)
        back.firstMaterial?.lightingModel = .constant
        let node = SCNNode(geometry: back)
        node.constraints = [SCNBillboardConstraint()]
        node.castsShadow = false
        let fill = SCNBox(width: max(0.06, width * clamped), height: 0.08, length: 0.09, chamferRadius: 0.02)
        fill.firstMaterial?.diffuse.contents = UIColor(red: 0.38, green: 0.82, blue: 0.42, alpha: 1)
        fill.firstMaterial?.lightingModel = .constant
        let fillNode = SCNNode(geometry: fill)
        fillNode.position.x = Float((-width / 2) + (width * clamped) / 2)
        node.addChildNode(fillNode)
        return node
    }

    private func spinAnimatedParts(time: TimeInterval) {
        _ = time
    }

    private func cullAndPause(_ session: GameSession) {
        let pose = session.cameraPose
        let viewSize = session.cameraViewSize
        let lookAtY = cameraLookAtY(focusX: pose.focusX, focusZ: pose.focusZ)
        var ranked: [(id: Int, distance: Double, inView: Bool)] = []
        ranked.reserveCapacity(unitNodes.count)
        for (id, node) in unitNodes {
            let dx = Double(node.position.x) - pose.focusX
            let dz = Double(node.position.z) - pose.focusZ
            let distance = hypot(dx, dz)
            let inView = Camera3DMath.groundPointInView(
                worldX: Double(node.position.x),
                worldZ: Double(node.position.z),
                pose: pose,
                viewWidth: Double(max(viewSize.width, 1)),
                viewHeight: Double(max(viewSize.height, 1)),
                groundY: lookAtY,
                paddingMeters: 10
            )
            ranked.append((id, distance, inView))
        }
        let visibleNear = ranked
            .filter { $0.inView && $0.distance <= VillageLife.closeAnimationDistanceMeters }
            .sorted { $0.distance < $1.distance }
        var fullIDs = Set(visibleNear.prefix(VillageLife.maxFullSkeletonUnits).map(\.id))
        for item in ranked where item.inView && item.distance <= VillageLife.closeAnimationDistanceMeters && fullIDs.count < VillageLife.maxFullSkeletonUnits {
            fullIDs.insert(item.id)
        }
        for item in ranked {
            guard let node = unitNodes[item.id] else { continue }
            let rank = visibleNear.firstIndex(where: { $0.id == item.id }) ?? VillageLife.maxFullSkeletonUnits
            let lod = VillageLife.animationLOD(
                distanceMeters: item.distance,
                inFrustum: item.inView,
                rankAmongVisible: fullIDs.contains(item.id) ? rank : VillageLife.maxFullSkeletonUnits
            )
            library.pauseAnimations(on: node, paused: lod != .full)
        }
        refreshTreeShadowLOD(session)
    }

    /// Trees outside the sun's orthographic shadow volume cannot contribute a
    /// visible shadow, so they skip the 2048² shadow pass.
    private func refreshTreeShadowLOD(_ session: GameSession) {
        let focusX = session.cameraPose.focusX
        let focusZ = session.cameraPose.focusZ
        let radius = max(96.0, session.cameraPose.distance * 0.72) + 24
        let radius2 = radius * radius
        natureRoot.enumerateChildNodes { node, _ in
            guard let name = node.name, name.hasPrefix("tree-") else { return }
            if (node.value(forKey: "sapling") as? Bool) == true {
                node.castsShadow = false
                return
            }
            let dx = Double(node.position.x) - focusX
            let dz = Double(node.position.z) - focusZ
            node.castsShadow = dx * dx + dz * dz <= radius2
        }
    }

    private func ghostIsActive(_ session: GameSession) -> Bool {
        session.placingKind != nil || session.state.phase == .mapSelect || session.relocatingBuildingID != nil
    }
}
