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
        sun.orthographicScale = 48
        sun.automaticallyAdjustsShadowProjection = false
        sun.zNear = 1
        sun.zFar = 220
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
        camera.exposureOffset = 0.15
        camera.bloomIntensity = 0.28
        camera.bloomThreshold = 0.82
        camera.bloomBlurRadius = 6
        camera.vignettingIntensity = 0.18
        camera.vignettingPower = 0.7
        camera.zNear = CGFloat(Camera3DMath.cameraZNear)
        camera.zFar = CGFloat(Camera3DMath.cameraZFar)
        camera.screenSpaceAmbientOcclusionIntensity = 0
        cameraNode.camera = camera
        cameraNode.name = "camera3D"
        scene.rootNode.addChildNode(cameraNode)
    }

    func follow(focus: SCNVector3) {
        sunNode.position = SCNVector3(focus.x + 28, focus.y + 46, focus.z + 18)
        sunNode.look(at: focus)
    }
}
