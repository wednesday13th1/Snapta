import SwiftUI
import UIKit

/// One non-cancelling observer per app window. Editing/IME touches are left to UIKit.
struct KeyboardDismissalAnchor: UIViewRepresentable {
    func makeUIView(context: Context) -> Anchor { Anchor() }
    func updateUIView(_ uiView: Anchor, context: Context) {}

    final class Anchor: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window else { return }
            KeyboardDismissal.install(on: window)
        }
    }
}

@MainActor
private final class KeyboardDismissal: NSObject, UIGestureRecognizerDelegate {
    private static let shared = KeyboardDismissal()
    private static let gestureName = "Snapta.dismissKeyboard"
    private var keyboardFrame: CGRect?

    private override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardHidden), name: UIResponder.keyboardDidHideNotification, object: nil)
    }

    @objc private func keyboardChanged(_ notification: Notification) {
        keyboardFrame = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
    }
    @objc private func keyboardHidden() { keyboardFrame = nil }

    static func install(on window: UIWindow) {
        guard !(window.gestureRecognizers ?? []).contains(where: { $0.name == gestureName }) else { return }
        let tap = UITapGestureRecognizer(target: shared, action: #selector(dismiss(_:)))
        tap.name = gestureName
        tap.cancelsTouchesInView = false
        tap.delaysTouchesBegan = false
        tap.delaysTouchesEnded = false
        tap.delegate = shared
        window.addGestureRecognizer(tap)
    }

    @objc private func dismiss(_ gesture: UITapGestureRecognizer) {
        gesture.view?.endEditing(true)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // System keyboard/candidate surfaces may be hosted in the app window on some OS versions.
        // Never interpret a key or conversion-candidate tap as a background tap.
        if let frame = keyboardFrame, let window = gestureRecognizer.view as? UIWindow, let screen = window.windowScene?.screen,
           window.convert(frame, from: screen.coordinateSpace).contains(touch.location(in: window)) { return false }
        var view = touch.view
        while let current = view {
            // Keep cursor placement, text selection and Japanese marked-text conversion intact.
            if current is UITextInput { return false }
            view = current.superview
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
}
