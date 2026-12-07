import UIKit
import WebKit

/// Takes away the grey strip with the up, down and tick buttons that a web view puts above the
/// keyboard. Apps do not have it, and in a chat it sits between the message box and the keyboard.
///
/// A web view offers no setting for this. The strip belongs to the view inside it that receives the
/// typing, and that view is asked for it each time the keyboard comes up. So that one view is given
/// a subclass of its own class, made here, whose answer is "none". Nothing else about it changes.
/// (The same approach as the keyboard plugins of Cordova and Capacitor.)
extension WKWebView {
    func removeKeyboardStrip() {
        guard let typingView = scrollView.subviews.first(where: { String(describing: type(of: $0)).hasPrefix("WKContent") }),
              let original: AnyClass = object_getClass(typingView) else { return }
        let name = "\(original)_UnhookedNoStrip"
        var replacement: AnyClass? = NSClassFromString(name)
        if replacement == nil, let made = objc_allocateClassPair(original, name, 0) {
            if let method = class_getInstanceMethod(NoKeyboardStrip.self, #selector(getter: NoKeyboardStrip.inputAccessoryView)) {
                class_addMethod(made, #selector(getter: NoKeyboardStrip.inputAccessoryView),
                                method_getImplementation(method), method_getTypeEncoding(method))
            }
            objc_registerClassPair(made)
            replacement = made
        }
        if let replacement { object_setClass(typingView, replacement) }
    }
}

private final class NoKeyboardStrip: NSObject {
    @objc var inputAccessoryView: UIView? { nil }
}

/// Tells the screen whether the keyboard is up, so the bottom bar can step aside for it.
@MainActor
final class KeyboardWatcher {
    private var tokens: [NSObjectProtocol] = []

    init(model: WebModel) {
        let center = NotificationCenter.default
        tokens.append(center.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { [weak model] _ in
            Task { @MainActor in model?.keyboardUp = true }
        })
        tokens.append(center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak model] _ in
            Task { @MainActor in model?.keyboardUp = false }
        })
    }

    deinit { tokens.forEach { NotificationCenter.default.removeObserver($0) } }
}
