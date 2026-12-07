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

extension WKWebView {
    /// Drag the page down into the keyboard and the keyboard follows the finger and goes away, as in
    /// Messages. This is switched on for the page itself and for every list inside it that scrolls on
    /// its own (the messages in a chat are such a list).
    func letScrollingDismissKeyboard() {
        scrollView.keyboardDismissMode = .interactive
        func visit(_ view: UIView, depth: Int) {
            guard depth < 12 else { return }
            for inner in view.subviews {
                if let scroller = inner as? UIScrollView, scroller !== scrollView {
                    scroller.keyboardDismissMode = .interactive
                }
                visit(inner, depth: depth + 1)
            }
        }
        visit(scrollView, depth: 0)
    }
}

private final class NoKeyboardStrip: NSObject {
    @objc var inputAccessoryView: UIView? { nil }
}

/// Keeps track of the keyboard: whether it is up, so a swipe out of a chat can take it along, and
/// that dragging the page down into it makes it follow the finger.
@MainActor
final class KeyboardWatcher {
    private var tokens: [NSObjectProtocol] = []
    private weak var model: WebModel?
    /// A keyboard you can see, not the thin strip that stands in for it when a real keyboard is attached.
    private var wasOnScreen = false

    private var container: WebContainerView? { model?.webView?.superview as? WebContainerView }

    init(model: WebModel) {
        self.model = model
        let center = NotificationCenter.default
        // The keyboard's notices arrive on the main thread and are dealt with there and then, not a
        // moment later: the page has to be tied to the keyboard before the keyboard starts to move.
        func watch(_ name: Notification.Name, _ action: @escaping @MainActor (CGFloat) -> Void) {
            tokens.append(center.addObserver(forName: name, object: nil, queue: nil) { note in
                let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect) ?? .zero
                let screen = UIScreen.main.bounds
                let height = max(0, min(frame.maxY, screen.maxY) - max(frame.minY, screen.minY))
                guard Thread.isMainThread else { return }
                MainActor.assumeIsolated { action(height) }
            })
        }
        watch(UIResponder.keyboardWillShowNotification) { [weak self] height in
            guard let self, height > 0 else { return }
            self.container?.followKeyboard(true)
            guard height > 120 else { return }
            self.wasOnScreen = true
            self.model?.keyboardUp = true
            // The list being scrolled in a chat is made by the page and may be new: tell it too.
            self.model?.webView?.letScrollingDismissKeyboard()
            #if DEBUG
            DebugLog.write("keyboard coming up, \(Int(height)) high")
            #endif
        }
        watch(UIResponder.keyboardDidShowNotification) { [weak self] _ in
            self?.model?.webView?.letScrollingDismissKeyboard()
        }
        watch(UIResponder.keyboardWillHideNotification) { [weak self] _ in
            self?.model?.keyboardUp = false
            #if DEBUG
            DebugLog.write("keyboard going down")
            #endif
            // Should the notice that it has gone never come, the page is still set free.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
                if self?.model?.keyboardUp == false { self?.settle() }
            }
        }
        watch(UIResponder.keyboardDidHideNotification) { [weak self] _ in
            guard let self else { return }
            self.settle()
            guard self.wasOnScreen else { return }
            self.wasOnScreen = false
            // The keyboard is gone, so the typing is over as far as the page is concerned too.
            // Otherwise the box stays "in use" and a tap on it would not bring the keyboard back.
            self.model?.webView?.evaluateJavaScript("document.activeElement && document.activeElement.blur && document.activeElement.blur()")
            #if DEBUG
            DebugLog.write("keyboard gone")
            #endif
        }
        watch(UIApplication.didBecomeActiveNotification) { [weak self] _ in
            if self?.model?.keyboardUp == false { self?.settle() }
        }
    }

    /// No keyboard on screen: the page ends at the bottom of its own space again, whatever happened before.
    private func settle() {
        guard model?.keyboardUp != true else { return }
        container?.followKeyboard(false)
    }

    deinit { tokens.forEach { NotificationCenter.default.removeObserver($0) } }
}

#if DEBUG
/// Testing aid, debug builds only. The simulator behaves as if a real keyboard were plugged in, and
/// then no keyboard comes up on screen. Launched with "-softKeyboard YES" the app asks for the one on
/// screen anyway, so that the tests can see how the page and the keyboard move together.
enum TestKeyboard {
    static func showOnScreen() {
        guard UserDefaults.standard.bool(forKey: "softKeyboard"),
              let type = NSClassFromString("UIKeyboardImpl") as? NSObject.Type else { return }
        let shared = NSSelectorFromString("sharedInstance")
        guard type.responds(to: shared),
              let keyboard = type.perform(shared)?.takeUnretainedValue() as? NSObject else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
        for (name, value) in [("setAutomaticMinimizationEnabled:", false), ("setSoftwareKeyboardShownByTouch:", true)] {
            let selector = NSSelectorFromString(name)
            guard keyboard.responds(to: selector), let method = keyboard.method(for: selector) else {
                DebugLog.write("test keyboard: no \(name)")
                continue
            }
            unsafeBitCast(method, to: Setter.self)(keyboard, selector, value)
        }
    }
}
#endif
