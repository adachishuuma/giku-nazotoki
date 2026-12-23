import RealityKit
import SwiftUI
import UIKit

/// SwiftUI の画面の中に AR の表示を入れる。指の操作（タップ・こする・拡大）を AR の担当に渡す。
struct ARContainerView: UIViewRepresentable {
    let controller: ARController

    func makeCoordinator() -> Coordinator { Coordinator(controller: controller) }

    func makeUIView(context: Context) -> ARView {
        let view = controller.arView
        // 前に付けた指の操作は外してから付け直す（同じ ARView を使い回すため）
        view.gestureRecognizers?.forEach { view.removeGestureRecognizer($0) }
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:)))
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 1
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch(_:)))
        for g in [tap, pan, pinch] as [UIGestureRecognizer] {
            g.delegate = context.coordinator
            view.addGestureRecognizer(g)
        }
        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let controller: ARController
        init(controller: ARController) { self.controller = controller }

        @objc func tap(_ g: UITapGestureRecognizer) {
            controller.handleTap(at: g.location(in: g.view))
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            controller.handlePan(g.state, at: g.location(in: g.view))
        }

        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            controller.handlePinch(g.state, scale: g.scale)
        }

        nonisolated func gestureRecognizer(_ g: UIGestureRecognizer,
                                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
