import SceneKit
import SiegeWarsCore
import UIKit

/// Shared wall meshes that span a full tile, auto-orient to neighboring
/// defenses, and cap corners, junctions, ends, gates, and towers with stone
/// pillars. Geometries and materials are reused so the village stays at 60 FPS.
enum WallMesh3D {
    static let tileMeters = Float(Heightfield3D.metersPerTile)
    static let spanMeters = tileMeters * 1.08
    static let towerJoinMeters: Float = 0.72
    static let thicknessMeters: Float = 1.24
    static let fallbackHeight: Float = 2.55
    static let pillarWidth: Float = 1.32
    static let pillarHeight: Float = 2.92

    private static let stoneMaterial: SCNMaterial = {
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(red: 0.56, green: 0.53, blue: 0.47, alpha: 1)
        material.lightingModel = .lambert
        material.locksAmbientWithDiffuse = true
        return material
    }()

    private static let trimMaterial: SCNMaterial = {
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(red: 0.48, green: 0.45, blue: 0.40, alpha: 1)
        material.lightingModel = .lambert
        material.locksAmbientWithDiffuse = true
        return material
    }()

    private static let fallbackWallGeometry: SCNBox = {
        let box = SCNBox(
            width: CGFloat(spanMeters),
            height: CGFloat(fallbackHeight),
            length: CGFloat(thicknessMeters),
            chamferRadius: 0.04
        )
        box.materials = [stoneMaterial]
        return box
    }()

    private static let pillarGeometry: SCNBox = {
        let box = SCNBox(
            width: CGFloat(pillarWidth),
            height: CGFloat(pillarHeight),
            length: CGFloat(pillarWidth),
            chamferRadius: 0.05
        )
        box.materials = [stoneMaterial]
        return box
    }()

    private static let pillarCapGeometry: SCNBox = {
        let box = SCNBox(
            width: CGFloat(pillarWidth + 0.16),
            height: 0.28,
            length: CGFloat(pillarWidth + 0.16),
            chamferRadius: 0.03
        )
        box.materials = [trimMaterial]
        return box
    }()

    static func makeWallNode(
        library: Model3DLibrary,
        connections: WallLink.Neighbors,
        constructing: Bool = false
    ) -> SCNNode {
        let root = SCNNode()
        root.name = "wallMesh"
        let axes = drawnAxes(for: connections)
        for axis in axes {
            root.addChildNode(makeSegment(library: library, axis: axis))
        }
        if connections.needsPillar || axes.count > 1 {
            root.addChildNode(makePillar())
        }
        addTowerJoins(to: root, connections: connections)
        if constructing {
            root.opacity = 0.74
        }
        root.castsShadow = true
        return root
    }

    /// Stone stubs that run from a 2×2 tower face into every adjacent wall tile.
    static func makeTowerConnectors(
        library: Model3DLibrary,
        faces: WallLink.Neighbors,
        constructing: Bool = false
    ) -> SCNNode {
        let root = SCNNode()
        root.name = "towerConnectors"
        let half = tileMeters
        if faces.east != nil {
            root.addChildNode(makeJoin(library: library, axis: .eastWest, offset: SCNVector3(half + towerJoinMeters * 0.35, 0, 0)))
        }
        if faces.west != nil {
            root.addChildNode(makeJoin(library: library, axis: .eastWest, offset: SCNVector3(-(half + towerJoinMeters * 0.35), 0, 0)))
        }
        if faces.south != nil {
            root.addChildNode(makeJoin(library: library, axis: .northSouth, offset: SCNVector3(0, 0, half + towerJoinMeters * 0.35)))
        }
        if faces.north != nil {
            root.addChildNode(makeJoin(library: library, axis: .northSouth, offset: SCNVector3(0, 0, -(half + towerJoinMeters * 0.35))))
        }
        if constructing {
            root.opacity = 0.74
        }
        return root
    }

    static func occupancy(from buildings: [Building], extraWallTiles: Set<GridPoint> = [], ignoringBuildingID: Int? = nil) -> (GridPoint) -> BuildingKind? {
        { point in
            if extraWallTiles.contains(point) { return .wall }
            guard let building = buildings.first(where: { $0.id != ignoringBuildingID && $0.tiles.contains(point) }) else {
                return nil
            }
            return WallLink.isConnector(building.kind) ? building.kind : nil
        }
    }

    static func occupancy(from buildings: [BattleBuilding]) -> (GridPoint) -> BuildingKind? {
        { point in
            guard let building = buildings.first(where: { $0.hp > 0 && $0.tiles.contains(point) }) else {
                return nil
            }
            return WallLink.isConnector(building.kind) ? building.kind : nil
        }
    }

    private static func drawnAxes(for connections: WallLink.Neighbors) -> [WallLink.Axis] {
        var axes: [WallLink.Axis] = []
        if connections.runsEastWest { axes.append(.eastWest) }
        if connections.runsNorthSouth { axes.append(.northSouth) }
        if axes.isEmpty {
            axes.append(connections.primaryAxis)
        }
        return axes
    }

