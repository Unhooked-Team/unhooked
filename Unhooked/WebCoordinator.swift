import UIKit
import WebKit

/// Decides which addresses may load, and reports loading progress to the screen.
/// This is layer 3 of the blocking: it sees full page loads.
/// Moves inside the page are handled by the injected script (GuardScript.swift).
@MainActor
final class WebCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, UIScrollViewDelegate {
    private let model: WebModel
    private let store = RuleStore.shared
    private var progressObservation: NSKeyValueObservation?
    private var sizeObservation: NSKeyValueObservation?
    private var colorObservation: NSKeyValueObservation?
    private var urlObservation: NSKeyValueObservation?
    let swipeBack: SwipeBackController
    /// Lab: press and hold a message for its menu.
    var holdMenu: HoldMenu?
    let readout = ScrollReadout()

    /// How far the page must be pulled before letting go reloads it.
    /// One number for a page that slides under the finger, one for a pull measured from the finger alone.
    private static let pullSlide: CGFloat = 120
    private static let pullFinger: CGFloat = 170
    /// What the page script said about the latest touch: may a pull reload here?
    /// nil means the script is not running (Bare mode), and then the pull is always allowed.
    private var pagePullAllowed: Bool?
    private var fingerPull = false
    /// The keyboard was up when the latest touch began.
    private var keyboardAtTouch = false
    /// What the page said about the bar while the picture of a swipe back still lay over it.
    private var barAfterCover: Bool?

    init(model: WebModel) {
        self.model = model
        self.swipeBack = SwipeBackController(model: model)
        super.init()
        model.swipeBack = swipeBack
        swipeBack.onUncover = { [weak self] in
            guard let self, let show = self.barAfterCover else { return }
            self.barAfterCover = nil
            if self.model.barVisible != show { self.model.barVisible = show }
        }
        model.readout = readout
    }

    /// The web view this coordinator was made for.
    private weak var ownWebView: WKWebView?

    #if DEBUG
    deinit { DebugLog.write("web page's coordinator let go") }
    #endif

