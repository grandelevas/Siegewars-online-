import SwiftUI
import SpriteKit

struct MapCanvasView: UIViewRepresentable {
    @EnvironmentObject var session: GameSession

    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        view.ignoresSiblingOrder = true
        view.shouldCullNonVisibleNodes = true
        view.preferredFramesPerSecond = 60
        let scene = CastleMapScene(size: CGSize(width: 390, height: 700))
        scene.scaleMode = .resizeFill
        scene.sessionProvider = { [weak session] in session }
        view.presentScene(scene)
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
        view.addGestureRecognizer(pinch)
        context.coordinator.scene = scene
        return view
    }

    func updateUIView(_ uiView: SKView, context: Context) {
        context.coordinator.session = session
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session)
    }

    final class Coordinator: NSObject {
        var session: GameSession
        weak var scene: CastleMapScene?

        init(session: GameSession) {
            self.session = session
        }

        @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            scene?.zoom(by: gesture.scale)
            gesture.scale = 1
        }
    }
}
