import UIKit
import WebKit

/// Takes away the grey strip with the up, down and tick buttons that a web view puts above the
/// keyboard. Apps do not have it, and in a chat it sits between the message box and the keyboard.
///
/// A web view offers no setting for this. The strip belongs to the view inside it that receives the
/// typing, and that view is asked for it each time the keyboard comes up. So that one view is given
/// a subclass of its own class, made here, whose answer is "none". Nothing else about it changes.
/// (The same approach as the keyboard plugins of Cordova and Capacitor.)
///
/// The strip is also where the iPhone shows Password AutoFill for a web page. So on Instagram's
/// login pages it is kept (`KeyboardStrip.keep`), and AutoFill works there as in Safari.
enum KeyboardStrip {
    static var keep = false
}

extension WKWebView {
    func removeKeyboardStrip() {
        guard let typingView = scrollView.subviews.first(where: { String(describing: type(of: $0)).hasPrefix("WKContent") }),
              let original: AnyClass = object_getClass(typingView) else { return }
        let name = "\(original)_UnhookedNoStrip"
        var replacement: AnyClass? = NSClassFromString(name)
        if replacement == nil, let made = objc_allocateClassPair(original, name, 0) {
            let selector = #selector(getter: UIResponder.inputAccessoryView)
            if let originalIMP = class_getMethodImplementation(original, selector) {
                typealias Getter = @convention(c) (AnyObject, Selector) -> UIView?
                let originalGetter = unsafeBitCast(originalIMP, to: Getter.self)
                // None, except on the login pages: there the web view's own strip, with AutoFill.
                let getter: @convention(block) (AnyObject) -> UIView? = { view in
                    KeyboardStrip.keep ? originalGetter(view, selector) : nil
                }
                class_addMethod(made, selector, imp_implementationWithBlock(getter), "@@:")
            }
            objc_registerClassPair(made)
            replacement = made
        }
        if let replacement { object_setClass(typingView, replacement) }
    }
}

extension WKWebView {
    /// On Instagram's login pages the typing view gets its own, untouched class back, so the iPhone's
    /// Password AutoFill meets exactly what it would in Safari. Elsewhere the class without the strip
    /// is put back in.
    func useOwnKeyboardClass(_ own: Bool) {
        guard let typingView = scrollView.subviews.first(where: { String(describing: type(of: $0)).hasPrefix("WKContent") }),
              let current: AnyClass = object_getClass(typingView) else { return }
        let swapped = NSStringFromClass(current).hasSuffix("_UnhookedNoStrip")
        if own, !swapped {
            removeKeyboardStrip()
        } else if !own, swapped, let original = class_getSuperclass(current) {
            object_setClass(typingView, original)
        }
    }
}