    /// The screen with this web view is being taken down. The page stops, and the ties that would
    /// keep it alive unseen are cut.
    func detach() {
        #if DEBUG
        DebugLog.write("web page taken down")
        #endif
        guard let webView = ownWebView else { return }
        webView.stopLoading()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "unhooked")
        webView.configuration.userContentController.removeAllUserScripts()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.scrollView.delegate = nil
        webView.loadHTMLString("", baseURL: nil)
    }

    func attach(to webView: WKWebView) {
        ownWebView = webView
        model.webView = webView
        #if DEBUG
        // Testing aid: with "-deskPage" and "-deskRing YES" the call copy starts at once, without waiting for a login.
        if UserDefaults.standard.string(forKey: "deskPage") != nil, UserDefaults.standard.bool(forKey: "deskRing") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.model.calls.listen() }
        }
        #endif
        colorObservation = webView.observe(\.underPageBackgroundColor, options: [.initial, .new]) { [weak self] webView, _ in
            Task { @MainActor in
                self?.model.pageColor = webView.underPageBackgroundColor ?? .systemBackground
            }
        }
        // A page that fits the screen (a chat, the messages list) has nowhere to slide to. Left alone,
        // the web view still lets the whole page be dragged and bounce back, and while it does that it
        // takes the finger away from the list inside the page: the chat would not scroll for a moment
        // (seen on the phone, 7 Dec 2026). So the whole page may only be dragged when it is taller than the screen.
        sizeObservation = webView.scrollView.observe(\.contentSize, options: [.initial, .new]) { scrollView, _ in
            Task { @MainActor in
                let slides = scrollView.contentSize.height > scrollView.bounds.height + 1
                if scrollView.bounces != slides { scrollView.bounces = slides }
            }
        }
        // The address also changes without a page load (Instagram moves between its pages itself).
        urlObservation = webView.observe(\.url, options: [.initial, .new]) { [weak self] webView, _ in
            Task { @MainActor in
                guard let self else { return }
                let login = WebCoordinator.isLoginPage(webView.url)
                if self.model.onLoginPage != login {
                    self.model.onLoginPage = login
                    #if DEBUG
                    PerfLog.write("LOGIN typing view class \(login ? "original" : "without strip")")
                    #endif
                }
                KeyboardStrip.keep = login
                webView.useOwnKeyboardClass(!login)
            }
        }
        progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
            Task { @MainActor in
                self?.model.progress = webView.estimatedProgress
            }
        }
    }

    /// Instagram's pages for signing in, signing up and proving who you are.
    static func isLoginPage(_ url: URL?) -> Bool {
        guard let url, url.host?.hasSuffix("instagram.com") == true else { return false }
        let pages = ["/accounts/login", "/accounts/emailsignup", "/accounts/signup", "/accounts/password/reset",
                     "/accounts/two_factor", "/accounts/suspended", "/challenge"]
        return pages.contains { url.path.hasPrefix($0) }
    }

    /// True when Instagram's login cookie is present.
    func isLoggedIn(_ webView: WKWebView) async -> Bool {
        let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
        return cookies.contains { $0.name == "sessionid" && $0.domain.hasSuffix("instagram.com") && !$0.value.isEmpty }
    }

    /// Logged out, Instagram's front page is an advert for the real app. Go straight to the login form instead.
    private func skipLandingPageIfLoggedOut(_ webView: WKWebView) {
        #if DEBUG
        // A simulated home page deliberately has neither a session nor a real login flow.
        if UserDefaults.standard.string(forKey: "testPage") != nil { return }
        #endif
        guard let url = webView.url, store.isInstagramHost(url.host), url.path == "/" || url.path.isEmpty else { return }
        Task { @MainActor in
            if await !self.isLoggedIn(webView), webView.url?.path == url.path {
                webView.load(URLRequest(url: self.store.loginURL))
            }
        }
    }

    // MARK: - Pull down to reload

    /// The page slides down under the finger. Show how far along the pull is.
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !fingerPull else { return }
        let pulled = -scrollView.contentOffset.y
        if scrollView.isTracking, pulled > 0, pagePullAllowed != false {
            model.pull.set(pulled / WebCoordinator.pullSlide, live: true)
        } else if model.pull.progress != 0 {
            model.pull.set(0, live: false)
        }
    }

    /// Reload only after a deliberate pull: well past the top, then let go. A small tug does nothing.
    /// Never where the page said a swipe down means something else (a photo, a story, a chat).
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        guard !fingerPull else { return }
        // Not while a page is still loading: one reload at a time.
        let far = scrollView.contentOffset.y < -WebCoordinator.pullSlide && !(model.webView?.isLoading ?? false)
        #if DEBUG
        DebugLog.write("drag end y=\(Int(scrollView.contentOffset.y)) coast=\(decelerate) allowed=\(String(describing: pagePullAllowed))")
        #endif
        model.pull.set(0, live: false)
        guard far, pagePullAllowed != false else { return }
        reloadAfterPull()
    }

    private var lastPullReload = Date.distantPast
    private func reloadAfterPull() {
        // The slide and the finger measurement can both report the same pull. Reload once.
        guard Date().timeIntervalSince(lastPullReload) > 1.5 else { return }
        lastPullReload = Date()
        Haptics.play(.reload)
        #if DEBUG
        DebugLog.write("reload after pull")
        // A test page has no real address behind it, so there is nothing to reload.
        if UserDefaults.standard.string(forKey: "testPage") != nil { return }
        #endif
        model.webView?.reload()
    }

    #if DEBUG
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        DebugLog.write("scroll rest y=\(Int(scrollView.contentOffset.y))")
    }
    #endif

    // MARK: - Messages from the page script

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame,
              let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }
        // Bare mode has no page script. A page that is still on its way out may send a last word
        // (such as "show the bar"), which would hide the floating gear. It is not listened to.
        if store.bareMode { return }
        switch type {
        case "openSettings":
            model.showSettings = true
        case "route":
            swipeBack.route(kind: body["kind"] as? String ?? "",
                            depth: body["depth"] as? Int ?? 0,
                            overlay: body["overlay"] as? Bool ?? false)
        case "settled":
            swipeBack.settled()
        case "touch":
            swipeBack.touched()
        case "pullState":
            // Sent at the start of every touch.
            pagePullAllowed = body["allowed"] as? Bool ?? true
            // With the keyboard up, a drag down puts the keyboard away. It is not a pull to reload.
            keyboardAtTouch = model.keyboardUp
            if keyboardAtTouch { pagePullAllowed = false }
            fingerPull = false
            #if DEBUG
            DebugLog.write("touch, pull allowed=\(pagePullAllowed == true)")
            #endif
        case "pull":
            // A page that cannot slide (the messages list): the script measures the finger instead.
            guard !keyboardAtTouch else { break }
            #if DEBUG
            if !fingerPull { DebugLog.write("finger pull begins") }
            #endif
            fingerPull = true
            model.pull.set(CGFloat(body["distance"] as? Double ?? 0) / WebCoordinator.pullFinger, live: true)
        case "pullEnd":
            guard !keyboardAtTouch else { break }
            fingerPull = false
            #if DEBUG
            DebugLog.write("finger pull end distance=\(Int(body["distance"] as? Double ?? 0))")
            #endif
            let far = CGFloat(body["distance"] as? Double ?? 0) >= WebCoordinator.pullFinger && !(model.webView?.isLoading ?? false)
            model.pull.set(0, live: false)
            if far { reloadAfterPull() }
        case "postSeen":
            if let id = body["id"] as? String {
                UsageTracker.shared.notePostSeen(id)
                model.checkPostReminder()
            }
        case "blockedReel":
            model.showToast("Reels from friends are switched off. Change it under the gear.")
        case "colors":
            model.topColor = WebCoordinator.color(from: body["top"] as? String) ?? model.topColor
            model.bottomColor = WebCoordinator.color(from: body["bottom"] as? String) ?? model.bottomColor
        case "holdEmoji":
            // The person's own quick reactions, read from Instagram's reaction picker (see HoldMenu).
            if let list = body["list"] as? [String], list.count >= 3 {
                HoldMenu.emoji = list
                NotificationCenter.default.post(name: .holdMenuEmoji, object: nil)
            }
        #if DEBUG
        case "holdTest":
            if let x = body["x"] as? Double, let y = body["y"] as? Double {
                holdMenu?.debugOpen(at: CGPoint(x: x, y: y), hover: body["hover"] as? Int)
            }
        #endif
        case "settingsButton":
            model.needsFloatingGear = !((body["present"] as? Bool) ?? false)
        case "haptic":
            if let kind = Haptics.Kind(rawValue: body["kind"] as? String ?? "") {
                Haptics.play(kind)
                #if DEBUG
                DebugLog.write("haptic \(kind.rawValue)")
                #endif
            }
        #if DEBUG
        case "reply":
            DebugLog.write("reply started by a swipe")
        #endif
        case "typing":
            // A box was tapped to type in. What the page says about it decides how the page moves
            // when the keyboard comes up (see `keyboardMoves` in WebContainerView).
            func number(_ key: String) -> CGFloat { CGFloat(body[key] as? Double ?? -1) }
            (model.webView?.superview as? WebContainerView)?.typing = WebContainerView.Typing(
                listTop: number("listTop"), stripBottom: number("stripBottom"), pageHeight: number("height"),
                atEnd: body["atEnd"] as? Bool ?? false, at: Date(), sig: body["sig"] as? String ?? "", upside: body["upside"] as? Bool ?? false,
                live: body["live"] as? Bool ?? false, lift: CGFloat(body["lift"] as? Double ?? 0))
            #if DEBUG
            DebugLog.write("typing: list begins at \(Int(number("listTop"))), strip ends at \(Int(number("stripBottom"))) of \(Int(number("height"))), list at its end: \(body["atEnd"] as? Bool ?? false)")
            #endif
        case "liveListLost":
            (model.webView?.superview as? WebContainerView)?.liveListLost()
        case "boxEmptied":
            // The page emptied the box being typed in (a message was sent). Tell the keyboard the text
            // changed, as any text field does after changing its own text, so it starts again with a capital.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                guard let webView = self?.model.webView else { return }
                func typingView(_ view: UIView) -> (UIView & UITextInput)? {
                    if view.isFirstResponder, let input = view as? (UIView & UITextInput) { return input }
                    for inner in view.subviews { if let found = typingView(inner) { return found } }
                    return nil
                }
                guard let input = typingView(webView) else { return }
                input.inputDelegate?.selectionWillChange(input)
                input.inputDelegate?.selectionDidChange(input)
                input.inputDelegate?.textWillChange(input)
                input.inputDelegate?.textDidChange(input)
                #if DEBUG
                DebugLog.write("box emptied, keyboard told")
                #endif
            }
        case "typingSig":
            // The chat changed while a box is typed in (a message came or went, the box grew).
            (model.webView?.superview as? WebContainerView)?.typing?.sig = body["sig"] as? String ?? ""
        case "callTap":
            // A second call tap while browsing should restore the first call and keep its identity.
            if model.popup != nil { model.callHidden = false; break }
            guard model.callStatus == nil, model.ringing == nil else { break }
            guard model.chatThread != nil else { break }
            let peer = body["peer"] as? [String: Any] ?? [:]
            model.callPeer = CallPeer(name: peer["name"] as? String ?? "",
                                      picture: (peer["picture"] as? String).flatMap { URL(string: $0) })
            model.callMenu = CGRect(x: body["x"] as? Double ?? 300, y: body["y"] as? Double ?? 6,
                                    width: body["w"] as? Double ?? 44, height: body["h"] as? Double ?? 44)
        case "chat":
            let thread = body["thread"] as? String ?? ""
            model.chatThread = thread.isEmpty ? nil : thread
        case "bar":
            var show = body["show"] as? Bool ?? false
            // After a swipe back the bar is already up, under the picture of the page being returned to.
            // The page may say "no bar yet" while it is still redrawing. That waits until the picture
            // comes off (see barAfterCover), so the bar does not go down and up again under the picture.
            if swipeBack.covering, swipeBack.raisedBar {
                barAfterCover = show
                show = true
            }
            if model.barVisible != show { model.barVisible = show }
            let over = show && (body["over"] as? Bool ?? false)
            if model.barOverPage != over { model.barOverPage = over }
            if show, !model.barInstalled {
                model.barInstalled = true
                // The bar only shows when logged in: now is the time to start listening for calls.
                model.calls.listen()
            }
            if let path = body["profile"] as? String, !path.isEmpty { model.bar.profilePath = path }
            if let avatar = body["avatar"] as? String, let url = URL(string: avatar), url != model.bar.avatar {
                model.bar.avatar = url
            }
            if let path = model.bar.profilePath, let avatar = model.bar.avatar {
                store.rememberProfile(path: path, avatar: avatar.absoluteString)
            }
            let unread = (body["unread"] as? Int ?? 0) > 0
            if model.bar.unread != unread { model.bar.unread = unread }
            model.bar.pageShows(BarState.Tab(rawValue: body["tab"] as? String ?? ""))
            #if DEBUG
            DebugLog.write("bar show=\(show)\(over ? " over the page" : "") tab=\(body["tab"] as? String ?? "") path=\(model.webView?.url?.path ?? "")")
            #endif
        case "debug":
            // Only sent while the scroll readout is switched on.
            let text = body["text"] as? String ?? ""
            readout.note(kind: body["kind"] as? String ?? "", text: text)
            #if DEBUG
            if (body["kind"] as? String) != "stats" { DebugLog.write("feed: \(text)") }
            print("[Unhooked] \(text)")
            #endif
        #if DEBUG
        case "perfNote":
            // The page's own notes for the phone log (the message box's place after a Reel viewer).
            PerfLog.write("PAGE \(body["text"] as? String ?? "")")
        case "testLog":
            // Only the test pages in tests/ui/pages send this.
            DebugLog.write("page: \(body["text"] as? String ?? "")")
        #endif
        default:
            break
        }
    }

    /// Reads a CSS colour such as "rgb(30, 30, 30)".
    private static func color(from css: String?) -> UIColor? {
        guard let css else { return nil }
        let numbers = css.split(whereSeparator: { !"0123456789.".contains($0) }).compactMap { Double($0) }
        guard numbers.count >= 3 else { return nil }
        return UIColor(red: numbers[0] / 255, green: numbers[1] / 255, blue: numbers[2] / 255, alpha: 1)
    }

    // MARK: - Which addresses may load

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .cancel }

        // Frames inside the page (embeds, login helpers) are left alone.
        if let target = navigationAction.targetFrame, !target.isMainFrame {
            return .allow
        }

        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "about" { return .allow }

        // instagram://, itms-apps:// and similar would jump out to another app. Refuse.
        guard scheme == "https" || scheme == "http" else { return .cancel }

        // Any other website opens in Safari, not in here.
        guard store.isAllowedHost(url.host) else {
            await UIApplication.shared.open(url)
            return .cancel
        }

        // Blocked Instagram addresses (the Reels feed) go back to the home feed.
        if store.isInstagramHost(url.host), store.isBlocked(path: url.path) {
            #if DEBUG
            print("[Unhooked] blocked \(url.absoluteString)")
            #endif
            let home = store.homeURL
            DispatchQueue.main.async {
                webView.load(URLRequest(url: home))
            }
            return .cancel
        }

        return .allow
    }

    /// The page asks for a new window.
    /// A call: Instagram runs calls in a window of their own (instagram.com/call/...), which talks to
    /// the page that opened it. That gets a real second web view, shown on top until the call ends.
    /// Anything else (a link that wants a new tab): a web view has no tabs, so load it in place.
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        // An empty window (no address yet) is never loaded into the page you are looking at.
        if (url.host ?? "").isEmpty { return nil }
        let wantsWindow = windowFeatures.width != nil || url.path.hasPrefix("/call")
        if store.isInstagramHost(url.host), wantsWindow, !store.isBlocked(path: url.path) {
            let popup = WKWebView(frame: .zero, configuration: configuration)
            popup.uiDelegate = self
            popup.allowsLinkPreview = false
            model.popup = popup
            #if DEBUG
            print("[Unhooked] window opened for \(url.path)")
            #endif
            return popup
        }
        webView.load(navigationAction.request)
        return nil
    }

    /// The window closed itself (the call ended).
    func webViewDidClose(_ webView: WKWebView) {
        if webView === model.popup { model.popup = nil }
    }

    /// Camera and microphone, for calls, voice messages and taking photos. iOS has already asked
    /// whether Unhooked may use them. Without this the web view would ask again, for every call.
    func webView(_ webView: WKWebView,
                 requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(store.isInstagramHost(origin.host) ? .grant : .prompt)
    }

    // MARK: - Loading state

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        #if DEBUG
        model.pageLoadBegan()
        #endif
        // A new page: forget what the old one said about pulling.
        pagePullAllowed = nil
        fingerPull = false
        model.isLoading = true
        model.failure = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        model.isLoading = false
        skipLandingPageIfLoggedOut(webView)
        #if DEBUG
        print("[Unhooked] finished \(webView.url?.absoluteString ?? "nil")")
        DebugLog.write("page loaded \(webView.url?.path ?? "nil")")
        runProbeIfAsked(in: webView)
        #endif
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handle(error)
    }

    func webView(_ webView: WKWebView,
                 didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        handle(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // iOS shut the page's process down (usually to free memory). Start it again.
        readout.pageRestarts += 1
        #if DEBUG
        PerfLog.write("PAGE PROCESS ENDED BY iOS (usually memory), page loaded again")
        #endif
        webView.reload()
    }

    #if DEBUG
    /// Testing aid, debug builds only. Launch with "-probeScript <file> -probeOut <file>"
    /// to run a script in the page a few seconds after it loads and save what it returns.
    /// Used to read the page's structure when writing rules. Not compiled into release builds.
    private var probeDone = false
    private func runProbeIfAsked(in webView: WKWebView) {
        let defaults = UserDefaults.standard
        guard !probeDone,
              let scriptPath = defaults.string(forKey: "probeScript"),
              let script = try? String(contentsOfFile: scriptPath, encoding: .utf8) else { return }
        probeDone = true
        let delay = defaults.double(forKey: "probeDelay")
        let testPicture = defaults.bool(forKey: "testPicture")
        DispatchQueue.main.asyncAfter(deadline: .now() + (delay > 0 ? delay : 6)) {
            if testPicture { self.swipeBack.debugRemember() }
            let finish: (String) -> Void = { text in
                if let outPath = defaults.string(forKey: "probeOut") {
                    try? text.write(toFile: outPath, atomically: true, encoding: .utf8)
                }
                print("[Unhooked] probe done, \(text.count) characters")
                if testPicture { self.swipeBack.debugCover() }
            }
            if script.hasPrefix("// async") {
                // The file is the body of an async function and must "return" a string.
                webView.callAsyncJavaScript(script, arguments: [:], in: nil, in: .page) { result in
                    switch result {
                    case .success(let value): finish((value as? String) ?? "ERROR: no string returned")
                    case .failure(let error): finish("ERROR: \(error)")
                    }
                }
            } else {
                webView.evaluateJavaScript(script) { result, error in
                    finish((result as? String) ?? "ERROR: \(String(describing: error))")
                }
            }
        }
    }
    #endif

    private func handle(_ error: Error) {
        model.isLoading = false
        let nsError = error as NSError
        // A load we cancelled ourselves is not a failure.
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled { return }
        if nsError.domain == "WebKitErrorDomain", nsError.code == 102 { return }
        model.failure = nsError.localizedDescription
    }
}

#if DEBUG
/// Testing aid, debug builds only. Launch with "-eventLog <file>" and the app writes one line per
/// event there (touches, pulls, reloads, where scrolling came to rest). The gesture tests read it.
enum DebugLog {
    private static let path = UserDefaults.standard.string(forKey: "eventLog")
    private static let start = Date()

    static func write(_ text: String) {
        guard let path else { return }
        let line = String(format: "%6.2f  %@\n", Date().timeIntervalSince(start), text)
        guard let data = line.data(using: .utf8) else { return }
        if let handle = FileHandle(forWritingAtPath: path) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: URL(fileURLWithPath: path))
        }
    }
}
#endif
