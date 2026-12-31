import SceneKit
import SiegeWarsCore
import UIKit

enum CarriedGood3D {
    static func attach(good: Good?, to node: SCNNode, donkey: Bool) {
        let name = donkey ? "donkeyCargo" : "handCargo"
        if let existing = node.childNode(withName: name, recursively: false) {
            if existing.value(forKey: "good") as? String == good?.rawValue {
                return
            }
            existing.removeFromParentNode()
        }
        guard let good else { return }
        let prop = makeProp(good: good, donkey: donkey)
        prop.name = name
        prop.setValue(good.rawValue, forKey: "good")
        prop.castsShadow = false
        node.addChildNode(prop)
    }

    static func attachFishingRod(to node: SCNNode, visible: Bool) {
        let name = "fishingRod"
        if !visible {
            node.childNode(withName: name, recursively: false)?.removeFromParentNode()
            return
        }
        if node.childNode(withName: name, recursively: false) != nil { return }
        let rod = SCNCylinder(radius: 0.018, height: 1.15)
        rod.firstMaterial?.diffuse.contents = UIColor(red: 0.42, green: 0.28, blue: 0.12, alpha: 1)
        rod.firstMaterial?.lightingModel = .physicallyBased
        let rodNode = SCNNode(geometry: rod)
        rodNode.name = name
        rodNode.eulerAngles.x = .pi / 2.6
        rodNode.position = SCNVector3(0.22, 0.92, 0.28)
        rodNode.castsShadow = false
        node.addChildNode(rodNode)
    }

    private static func makeProp(good: Good, donkey: Bool) -> SCNNode {
        let rgb = CarriedGoodVisual.rgb(for: good)
        let color = UIColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1)
        let geometry: SCNGeometry
        switch good {
        case .logs:
            geometry = SCNCylinder(radius: 0.08, height: 0.62)
        case .planks:
            geometry = SCNBox(width: 0.42, height: 0.08, length: 0.22, chamferRadius: 0.01)
        case .stone, .coal, .ironOre, .goldOre:
            geometry = SCNBox(width: 0.22, height: 0.16, length: 0.18, chamferRadius: 0.03)
        case .water:
            geometry = SCNCylinder(radius: 0.11, height: 0.18)
        case .wheat, .flour, .bread:
            geometry = SCNSphere(radius: 0.13)
        case .pig, .meat, .fish:
            geometry = SCNBox(width: 0.28, height: 0.12, length: 0.16, chamferRadius: 0.04)
        case .sword, .spear, .bow, .arrows:
            geometry = SCNBox(width: 0.08, height: 0.08, length: 0.46, chamferRadius: 0.01)
        case .shield, .armor, .lightArmor:
            geometry = SCNBox(width: 0.24, height: 0.28, length: 0.08, chamferRadius: 0.02)
        case .iron, .gold, .coins:
            geometry = SCNBox(width: 0.2, height: 0.08, length: 0.12, chamferRadius: 0.02)
        }
        geometry.firstMaterial?.diffuse.contents = color
        geometry.firstMaterial?.lightingModel = .physicallyBased
        let node = SCNNode(geometry: geometry)
        if donkey {
            node.position = SCNVector3(0.0, 0.92, -0.08)
            node.scale = SCNVector3(1.15, 1.15, 1.15)
        } else {
            node.position = SCNVector3(0.28, 0.78, 0.18)
        }
        node.castsShadow = false
        return node
    }
}
