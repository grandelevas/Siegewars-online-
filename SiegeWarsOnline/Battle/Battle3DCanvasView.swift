import SwiftUI
import SceneKit
import UIKit
import SiegeWarsCore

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
        context.coordinator.runtime?.pinCamera()
        session.cameraViewSize = uiView.bounds.size
        if let pose = context.coordinator.runtime?.pose {
            session.cameraPose = pose
        }
        if let tile = session.consumeCameraJump() {
            let worldX = Heightfield3D.worldX(gridX: Double(tile.x) + 0.5)
            let worldZ = Heightfield3D.worldZ(gridY: Double(tile.y) + 0.5)
            context.coordinator.runtime?.jumpFocus(worldX: worldX, worldZ: worldZ)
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
