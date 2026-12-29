import SceneKit
import SiegeWarsCore
import UIKit

final class Lighting3DRig {
    let sunNode = SCNNode()
    let ambientNode = SCNNode()
    let fillNode = SCNNode()
    let cameraNode = SCNNode()
    let camera = SCNCamera()

    func install(in scene: SCNScene) {
        scene.background.contents = UIColor(red: 0.62, green: 0.78, blue: 0.92, alpha: 1)
        scene.fogStartDistance = CGFloat(Camera3DMath.fogStartDistance)
        scene.fogEndDistance = CGFloat(Camera3DMath.fogEndDistance)
        scene.fogDensityExponent = 1.1
        scene.fogColor = UIColor(red: 0.62, green: 0.78, blue: 0.92, alpha: 1)
        scene.lightingEnvironment.contents = UIColor(red: 0.72, green: 0.82, blue: 0.95, alpha: 1)
        scene.lightingEnvironment.intensity = 1.15

        let sun = SCNLight()
        sun.type = .directional
        sun.color = UIColor(red: 1.0, green: 0.86, blue: 0.62, alpha: 1)
        sun.intensity = 1250
        sun.castsShadow = true
        sun.shadowMode = .deferred
        sun.shadowMapSize = CGSize(width: 2048, height: 2048)
        sun.shadowSampleCount = 8
        sun.shadowRadius = 3.2
        sun.shadowColor = UIColor(white: 0, alpha: 0.48)
        sun.orthographicScale = 96
        sun.automaticallyAdjustsShadowProjection = false
        sun.zNear = 1
        sun.zFar = 420
        sunNode.light = sun
        sunNode.eulerAngles = SCNVector3(-0.72, 0.78, 0)
        scene.rootNode.addChildNode(sunNode)

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = UIColor(red: 0.55, green: 0.66, blue: 0.82, alpha: 1)
        ambient.intensity = 380
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        let fill = SCNLight()
        fill.type = .directional
        fill.color = UIColor(red: 0.62, green: 0.74, blue: 0.95, alpha: 1)
        fill.intensity = 220
        fill.castsShadow = false
        fillNode.light = fill
        fillNode.eulerAngles = SCNVector3(-0.2, -2.2, 0)
        scene.rootNode.addChildNode(fillNode)

        camera.fieldOfView = CGFloat(Camera3DMath.fieldOfViewDegrees)
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = 0.22
        camera.bloomIntensity = 0.16
        camera.bloomThreshold = 0.9
        camera.bloomBlurRadius = 4
        camera.vignettingIntensity = 0.08
        camera.vignettingPower = 0.55
        camera.contrast = 0.12
        camera.saturation = 1.12
        camera.zNear = CGFloat(Camera3DMath.cameraZNear)
        camera.zFar = CGFloat(Camera3DMath.cameraZFar)
        camera.screenSpaceAmbientOcclusionIntensity = 0
        cameraNode.camera = camera
        cameraNode.name = "camera3D"
        scene.rootNode.addChildNode(cameraNode)
    }

    func follow(focus: SCNVector3, distance: Double = Camera3DMath.defaultDistance) {
        let safeDistance = Camera3DMath.clampDistance(distance)
        sunNode.position = SCNVector3(focus.x + 28, focus.y + 46, focus.z + 18)
        sunNode.eulerAngles = SCNVector3(-0.72, 0.78, 0)
        if let sun = sunNode.light {
            sun.orthographicScale = CGFloat(max(96, safeDistance * 0.72))
            sun.zFar = CGFloat(max(420, safeDistance * 2.1))
        }
    }
}
