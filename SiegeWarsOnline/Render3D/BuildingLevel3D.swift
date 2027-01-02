import SceneKit
import SiegeWarsCore
import UIKit

/// Progressive 3D dressing for castle levels 1–5 and every other building's
/// levels 1–3. Decorations sit on the building wrapper so a completed upgrade
/// rebuilds the map node immediately.
enum BuildingLevel3D {
    static func decorate(_ root: SCNNode, kind: BuildingKind, level: Int, footprint: GridSize) {
        root.childNode(withName: "levelDressing", recursively: false)?.removeFromParentNode()
        let dressing = SCNNode()
        dressing.name = "levelDressing"
        let width = Float(max(footprint.width, 1)) * Float(Heightfield3D.metersPerTile)
        let depth = Float(max(footprint.height, 1)) * Float(Heightfield3D.metersPerTile)
        let clamped = max(1, level)

        addFoundation(to: dressing, width: width, depth: depth, level: clamped, stone: kind == .castle || kind.isDefenseLike)
        if kind == .castle {
            dressCastle(dressing, width: width, depth: depth, level: min(clamped, 5))
        } else if kind == .wall || kind == .gate || kind == .defenseTower {
            dressDefense(dressing, kind: kind, width: width, depth: depth, level: min(clamped, 3))
        } else {
            dressCivilian(dressing, kind: kind, width: width, depth: depth, level: min(clamped, 3))
        }
        root.addChildNode(dressing)
    }

    private static func dressCastle(_ root: SCNNode, width: Float, depth: Float, level: Int) {
        if level >= 1 {
            root.addChildNode(keepCap(width: width * 0.28, height: 1.1 + Float(level) * 0.35, timber: level == 1))
        }
        if level >= 2 {
            for corner in corners(width: width * 0.42, depth: depth * 0.42) {
                root.addChildNode(watchtower(at: corner, height: 2.4 + Float(level) * 0.45, radius: 0.55))
            }
        }
        if level >= 3 {
            addBattlements(to: root, width: width * 0.78, depth: depth * 0.78, y: 2.6 + Float(level) * 0.2, count: 10)
            root.addChildNode(banner(at: SCNVector3(width * 0.22, 3.4, 0), gold: false))
        }
        if level >= 4 {
            for corner in corners(width: width * 0.46, depth: depth * 0.46) {
                root.addChildNode(watchtower(at: corner, height: 4.6, radius: 0.72))
            }
            root.addChildNode(banner(at: SCNVector3(-width * 0.22, 4.2, 0), gold: false))
        }
        if level >= 5 {
            root.addChildNode(keepCap(width: width * 0.22, height: 2.4, timber: false, gilded: true))
            root.addChildNode(banner(at: SCNVector3(0, 5.6, depth * 0.18), gold: true))
            addBattlements(to: root, width: width * 0.88, depth: depth * 0.88, y: 3.4, count: 14)
            for corner in corners(width: width * 0.48, depth: depth * 0.48) {
                root.addChildNode(pennant(at: SCNVector3(corner.x, 5.3, corner.z)))
            }
        }
    }

    private static func dressDefense(_ root: SCNNode, kind: BuildingKind, width: Float, depth: Float, level: Int) {
        if level >= 2 {
            addBattlements(to: root, width: width * 0.9, depth: max(depth * 0.7, 0.8), y: kind == .defenseTower ? 3.4 : 1.8, count: kind == .gate ? 6 : 4)
        }
        if level >= 3 {
            root.addChildNode(banner(at: SCNVector3(0, kind == .defenseTower ? 4.4 : 2.4, 0), gold: false))
            if kind == .defenseTower {
                root.addChildNode(watchtower(at: SCNVector3(0, 0, 0), height: 5.2, radius: 0.85))
            }
        }
    }

    private static func dressCivilian(_ root: SCNNode, kind: BuildingKind, width: Float, depth: Float, level: Int) {
        if level >= 2 {
            root.addChildNode(chimney(at: SCNVector3(width * 0.18, 2.3, -depth * 0.12)))
            if kind == .smallHouse || kind == .mediumHouse || kind == .largeHouse || kind == .granary {
                root.addChildNode(dormer(at: SCNVector3(0, 2.5, depth * 0.12)))
            }
        }
        if level >= 3 {
            root.addChildNode(banner(at: SCNVector3(-width * 0.28, 2.6, depth * 0.22), gold: false))
            root.addChildNode(lantern(at: SCNVector3(width * 0.3, 1.6, depth * 0.28)))
            if kind == .barracks || kind == .weaponsmith || kind == .armorer {
                addBattlements(to: root, width: width * 0.7, depth: depth * 0.7, y: 2.8, count: 6)
            }
        }
    }

    private static func addFoundation(to root: SCNNode, width: Float, depth: Float, level: Int, stone: Bool) {
        let height: CGFloat = level >= 2 ? 0.28 : 0.16
        let box = SCNBox(width: CGFloat(width * 0.92), height: height, length: CGFloat(depth * 0.92), chamferRadius: 0.04)
        box.firstMaterial?.diffuse.contents = stone || level >= 2
            ? UIColor(red: 0.52, green: 0.50, blue: 0.46, alpha: 1)
            : UIColor(red: 0.42, green: 0.30, blue: 0.18, alpha: 1)
        box.firstMaterial?.lightingModel = .lambert
        let node = SCNNode(geometry: box)
        node.position.y = Float(height) * 0.5
        node.castsShadow = true
        root.addChildNode(node)
    }

