import SwiftUI
import SpriteKit

struct BattleCanvasView: UIViewRepresentable {
    @EnvironmentObject var session: GameSession

    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        let scene = BattleScene(size: CGSize(width: 390, height: 700))
        scene.scaleMode = .resizeFill
        scene.sessionProvider = { [weak session] in session }
        view.presentScene(scene)
        return view
    }

    func updateUIView(_ uiView: SKView, context: Context) {}
}
