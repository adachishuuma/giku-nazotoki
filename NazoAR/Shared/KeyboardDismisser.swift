import UIKit

/// 入力欄の外をタップしたらキーボードを閉じる（アプリ全体）
@MainActor
final class KeyboardDismisser: NSObject, UIGestureRecognizerDelegate {
    private static let shared = KeyboardDismisser()
    private static var installed = Set<ObjectIdentifier>()

    static func install() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows where !installed.contains(ObjectIdentifier(window)) {
                let tap = UITapGestureRecognizer(target: shared, action: #selector(dismiss(_:)))
                // ボタンなどのタップはそのまま通す
                tap.cancelsTouchesInView = false
                tap.delegate = shared
                window.addGestureRecognizer(tap)
                installed.insert(ObjectIdentifier(window))
            }
        }
    }

    @objc private func dismiss(_ g: UITapGestureRecognizer) {
        g.view?.endEditing(true)
    }

    /// 入力欄そのものをタップしたときは閉じない
    nonisolated func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        MainActor.assumeIsolated {
            var v = touch.view
            while let cur = v {
                if cur is UITextField || cur is UITextView { return false }
                v = cur.superview
            }
            return true
        }
    }

    nonisolated func gestureRecognizer(_ g: UIGestureRecognizer,
                                       shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}
