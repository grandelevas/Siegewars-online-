import SwiftUI
import SceneKit
import UIKit

struct Battle3DCanvasView: UIViewRepresentable {
    @EnvironmentObject var session: GameSession

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        let world = Battle3DScene()
        world.attach(sessionProvider: { [weak session] in session })
        let runtime = Scene3DRuntime(world: world, view: view)
        context.coordinator.runtime = runtime
        context.coordinator.world = world
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.world?.attach(sessionProvider: { [weak session] in session })
        if let camera = context.coordinator.world?.scnScene.rootNode.childNode(withName: "camera3D", recursively: true) {
            uiView.pointOfView = camera
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    @MainActor
    final class Coordinator {
        var runtime: Scene3DRuntime?
        var world: Battle3DScene?
    }
}