    private static func keepCap(width: Float, height: Float, timber: Bool, gilded: Bool = false) -> SCNNode {
        let box = SCNBox(width: CGFloat(width), height: CGFloat(height), length: CGFloat(width), chamferRadius: 0.06)
        if gilded {
            box.firstMaterial?.diffuse.contents = UIColor(red: 0.78, green: 0.64, blue: 0.28, alpha: 1)
        } else if timber {
            box.firstMaterial?.diffuse.contents = UIColor(red: 0.46, green: 0.32, blue: 0.18, alpha: 1)
        } else {
            box.firstMaterial?.diffuse.contents = UIColor(red: 0.58, green: 0.56, blue: 0.52, alpha: 1)
        }
        box.firstMaterial?.lightingModel = .lambert
        let node = SCNNode(geometry: box)
        node.position.y = 2.4 + height * 0.5
        node.castsShadow = true
        return node
    }

    private static func watchtower(at position: SCNVector3, height: Float, radius: Float) -> SCNNode {
        let cylinder = SCNCylinder(radius: CGFloat(radius), height: CGFloat(height))
        cylinder.firstMaterial?.diffuse.contents = UIColor(red: 0.55, green: 0.53, blue: 0.48, alpha: 1)
        cylinder.firstMaterial?.lightingModel = .lambert
        let node = SCNNode(geometry: cylinder)
        node.position = SCNVector3(position.x, height * 0.5, position.z)
        node.castsShadow = true
        let cap = SCNCone(topRadius: 0.02, bottomRadius: CGFloat(radius + 0.12), height: 0.7)
        cap.firstMaterial?.diffuse.contents = UIColor(red: 0.28, green: 0.34, blue: 0.48, alpha: 1)
        cap.firstMaterial?.lightingModel = .lambert
        let roof = SCNNode(geometry: cap)
        roof.position.y = height * 0.5 + 0.3
        node.addChildNode(roof)
        return node
    }

    private static func addBattlements(to root: SCNNode, width: Float, depth: Float, y: Float, count: Int) {
        let merlon = SCNBox(width: 0.28, height: 0.38, length: 0.22, chamferRadius: 0.02)
        merlon.firstMaterial?.diffuse.contents = UIColor(red: 0.60, green: 0.58, blue: 0.52, alpha: 1)
        merlon.firstMaterial?.lightingModel = .lambert
        for i in 0..<count {
            let t = Float(i) / Float(max(count - 1, 1))
            let node = SCNNode(geometry: merlon)
            if i % 2 == 0 {
                node.position = SCNVector3(-width * 0.5 + t * width, y, depth * 0.5)
            } else {
                node.position = SCNVector3(width * 0.5, y, -depth * 0.5 + t * depth)
            }
            node.castsShadow = false
            root.addChildNode(node)
        }
    }

    private static func banner(at position: SCNVector3, gold: Bool) -> SCNNode {
        let pole = SCNCylinder(radius: 0.04, height: 1.6)
        pole.firstMaterial?.diffuse.contents = UIColor(red: 0.32, green: 0.22, blue: 0.12, alpha: 1)
        pole.firstMaterial?.lightingModel = .lambert
        let node = SCNNode(geometry: pole)
        node.position = position
        let cloth = SCNBox(width: 0.08, height: 0.7, length: 0.55, chamferRadius: 0.01)
        cloth.firstMaterial?.diffuse.contents = gold
            ? UIColor(red: 0.92, green: 0.76, blue: 0.22, alpha: 1)
            : UIColor(red: 0.62, green: 0.14, blue: 0.16, alpha: 1)
        cloth.firstMaterial?.lightingModel = .lambert
        let flag = SCNNode(geometry: cloth)
        flag.position = SCNVector3(0.08, 0.35, 0.28)
        node.addChildNode(flag)
        node.castsShadow = false
        return node
    }

    private static func pennant(at position: SCNVector3) -> SCNNode {
        banner(at: position, gold: true)
    }

    private static func chimney(at position: SCNVector3) -> SCNNode {
        let box = SCNBox(width: 0.32, height: 0.9, length: 0.32, chamferRadius: 0.03)
        box.firstMaterial?.diffuse.contents = UIColor(red: 0.45, green: 0.28, blue: 0.22, alpha: 1)
        box.firstMaterial?.lightingModel = .lambert
        let node = SCNNode(geometry: box)
        node.position = position
        node.castsShadow = false
        return node
    }

    private static func dormer(at position: SCNVector3) -> SCNNode {
        let box = SCNBox(width: 0.7, height: 0.45, length: 0.55, chamferRadius: 0.04)
        box.firstMaterial?.diffuse.contents = UIColor(red: 0.38, green: 0.26, blue: 0.16, alpha: 1)
        box.firstMaterial?.lightingModel = .lambert
        let node = SCNNode(geometry: box)
        node.position = position
        node.castsShadow = false
        return node
    }

    private static func lantern(at position: SCNVector3) -> SCNNode {
        let box = SCNBox(width: 0.16, height: 0.28, length: 0.16, chamferRadius: 0.02)
        box.firstMaterial?.diffuse.contents = UIColor(red: 0.95, green: 0.82, blue: 0.38, alpha: 1)
        box.firstMaterial?.emission.contents = UIColor(red: 0.95, green: 0.78, blue: 0.28, alpha: 1)
        box.firstMaterial?.lightingModel = .constant
        let node = SCNNode(geometry: box)
        node.position = position
        return node
    }

    private static func corners(width: Float, depth: Float) -> [SCNVector3] {
        [
            SCNVector3(width, 0, depth),
            SCNVector3(width, 0, -depth),
            SCNVector3(-width, 0, depth),
            SCNVector3(-width, 0, -depth)
        ]
    }
}

private extension BuildingKind {
    var isDefenseLike: Bool {
        self == .wall || self == .gate || self == .defenseTower
    }
}
