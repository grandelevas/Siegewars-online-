import SceneKit
import SiegeWarsCore
import UIKit

enum GroundMarkers3D {
    private static let shadowImage: UIImage = makeShadowImage()
    private static var captionCache: [String: UIImage] = [:]
    private static var sleepCloudCache: [Int: UIImage] = [:]
    private static var missingResourceCache: UIImage?
    private static let badgeLock = NSLock()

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

    /// Three ascending sleep clouds, each holding a progressively larger Z.
    static func sleepBillboard() -> SCNNode {
        let root = SCNNode()
        root.name = "sleepBillboard"
        root.castsShadow = false
        root.renderingOrder = 100
        let clouds: [(scale: CGFloat, letter: CGFloat, x: Float, y: Float, delay: TimeInterval)] = [
            (0.46, 18, -0.34, 0.00, 0.00),
            (0.62, 24, 0.02, 0.40, 0.16),
            (0.82, 32, 0.38, 0.86, 0.32)
        ]
        for cloud in clouds {
            let node = sleepCloudBillboard(scale: cloud.scale, letterSize: cloud.letter)
            node.position = SCNVector3(cloud.x, cloud.y, 0)
            let up = SCNAction.moveBy(x: 0.02, y: 0.22, z: 0, duration: 1.05)
            up.timingMode = .easeInEaseOut
            let down = SCNAction.moveBy(x: -0.02, y: -0.22, z: 0, duration: 1.05)
            down.timingMode = .easeInEaseOut
            node.runAction(.sequence([
                .wait(duration: cloud.delay),
                .repeatForever(.sequence([up, down]))
            ]))
            root.addChildNode(node)
        }
        return root
    }

    private static func sleepCloudBillboard(scale: CGFloat, letterSize: CGFloat) -> SCNNode {
        let image = sleepCloudImage(letterSize: letterSize)
        let plane = SCNPlane(width: scale, height: scale * 0.78)
        let material = SCNMaterial()
        material.diffuse.contents = image
        material.lightingModel = .constant
        material.blendMode = .alpha
        material.readsFromDepthBuffer = false
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.name = "sleepCloud"
        node.constraints = [SCNBillboardConstraint()]
        node.castsShadow = false
        node.renderingOrder = 100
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
        material.readsFromDepthBuffer = false
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.name = "statusBillboard"
        node.constraints = [SCNBillboardConstraint()]
        node.castsShadow = false
        node.renderingOrder = 100
        return node
    }

    /// Compact amber/red crate badge used instead of the "Brak surowca" caption.
    static func missingResourceBillboard() -> SCNNode {
        let image = missingResourceImage()
        let plane = SCNPlane(width: 1.15, height: 1.15)
        let material = SCNMaterial()
        material.diffuse.contents = image
        material.lightingModel = .constant
        material.blendMode = .alpha
        material.readsFromDepthBuffer = false
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.name = "missingResourceBillboard"
        node.constraints = [SCNBillboardConstraint()]
        node.castsShadow = false
        node.renderingOrder = 100
        return node
    }

    static func statusLift(for building: Building) -> Float {
        if building.isQueuedConstruction {
            return 6.4
        }
        switch building.kind {
        case .castle:
            return 6.2 + Float(max(1, building.level)) * 0.72
        case .defenseTower:
            return 6.8
        case .wall, .gate:
            return 4.8
        default:
            return 5.4 + Float(max(0, building.level - 1)) * 0.28
        }
    }

    static func prepareOverlay(_ node: SCNNode) {
        node.renderingOrder = 100
        node.geometry?.materials.forEach { material in
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
        }
        node.childNodes.forEach(prepareOverlay)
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

    private static func missingResourceImage() -> UIImage {
        badgeLock.lock()
        if let cached = missingResourceCache {
            badgeLock.unlock()
            return cached
        }
        badgeLock.unlock()
        let size = CGSize(width: 128, height: 128)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { _ in
            let bubble = UIBezierPath(roundedRect: CGRect(x: 10, y: 10, width: 108, height: 108), cornerRadius: 24)
            UIColor(red: 0.42, green: 0.16, blue: 0.10, alpha: 0.92).setFill()
            bubble.fill()
            UIColor(red: 0.96, green: 0.72, blue: 0.28, alpha: 0.98).setStroke()
            bubble.lineWidth = 5
            bubble.stroke()

            let crate = UIBezierPath(roundedRect: CGRect(x: 34, y: 40, width: 60, height: 50), cornerRadius: 6)
            UIColor(red: 0.86, green: 0.58, blue: 0.22, alpha: 1).setFill()
            crate.fill()
            UIColor(red: 0.48, green: 0.28, blue: 0.10, alpha: 1).setStroke()
            crate.lineWidth = 3
            crate.stroke()
            let lid = UIBezierPath()
            lid.move(to: CGPoint(x: 34, y: 54))
            lid.addLine(to: CGPoint(x: 94, y: 54))
            lid.lineWidth = 3
            lid.stroke()

            let slash = UIBezierPath()
            slash.move(to: CGPoint(x: 40, y: 86))
            slash.addLine(to: CGPoint(x: 90, y: 38))
            UIColor(red: 0.82, green: 0.16, blue: 0.12, alpha: 1).setStroke()
            slash.lineWidth = 7
            slash.lineCapStyle = .round
            slash.stroke()
        }
        badgeLock.lock()
        missingResourceCache = image
        badgeLock.unlock()
        return image
    }

    private static func sleepCloudImage(letterSize: CGFloat) -> UIImage {
        let key = Int(letterSize.rounded())
        badgeLock.lock()
        if let cached = sleepCloudCache[key] {
            badgeLock.unlock()
            return cached
        }
        badgeLock.unlock()
        let size = CGSize(width: 128, height: 100)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { _ in
            let fill = UIColor(red: 0.90, green: 0.93, blue: 1.0, alpha: 0.94)
            let stroke = UIColor(red: 0.42, green: 0.52, blue: 0.78, alpha: 0.95)
            fill.setFill()
            stroke.setStroke()
            let puffs = [
                CGRect(x: 18, y: 38, width: 46, height: 40),
                CGRect(x: 42, y: 22, width: 52, height: 48),
                CGRect(x: 70, y: 36, width: 42, height: 38),
                CGRect(x: 30, y: 48, width: 70, height: 36)
            ]
            for puff in puffs {
                let path = UIBezierPath(ovalIn: puff)
                path.fill()
            }
            for puff in puffs {
                let path = UIBezierPath(ovalIn: puff.insetBy(dx: 1.2, dy: 1.2))
                path.lineWidth = 2.4
                path.stroke()
            }
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: letterSize, weight: .heavy),
                .foregroundColor: UIColor(red: 0.22, green: 0.28, blue: 0.48, alpha: 1)
            ]
            let letter = "Z" as NSString
            let textSize = letter.size(withAttributes: attrs)
            letter.draw(
                at: CGPoint(x: (size.width - textSize.width) * 0.5, y: (size.height - textSize.height) * 0.52),
                withAttributes: attrs
            )
        }
        badgeLock.lock()
        sleepCloudCache[key] = image
        badgeLock.unlock()
        return image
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
