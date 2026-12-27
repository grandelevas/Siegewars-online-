import SwiftUI
import SpriteKit
import UIKit

struct BattleCanvasView: UIViewRepresentable {
    @EnvironmentObject var session: GameSession

    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        view.ignoresSiblingOrder = true
        view.shouldCullNonVisibleNodes = true
        view.preferredFramesPerSecond = 120
        view.isMultipleTouchEnabled = true
        let scene = BattleScene(size: CGSize(width: 390, height: 700))
        scene.scaleMode = .resizeFill
        scene.sessionProvider = { [weak session] in session }
        view.presentScene(scene)

        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
        pinch.delegate = context.coordinator
        view.addGestureRecognizer(pinch)

        let twoFingerPan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTwoFingerPan(_:)))
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 2
        twoFingerPan.delegate = context.coordinator
        twoFingerPan.cancelsTouchesInView = false
        view.addGestureRecognizer(twoFingerPan)

        context.coordinator.scene = scene
        return view
    }

    func updateUIView(_ uiView: SKView, context: Context) {
        context.coordinator.scene = uiView.scene as? BattleScene
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var scene: BattleScene?

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            guard let scene, let view = gesture.view else { return }
            switch gesture.state {
            case .began:
                scene.beginCameraGesture()
            case .changed:
                scene.zoom(by: gesture.scale, focusInView: gesture.location(in: view), viewSize: view.bounds.size)
                gesture.scale = 1
            case .ended, .cancelled, .failed:
                scene.endCameraGesture(viewVelocity: .zero)
            default:
                break
            }
        }

        @objc func handleTwoFingerPan(_ gesture: UIPanGestureRecognizer) {
            guard let scene, let view = gesture.view else { return }
            switch gesture.state {
            case .began:
                scene.beginCameraGesture()
                gesture.setTranslation(.zero, in: view)
            case .changed:
                let translation = gesture.translation(in: view)
                scene.panByViewDelta(CGPoint(x: translation.x, y: translation.y))
                gesture.setTranslation(.zero, in: view)
            case .ended, .cancelled, .failed:
                scene.endCameraGesture(viewVelocity: gesture.velocity(in: view))
            default:
                break
            }
        }
    }
}
