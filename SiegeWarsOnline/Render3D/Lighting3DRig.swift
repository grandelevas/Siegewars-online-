import SceneKit
import SiegeWarsCore
import UIKit

final class Lighting3DRig {
    let sunNode = SCNNode()
    let ambientNode = SCNNode()
    let fillNode = SCNNode()
    let cameraNode = SCNNode()
    let camera = SCNCamera()
    private weak var scene: SCNScene?
    private var lastGameTime: Double = -1

    func install(in scene: SCNScene) {
        self.scene = scene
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
        applyDayNight(gameTime: 0)
    }

    func follow(focus: SCNVector3, distance: Double = Camera3DMath.defaultDistance, gameTime: Double = 0) {
        let safeDistance = Camera3DMath.clampDistance(distance)
        sunNode.position = SCNVector3(focus.x + 28, focus.y + 46, focus.z + 18)
        applyDayNight(gameTime: gameTime)
        if let sun = sunNode.light {
            sun.orthographicScale = CGFloat(max(96, safeDistance * 0.72))
            sun.zFar = CGFloat(max(420, safeDistance * 2.1))
        }
    }

    func applyDayNight(gameTime: Double) {
        let time = gameTime.isFinite ? gameTime : 0
        if abs(time - lastGameTime) < 0.05, lastGameTime >= 0 { return }
        lastGameTime = time
        let sample = DayNightCycle.sample(at: time)
        sunNode.eulerAngles = SCNVector3(Float(sample.keyEulerX), Float(sample.keyEulerY), 0)
        fillNode.eulerAngles = SCNVector3(-0.18, Float(sample.sunAzimuth + .pi), 0)

        if let sun = sunNode.light {
            sun.color = uiColor(sample.keyColor)
            sun.intensity = CGFloat(sample.keyIntensity)
            sun.shadowColor = UIColor(white: 0, alpha: sample.phase == .night ? 0.34 : 0.48)
        }
        if let ambient = ambientNode.light {
            ambient.color = uiColor(sample.ambientColor)
            ambient.intensity = CGFloat(sample.ambientIntensity)
        }
        if let fill = fillNode.light {
            fill.color = uiColor(sample.fillColor)
            fill.intensity = CGFloat(sample.fillIntensity)
        }

        camera.exposureOffset = CGFloat(sample.exposureOffset)
        camera.bloomIntensity = sample.phase == .night ? 0.22 : 0.16
        camera.saturation = sample.phase == .night ? 1.02 : 1.12

        guard let scene else { return }
        let sky = uiColor(sample.skyColor)
        scene.background.contents = sky
        scene.fogColor = uiColor(sample.fogColor)
        scene.lightingEnvironment.contents = sky
        scene.lightingEnvironment.intensity = CGFloat(sample.environmentIntensity)
    }

    private func uiColor(_ rgb: DayNightCycle.RGB) -> UIColor {
        UIColor(red: CGFloat(rgb.r), green: CGFloat(rgb.g), blue: CGFloat(rgb.b), alpha: 1)
    }
}
