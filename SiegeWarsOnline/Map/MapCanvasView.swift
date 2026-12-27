import SwiftUI
import SpriteKit
import UIKit

struct MapCanvasView: UIViewRepresentable {
    @EnvironmentObject var session: GameSession

    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        view.ignoresSiblingOrder = true
        view.shouldCullNonVisibleNodes = true
        view.preferredFramesPerSecond = 120
        view.isMultipleTouchEnabled = true
        let scene = CastleMapScene(size: CGSize(width: 390, height: 700))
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

        let oneFingerPan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleOneFingerPan(_:)))
        oneFingerPan.minimumNumberOfTouches = 1
        oneFingerPan.maximumNumberOfTouches = 1
        oneFingerPan.delegate = context.coordinator
        oneFingerPan.cancelsTouchesInView = false
        view.addGestureRecognizer(oneFingerPan)

        context.coordinator.scene = scene
        context.coordinator.oneFingerPan = oneFingerPan
        return view
    }

    func updateUIView(_ uiView: SKView, context: Context) {
        context.coordinator.session = session
        context.coordinator.scene = uiView.scene as? CastleMapScene
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session)
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var session: GameSession
        weak var scene: CastleMapScene?
        weak var oneFingerPan: UIPanGestureRecognizer?

        init(session: GameSession) {
            self.session = session
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            if gestureRecognizer === oneFingerPan {
                return scene?.locksOneFingerPan != true
            }
            return true
        }

        @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            guard let scene, let view = gesture.view else { return }
            switch gesture.state {
            case .began:
                scene.beginCameraGesture()
            case .changed:
                let focus = gesture.location(in: view)
                scene.zoom(by: gesture.scale, focusInView: focus, viewSize: view.bounds.size)
                gesture.scale = 1
            case .ended, .cancelled, .failed:
                scene.endCameraGesture(viewVelocity: .zero)
            default:
                break
            }
        }

        @objc func handleTwoFingerPan(_ gesture: UIPanGestureRecognizer) {
            handlePan(gesture, allowInertia: true)
        }

        @objc func handleOneFingerPan(_ gesture: UIPanGestureRecognizer) {
            handlePan(gesture, allowInertia: true)
        }

        private func handlePan(_ gesture: UIPanGestureRecognizer, allowInertia: Bool) {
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
                let velocity = allowInertia ? gesture.velocity(in: view) : .zero
                scene.endCameraGesture(viewVelocity: velocity)
            default:
                break
            }
        }
    }
}
