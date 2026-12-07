import SwiftUI
import WebKit

/// The web view that shows instagram.com, wrapped so SwiftUI can use it.
struct InstagramWebView: UIViewRepresentable {
    @ObservedObject var model: WebModel

    func makeCoordinator() -> WebCoordinator {
        WebCoordinator(model: model)
    }

    func makeUIView(context: Context) -> WebContainerView {
        let container = InstagramWebView.makeContainer(coordinator: context.coordinator)
        context.coordinator.swipeBack.attach(to: container)
        context.coordinator.readout.attach(to: container, swipeBack: context.coordinator.swipeBack)
        return container
    }

    func updateUIView(_ container: WebContainerView, context: Context) {}

    static func dismantleUIView(_ container: WebContainerView, coordinator: WebCoordinator) {
        coordinator.detach()
    }

    /// Builds the web view, starts the first page and puts the web view in its container.
    /// The same for both kinds of swipe back.
    static func makeContainer(coordinator: WebCoordinator) -> WebContainerView {
        let store = RuleStore.shared

        let configuration = WKWebViewConfiguration()
        // The default store is saved on the phone, so the login survives a restart.
        configuration.websiteDataStore = .default()
        #if DEBUG
        // Testing aid: "-freshSession YES" starts logged out without touching the saved login.
        if UserDefaults.standard.bool(forKey: "freshSession") || UserDefaults.standard.string(forKey: "testPage") != nil {
            configuration.websiteDataStore = .nonPersistent()
        }
        #endif
        configuration.allowsInlineMediaPlayback = true
        for script in Injector.userScripts(for: store.active) {
            configuration.userContentController.addUserScript(script)
        }
        #if DEBUG
        // Testing aid: "-probeStart <file>" runs a script before the page's own code, for looking at
        // things the page sets up while it loads.
        if let file = UserDefaults.standard.string(forKey: "probeStart"),
           let source = try? String(contentsOfFile: file, encoding: .utf8) {
            configuration.userContentController.addUserScript(
                WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        #endif
        // Lets the page script ask the app to open Settings.
        configuration.userContentController.add(coordinator, name: "unhooked")

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = coordinator
        webView.uiDelegate = coordinator
        webView.allowsBackForwardNavigationGestures = true
        // No big preview card when you long-press a link. Apps don't do that.
        webView.allowsLinkPreview = false
        // The page reaches the bottom edge of the screen and pads its own button bar for the home indicator.
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        #if DEBUG
        // Lets Safari on the Mac inspect the page (Develop menu). Debug builds only.
        webView.isInspectable = true
        #endif

        // Pull down far and let go to reload. Done by hand instead of with the system's spinner,
        // because the spinner pushes the page down while it shows and made the top of the feed jump.
        // Pages too short to slide (the messages list) get their pull from the page script instead.
        webView.scrollView.delegate = coordinator

        webView.removeKeyboardStrip()
        webView.ignoreKeyboard()
        webView.scrollView.keyboardDismissMode = .interactive
        #if DEBUG
        TestKeyboard.showOnScreen()
        // Testing aid: "-userAgent <text>" makes the page believe it runs in another browser.
        if let agent = UserDefaults.standard.string(forKey: "userAgent") { webView.customUserAgent = agent }
        #endif
        coordinator.attach(to: webView)

        var start = store.homeURL
        #if DEBUG
        // Testing aid: launch with "-startURL <address>" to open a specific page first.
        if let override = UserDefaults.standard.string(forKey: "startURL"),
           let url = URL(string: override) {
            start = url
        }
        #endif
        // Logged out: open the login form directly. Logged in: open the feed.
        let loginURL = store.loginURL
        let isHome = (start == store.homeURL)
        var testPage: String?
        #if DEBUG
        // Testing aid: "-testPage <html file> -testPath /some/path/" shows a page of our own under an
        // Instagram address, so gestures can be tested on a known layout without touching the account.
        if let file = UserDefaults.standard.string(forKey: "testPage") {
            testPage = (try? String(contentsOfFile: file, encoding: .utf8)) ?? "<p>Local test page could not be read.</p>"
        }
        #endif
        if let testPage {
            let path = UserDefaults.standard.string(forKey: "testPath") ?? "/"
            let address = URL(string: "https://www.instagram.com" + path)!
            if UserDefaults.standard.bool(forKey: "testHistory") {
                // As a page that was really loaded: it gets a place in the history, so steps back work.
                webView.loadSimulatedRequest(URLRequest(url: address), responseHTML: testPage)
            } else {
                webView.loadHTMLString(testPage, baseURL: address)
            }
        } else {
            Task { @MainActor in
                let loggedIn = await coordinator.isLoggedIn(webView)
                webView.load(URLRequest(url: (isHome && !loggedIn) ? loginURL : start))
            }
        }
        return WebContainerView(webView: webView)
    }
}

/// The same web view, set up for the system's swipe back (Settings > Lab, "iPhone's own swipe back"):
/// it is the top page of a navigation controller, and the page behind it shows the picture of the
/// previous page. See "The system's swipe" in SwipeBack.swift.
struct InstagramWebController: UIViewControllerRepresentable {
    @ObservedObject var model: WebModel

    func makeCoordinator() -> WebCoordinator {
        WebCoordinator(model: model)
    }

    func makeUIViewController(context: Context) -> UINavigationController {
        let container = InstagramWebView.makeContainer(coordinator: context.coordinator)
        let livePage = LivePageController(container: container)
        let previousPage = PreviousPageController()
        let navigation = UINavigationController(rootViewController: previousPage)
        navigation.setNavigationBarHidden(true, animated: false)
        // See-through, so that the bottom bar, which sits behind the page, shows under a short picture.
        navigation.view.backgroundColor = .clear
        navigation.pushViewController(livePage, animated: false)
        context.coordinator.swipeBack.attach(to: container, navigation: navigation, livePage: livePage, previousPage: previousPage)
        context.coordinator.readout.attach(to: container, swipeBack: context.coordinator.swipeBack)
        return navigation
    }

    func updateUIViewController(_ navigation: UINavigationController, context: Context) {}

    static func dismantleUIViewController(_ navigation: UINavigationController, coordinator: WebCoordinator) {
        coordinator.detach()
    }
}