    private static func addTowerJoins(to root: SCNNode, connections: WallLink.Neighbors) {
        let reach = tileMeters * 0.5 + towerJoinMeters * 0.5
        if connections.east == .defenseTower {
            root.addChildNode(makeJoinBox(axis: .eastWest, offset: SCNVector3(reach, 0, 0)))
        }
        if connections.west == .defenseTower {
            root.addChildNode(makeJoinBox(axis: .eastWest, offset: SCNVector3(-reach, 0, 0)))
        }
        if connections.south == .defenseTower {
            root.addChildNode(makeJoinBox(axis: .northSouth, offset: SCNVector3(0, 0, reach)))
        }
        if connections.north == .defenseTower {
            root.addChildNode(makeJoinBox(axis: .northSouth, offset: SCNVector3(0, 0, -reach)))
        }
    }

    private static func makeJoin(library: Model3DLibrary, axis: WallLink.Axis, offset: SCNVector3) -> SCNNode {
        let join = makeSegment(library: library, axis: axis)
        join.position = offset
        join.name = "towerJoin"
        return join
    }

    private static func makeJoinBox(axis: WallLink.Axis, offset: SCNVector3) -> SCNNode {
        let length = CGFloat(towerJoinMeters + 0.28)
        let box = SCNBox(
            width: axis == .eastWest ? length : CGFloat(thicknessMeters),
            height: CGFloat(fallbackHeight),
            length: axis == .eastWest ? CGFloat(thicknessMeters) : length,
            chamferRadius: 0.04
        )
        box.materials = [stoneMaterial]
        let node = SCNNode(geometry: box)
        node.name = "towerJoin"
        node.position = SCNVector3(offset.x, fallbackHeight * 0.5, offset.z)
        node.castsShadow = true
        return node
    }

    private static func makeSegment(library: Model3DLibrary, axis: WallLink.Axis) -> SCNNode {
        let segment: SCNNode
        if let model = library.instantiateStatic("buildings/wall") {
            stretch(model, axis: axis)
            segment = model
        } else {
            library.requestLoad("buildings/wall")
            let node = SCNNode(geometry: fallbackWallGeometry)
            node.name = "placeholder-wall"
            node.position.y = fallbackHeight * 0.5
            if axis == .northSouth {
                node.eulerAngles.y = Float.pi / 2
            }
            segment = node
        }
        segment.castsShadow = true
        return segment
    }

    private static func stretch(_ model: SCNNode, axis: WallLink.Axis) {
        let size = nativeSize(of: model)
        let scaleX = spanMeters / max(size.x, 0.1)
        let scaleZ = thicknessMeters / max(size.z, 0.1)
        model.scale = SCNVector3(scaleX, 1, scaleZ)
        if axis == .northSouth {
            model.eulerAngles.y = Float.pi / 2
        }
        model.castsShadow = true
    }

    private static func makePillar() -> SCNNode {
        let pillar = SCNNode(geometry: pillarGeometry)
        pillar.name = "wallPillar"
        pillar.position.y = pillarHeight * 0.5
        pillar.castsShadow = true
        let cap = SCNNode(geometry: pillarCapGeometry)
        cap.position.y = pillarHeight * 0.5 + 0.08
        cap.castsShadow = true
        pillar.addChildNode(cap)
        return pillar
    }

    private static func nativeSize(of node: SCNNode) -> SCNVector3 {
        var minV = SCNVector3(
            Float.greatestFiniteMagnitude,
            Float.greatestFiniteMagnitude,
            Float.greatestFiniteMagnitude
        )
        var maxV = SCNVector3(
            -Float.greatestFiniteMagnitude,
            -Float.greatestFiniteMagnitude,
            -Float.greatestFiniteMagnitude
        )
        var found = false
        node.enumerateHierarchy { child, _ in
            guard child.geometry != nil else { return }
            let box = child.boundingBox
            let corners = [
                SCNVector3(box.min.x, box.min.y, box.min.z),
                SCNVector3(box.min.x, box.min.y, box.max.z),
                SCNVector3(box.min.x, box.max.y, box.min.z),
                SCNVector3(box.min.x, box.max.y, box.max.z),
                SCNVector3(box.max.x, box.min.y, box.min.z),
                SCNVector3(box.max.x, box.min.y, box.max.z),
                SCNVector3(box.max.x, box.max.y, box.min.z),
                SCNVector3(box.max.x, box.max.y, box.max.z)
            ]
            for corner in corners {
                let world = child.convertPosition(corner, to: node)
                minV.x = min(minV.x, world.x)
                minV.y = min(minV.y, world.y)
                minV.z = min(minV.z, world.z)
                maxV.x = max(maxV.x, world.x)
                maxV.y = max(maxV.y, world.y)
                maxV.z = max(maxV.z, world.z)
                found = true
            }
        }
        if found {
            return SCNVector3(max(maxV.x - minV.x, 0.1), max(maxV.y - minV.y, 0.1), max(maxV.z - minV.z, 0.1))
        }
        let box = node.boundingBox
        return SCNVector3(
            max(box.max.x - box.min.x, 0.1),
            max(box.max.y - box.min.y, 0.1),
            max(box.max.z - box.min.z, 0.1)
        )
    }
}
