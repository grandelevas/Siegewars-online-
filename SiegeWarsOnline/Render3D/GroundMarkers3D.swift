import SceneKit
import SiegeWarsCore
import UIKit

enum GroundMarkers3D {
    private static let shadowImage: UIImage = makeShadowImage()
    private static var captionCache: [String: UIImage] = [:]

    static func contactShadow(radius: CGFloat) -> SCNNode {
        let plane = SCNPlane(width: radius * 2, height: radius * 2)
        let material = SCNMaterial()
        material.diffuse.contents = shadowImage
        material.lightingModel = .constant
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        material.transparencyMode = .aOne
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.name = "contactShadow"
        node.eulerAngles.x = -.pi / 2
        node.castsShadow = false
        node.renderingOrder = 5
        return node
    }

    static func attachContactShadow(to node: SCNNode, radius: CGFloat, y: Float = 0.04) {
        if node.childNode(withName: "contactShadow", recursively: false) != nil { return }
        let shadow = contactShadow(radius: radius)
        shadow.position = SCNVector3(0, y, 0)
        node.addChildNode(shadow)
    }

    static func selectionRing(radius: CGFloat) -> SCNNode {
        let ring = SCNTorus(ringRadius: radius, pipeRadius: 0.055)
        let color = UIColor(red: 0.98, green: 0.86, blue: 0.28, alpha: 1)
        ring.firstMaterial?.diffuse.contents = color
        ring.firstMaterial?.emission.contents = color
        ring.firstMaterial?.lightingModel = .constant
        let node = SCNNode(geometry: ring)
        node.name = "groundSelectRing"
        node.castsShadow = false
        return node
    }

    static func moveMarker() -> SCNNode {
        let ring = SCNTorus(ringRadius: 0.95, pipeRadius: 0.07)
        let color = UIColor(red: 0.35, green: 0.95, blue: 0.55, alpha: 1)
        ring.firstMaterial?.diffuse.contents = color
        ring.firstMaterial?.emission.contents = color
        ring.firstMaterial?.lightingModel = .constant
        let node = SCNNode(geometry: ring)
        node.name = "moveTargetMarker"
        let disc = SCNCylinder(radius: 0.28, height: 0.04)
        disc.firstMaterial?.diffuse.contents = color
        disc.firstMaterial?.emission.contents = color
        disc.firstMaterial?.lightingModel = .constant
        let cap = SCNNode(geometry: disc)
        node.addChildNode(cap)
        node.castsShadow = false
        return node
    }

    /// Animated floating Zzz used for paused workplaces now and reusable for
    /// nighttime village sleep in a later version.
    static func sleepBillboard() -> SCNNode {
        let image = sleepImage()
        let plane = SCNPlane(width: 1.35, height: 1.05)
        let material = SCNMaterial()
        material.diffuse.contents = image
        material.lightingModel = .constant
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.name = "sleepBillboard"
        node.constraints = [SCNBillboardConstraint()]
        node.castsShadow = false
        node.renderingOrder = 32
        let up = SCNAction.moveBy(x: 0, y: 0.28, z: 0, duration: 0.9)
        up.timingMode = .easeInEaseOut
        let down = SCNAction.moveBy(x: 0, y: -0.28, z: 0, duration: 0.9)
        down.timingMode = .easeInEaseOut
        node.runAction(.repeatForever(.sequence([up, down])))
        return node
    }

    static func nameTagBillboard(text: String) -> SCNNode {
        statusBillboard(text: text, fill: UIColor(red: 0.16, green: 0.14, blue: 0.10, alpha: 0.88), width: 2.8)
    }

    static func statusBillboard(text: String, fill: UIColor, width: CGFloat = 3.4) -> SCNNode {
        let image = captionImage(text: text, fill: fill)
        let aspect = image.size.height / max(image.size.width, 1)
        let plane = SCNPlane(width: width, height: width * aspect)
        let material = SCNMaterial()
        material.diffuse.contents = image
        material.lightingModel = .constant
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.name = "statusBillboard"
        node.constraints = [SCNBillboardConstraint()]
        node.castsShadow = false
        node.renderingOrder = 30
        return node
    }

    private static func captionImage(text: String, fill: UIColor) -> UIImage {
        let key = "\(text)|\(fill)"
        if let cached = captionCache[key] { return cached }
        let font = UIFont.systemFont(ofSize: 22, weight: .heavy)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor.white
        ]
        let textSize = (text as NSString).size(withAttributes: attributes)
        let size = CGSize(width: ceil(textSize.width) + 18, height: ceil(textSize.height) + 10)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { _ in
            let rect = CGRect(origin: .zero, size: size)
            fill.setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: 8).fill()
            (text as NSString).draw(at: CGPoint(x: 9, y: 5), withAttributes: attributes)
        }
        captionCache[key] = image
        return image
    }

    private static func sleepImage() -> UIImage {
        let size = CGSize(width: 128, height: 96)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            let bubble = UIBezierPath(roundedRect: CGRect(x: 8, y: 10, width: 112, height: 72), cornerRadius: 18)
            UIColor(red: 0.18, green: 0.22, blue: 0.38, alpha: 0.88).setFill()
            bubble.fill()
            UIColor(red: 0.78, green: 0.84, blue: 1.0, alpha: 0.95).setStroke()
            bubble.lineWidth = 3
            bubble.stroke()
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 34, weight: .heavy),
                .foregroundColor: UIColor.white
            ]
            ("Zzz" as NSString).draw(at: CGPoint(x: 34, y: 26), withAttributes: attrs)
        }
    }

    private static func makeShadowImage() -> UIImage {
        let size = CGSize(width: 64, height: 64)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let colors = [
                UIColor(white: 0, alpha: 0.42).cgColor,
                UIColor(white: 0, alpha: 0.18).cgColor,
                UIColor(white: 0, alpha: 0).cgColor
            ] as CFArray
            let space = CGColorSpaceCreateDeviceRGB()
            guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.55, 1]) else { return }
            ctx.cgContext.drawRadialGradient(
                gradient,
                startCenter: CGPoint(x: 32, y: 32),
                startRadius: 0,
                endCenter: CGPoint(x: 32, y: 32),
                endRadius: 32,
                options: []
            )
        }
    }
}