extension WKWebView {
    /// The web view stops listening for the keyboard. Left alone, it makes room for the keyboard
    /// inside itself (as if the keyboard lay over it) and slides the whole page up to keep the box
    /// being typed in on screen. Here the web view itself ends where the keyboard begins (see
    /// WebContainerView), so both are wrong: the page was pushed up by the keyboard's height, and
    /// could be left there with the bottom half of the screen empty.
    func ignoreKeyboard() {
        let names: [Notification.Name] = [
            UIResponder.keyboardWillShowNotification, UIResponder.keyboardDidShowNotification,
            UIResponder.keyboardWillHideNotification, UIResponder.keyboardDidHideNotification,
            UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardDidChangeFrameNotification,
        ]
        for name in names { NotificationCenter.default.removeObserver(self, name: name, object: nil) }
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
        // moment later: the page has to start moving in the same frame as the keyboard.
        func watch(_ name: Notification.Name, _ action: @escaping @MainActor (Notification, CGFloat) -> Void) {
            tokens.append(center.addObserver(forName: name, object: nil, queue: nil) { note in
                let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect) ?? .zero
                let screen = UIScreen.main.bounds
                let height = max(0, min(frame.maxY, screen.maxY) - max(frame.minY, screen.minY))
                guard Thread.isMainThread else { return }
                MainActor.assumeIsolated { action(note, height) }
            })
        }
        watch(UIResponder.keyboardWillShowNotification) { [weak self] note, height in
            guard let self, height > 0 else { return }
            #if DEBUG
            KeyboardTrace.shared.start(self.model?.webView, "keyboard will show")
            #endif
            self.move(note, hiding: false)
            guard height > 120 else { return }
            self.wasOnScreen = true
            self.model?.keyboardUp = true
            // The list being scrolled in a chat is made by the page and may be new: tell it too.
            self.model?.webView?.letScrollingDismissKeyboard()
            #if DEBUG
            DebugLog.write("keyboard coming up, \(Int(height)) high")
            #endif
        }
        watch(UIResponder.keyboardDidShowNotification) { [weak self] _, _ in
            self?.model?.webView?.letScrollingDismissKeyboard()
            self?.container?.keyboardRests()
        }
        watch(UIResponder.keyboardDidChangeFrameNotification) { [weak self] _, _ in
            self?.container?.keyboardRests()
        }
        watch(UIResponder.keyboardWillHideNotification) { [weak self] note, _ in
            #if DEBUG
            KeyboardTrace.shared.start(self?.model?.webView, "keyboard will hide")
            #endif
            self?.move(note, hiding: true)
            self?.model?.keyboardUp = false
            #if DEBUG
            DebugLog.write("keyboard going down")
            #endif
            // Should the notice that it has gone never come, the page is still set free.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
                if self?.model?.keyboardUp == false { self?.settle() }
            }
        }
        watch(UIResponder.keyboardDidHideNotification) { [weak self] _, _ in
            guard let self else { return }
            self.settle()
            guard self.wasOnScreen else { return }
            self.wasOnScreen = false
            // The keyboard is gone, so the typing is over as far as the page is concerned too.
            // Otherwise the box stays "in use" and a tap on it would not bring the keyboard back.
            // Not on the login pages: there the keyboard also goes away while the iPhone's Passwords
            // list is open, and the box must stay selected for the picked login to be filled in
            // (W's phone, 8 Dec 2026: Passwords unselected the box and nothing was filled).
            guard self.model?.onLoginPage != true else { return }
            self.model?.webView?.evaluateJavaScript("document.activeElement && document.activeElement.blur && document.activeElement.blur()")
            #if DEBUG
            DebugLog.write("keyboard gone")
            #endif
        }
        watch(UIApplication.didBecomeActiveNotification) { [weak self] _, _ in
            if self?.model?.keyboardUp == false { self?.settle() }
        }
    }

    /// The keyboard sets off, up or down: the page's bottom edge goes with it, at the keyboard's own pace.
    private func move(_ note: Notification, hiding: Bool) {
        guard let container else { return }
        let info = note.userInfo
        let end = (info?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect) ?? .zero
        let duration = (info?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0
        let curve = (info?[UIResponder.keyboardAnimationCurveUserInfoKey] as? UInt) ?? 7
        // How much of the page's space the keyboard will cover. The page's space may end above the
        // bottom of the screen (where the bottom bar shows), so this can be less than the keyboard's height.
        let top = container.convert(CGPoint(x: 0, y: end.minY), from: nil).y
        let inset = hiding ? 0 : min(container.bounds.height, max(0, container.bounds.height - top))
        container.keyboardMoves(to: inset, duration: duration, curve: curve)
    }

    /// No keyboard on screen: the page ends at the bottom of its own space again, whatever happened before.
    private func settle() {
        guard model?.keyboardUp != true else { return }
        container?.followKeyboard(false)
    }

    deinit { tokens.forEach { NotificationCenter.default.removeObserver($0) } }
}

#if DEBUG
/// Testing aid, debug builds only: a line per keyboard move in the app's Documents folder
/// (keyboard-perf.log), fetched from the phone with `xcrun devicectl device copy from`. It says which
/// way the page was moved (glide or follow), how long the main thread was busy setting it up, and how
/// evenly frames came while it lasted. Costs one small write per keyboard move.
enum PerfLog {
    private static let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
        .appendingPathComponent("keyboard-perf.log")
    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    static func write(_ text: String) {
        guard let file, let data = (clock.string(from: Date()) + " " + text + "\n").data(using: .utf8) else { return }
        let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
        if size > 0, size < 300_000, let handle = try? FileHandle(forWritingTo: file) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: file)
        }
    }
}

/// Testing aid, debug builds only ("-keyboardTrace YES"): for half a second after the keyboard starts
/// to move, writes down frame by frame where the page really is on screen and what its scrolling says.
@MainActor
final class KeyboardTrace: NSObject {
    static let shared = KeyboardTrace()
    private var link: CADisplayLink?
    private var left = 0
    private weak var webView: WKWebView?

    func start(_ webView: WKWebView?, _ why: String) {
        guard UserDefaults.standard.bool(forKey: "keyboardTrace"), let webView else { return }
        self.webView = webView
        left = 45
        DebugLog.write("trace: \(why)")
        line()
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick() {
        line()
        left -= 1
        if left <= 0 { link?.invalidate(); link = nil }
    }

    private func line() {
        guard let webView, let container = webView.superview else { return }
        let scroll = webView.scrollView
        let shown = webView.layer.presentation()?.frame ?? .zero
        let scrollShown = scroll.layer.presentation()?.bounds ?? .zero
        let guide = container.keyboardLayoutGuide.layoutFrame
        let inWindow = container.convert(container.bounds, to: nil)
        DebugLog.write(String(format: "trace: page y %.0f h %.0f, shown y %.0f h %.0f | scroll offset %.0f shown %.0f, inset bottom %.0f, h %.0f | guide top %.0f | container y %.0f h %.0f, transform %.0f",
                              webView.frame.minY, webView.frame.height, shown.minY, shown.height,
                              scroll.contentOffset.y, scrollShown.minY, scroll.adjustedContentInset.bottom, scroll.bounds.height,
                              guide.minY, inWindow.minY, inWindow.height, webView.transform.ty))
    }
}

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
