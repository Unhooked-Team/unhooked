import SwiftUI
import WebKit

/// What the screen needs to know: is the page loading, did it fail, which sheets are open.
@MainActor
final class WebModel: ObservableObject {
    @Published var progress: Double = 0
    @Published var isLoading = false
    @Published var failure: String?
    /// The page's own background colour, used to fill the areas around the web view (status bar, home bar).
    @Published var pageColor: UIColor = .systemBackground
    /// The colours actually on screen at the page's top and bottom edge, reported by the page script.
    @Published var topColor: UIColor?
    @Published var bottomColor: UIColor?

    @Published var showSettings = false
    @Published var showIntro = false
    /// The Help sheet: login help, why Instagram opens here, and what Unhooked can and can't see.
    @Published var showHelp = false

    /// The one rule for screens opened from other screens: closing one brings back the screen it
    /// was opened from. Settings opened from Help comes back to Help; the intro shown again from
    /// Settings or Help comes back there.
    enum Screen { case settings, help }
    var afterSettings: Screen?
    var afterIntro: Screen?

    /// Called when Settings or the intro has closed: opens the screen it came from, if any.
    func returnAfter(_ closed: inout Screen?) {
        guard let back = closed else { return }
        closed = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            switch back {
            case .settings: self?.showSettings = true
            case .help: self?.showHelp = true
            }
        }
    }
    /// True on Instagram's login pages. A "Need help logging in?" bar shows there, and the time line does not.
    /// Logging in is not scrolling: time is not counted there, and no limit or break reminder shows.
    @Published var onLoginPage = false {
        didSet {
            guard onLoginPage != oldValue else { return }
            if onLoginPage {
                UsageTracker.shared.stop()
                limitReached = false
                breakNotice = nil
            } else if UIApplication.shared.applicationState == .active {
                UsageTracker.shared.start()
                checkLimits()
            }
        }
    }
    /// True when the gear could not be placed in Instagram's bottom bar, so the app shows its own.
    @Published var needsFloatingGear = false
    /// Goes up every time a setting is changed, so the page can be refreshed afterwards.
    @Published var settingsEdits = 0
    /// A short message shown at the bottom of the screen for a moment.
    @Published var toast: String?
    private var toastRound = 0

    /// Unhooked's own bottom bar: whether it belongs on screen right now, and what it shows.
    @Published var barVisible = false
    /// True once the bar has been on screen. From then on it is kept in place behind the page,
    /// ready to be seen the moment the page slides away or stops covering it.
    @Published var barInstalled = false
    let bar = BarState()
    /// A window Instagram opened for itself (a call). Shown on top of everything until it closes.
    @Published var popup: WKWebView? {
        didSet {
            if popup !== oldValue { callHidden = false }
        }
    }
    /// The call goes on, but its screen is put away so the rest of the app can be used meanwhile.
    @Published var callHidden = false
    /// True while the keyboard is up. The page then ends at the keyboard and the bottom bar steps aside.
    @Published var keyboardUp = false
    /// The bar is drawn over the page for a moment, and the page already runs to the bottom of the
    /// screen underneath it: on the way into a chat, until the chat is drawn.
    @Published var barOverPage = false
    private var keyboardWatcher: KeyboardWatcher?
    /// Lab: the Liquid Glass bottom bar (iOS 26 and later). Changes when Settings closes.
    @Published var glassBar = RuleStore.shared.active.glassBar
    /// The chat that is open, by Instagram's number for it. nil when no chat is open.
    @Published var chatThread: String?
    /// The call button in a chat was tapped: ask "audio or video" before ringing anyone.
    /// The value is where the button sits on the page, so the little menu can open right under it.
    @Published var callMenu: CGRect?
    /// Who the call is with, for Unhooked's own call screen.
    @Published var callPeer = CallPeer()
    /// What Instagram's call window offers right now (see CallDesk).
    @Published var callPage = CallPage()
    /// True while Instagram's own call page is shown instead of Unhooked's call screen.
    @Published var showCallPage = false
    /// Someone is calling. Unhooked shows its own Decline / Join screen for it.
    @Published var ringing: IncomingCall?
    /// A short notice while a call is being set up ("Starting call"). nil when nothing is being set up.
    @Published var callStatus: String?
    /// The unseen second copy of Instagram that does the calling (see CallDesk). nil while it is not needed.
    @Published var deskView: WKWebView?
    private(set) lazy var calls = CallDesk(model: self)

    /// Today's time is up: the "that's your time for today" screen is showing.
    @Published var limitReached = false
    /// The "that's 50 posts today" screen (Settings > Time limits, scroll reminder): the count it came up at.
    @Published var postReminder: Int?
    /// "I'm done for now" on that screen: the page stays covered until Unhooked has been left.
    @Published var doneForNow = false
    /// A gentle "time for a break?" line at the top of the screen. nil when none is showing.
    @Published var breakNotice: String?
    private var breaksShown = 0
    private var breakSitting = Date.distantPast
    private var breakRound = 0

    /// How far along a pull down to reload is. Kept apart so that a pull redraws only its own little arrow.
    let pull = PullState()

    weak var webView: WKWebView?
    weak var swipeBack: SwipeBackController?
    weak var readout: ScrollReadout?
    private var appliedEdits = 0

    init() {
        let defaults = UserDefaults.standard
        showIntro = !defaults.bool(forKey: "hasSeenIntro")
        // In bare mode there is no gear in Instagram's bar, so the app shows its own.
        needsFloatingGear = RuleStore.shared.bareMode
        #if DEBUG
        // Testing aids: "-skipIntro YES", "-showIntro YES", "-openSettings YES".
        if defaults.bool(forKey: "skipIntro") { showIntro = false }
        if defaults.bool(forKey: "showIntro") { showIntro = true }
        if defaults.bool(forKey: "openSettings") { showSettings = true }
        if defaults.bool(forKey: "openHelp") { showHelp = true }
        // "-resetExtra YES": forget today's extra minutes, so "5 more minutes" can be tried again.
        if defaults.bool(forKey: "resetExtra") {
            defaults.removeObject(forKey: "limit.extraDay")
            defaults.removeObject(forKey: "limit.extraMinutes")
        }
        // "-resetReminder YES": forget which scroll reminders came up today.
        if defaults.bool(forKey: "resetReminder") { defaults.removeObject(forKey: "postReminder.day") }
        #endif
        keyboardWatcher = KeyboardWatcher(model: self)
        #if DEBUG
        // Local fixtures should never show the cached account photo.
        if defaults.string(forKey: "testPage") != nil { return }
        #endif
        // The bottom bar shows your picture from the first moment, as it was last seen.
        bar.profilePath = defaults.string(forKey: "bar.profilePath")
        bar.avatar = defaults.string(forKey: "bar.avatar").flatMap { URL(string: $0) }
    }

    // MARK: Daily limit and break reminder

    /// Called a few times a minute while the app is on screen.
    func checkLimits() {
        let store = RuleStore.shared
        let usage = UsageTracker.shared
        // Not while logging in.
        if onLoginPage {
            limitReached = false
            return
        }
        // The limit is for scrolling. It does not interrupt a call, and it does not apply in messages-only mode.
        let applies = store.dailyLimit > 0 && !store.active.messagesOnly && popup == nil && ringing == nil && !showIntro
        if applies {
            let allowed = Double(store.dailyLimit + store.extraMinutesToday) * 60
            if usage.todaySeconds >= allowed, !limitReached {
                limitReached = true
                Haptics.play(.ring)
            }
        } else if limitReached {
            limitReached = false
        }
        guard store.breakEvery > 0, !limitReached, popup == nil else { return }
        if breakSitting != usage.sittingStartedAt {
            breakSitting = usage.sittingStartedAt
            breaksShown = 0
        }
        let due = Int(usage.sittingSeconds / Double(store.breakEvery * 60))
        if due > breaksShown {
            breaksShown = due
            breakRound += 1
            let round = breakRound
            breakNotice = "\(MinutesField.text(due * store.breakEvery)) in one go. Time for a short break?"
            Haptics.play(.send)
            DispatchQueue.main.asyncAfter(deadline: .now() + 9) { [weak self] in
                if self?.breakRound == round { self?.breakNotice = nil }
            }
        }
    }

    /// After each post counted in the feed: has today's count just passed the next reminder?
    func checkPostReminder() {
        let store = RuleStore.shared
        let every = store.postReminderEvery
        guard every > 0, postReminder == nil, !doneForNow, !limitReached, !onLoginPage, !showIntro,
              popup == nil, ringing == nil else { return }
        let reached = UsageTracker.shared.postsToday / every * every
        guard reached > 0, reached > store.postReminderShownToday else { return }
        store.postReminderShownToday = reached
        postReminder = reached
        Haptics.play(.send)
    }

    /// "Keep scrolling": the next reminder comes after as many posts again.
    func keepScrolling() { postReminder = nil }

    /// "I'm done for now": a calm screen over the page until Unhooked is left. (An app may not close
    /// itself on an iPhone, so the screen says how to.)
    func doneScrolling() {
        postReminder = nil
        doneForNow = true
    }

    /// "5 more minutes" on the limit screen.
    func moreTime() {
        RuleStore.shared.extraMinutesToday += 5
        limitReached = false
    }

    /// "Messages only for the rest of today" on the limit screen: the feed and search close until midnight.
    func messagesOnlyForToday() {
        RuleStore.shared.messagesOnlyToday = true
        limitReached = false
        settingsEdits += 1
        applyRulesIfEdited()
    }

    func retry() {
        failure = nil
        guard let webView else { return }
        if webView.url == nil {
            webView.load(URLRequest(url: RuleStore.shared.homeURL))
        } else {
            webView.reload()
        }
    }

    /// Our own call button. Instagram's phone site has no call button, so the call is made by the
    /// unseen copy of Instagram's computer site, which presses Instagram's own call button (see CallDesk).
    func startCall(video: Bool) {
        guard let thread = chatThread else { return }
        calls.dial(thread: thread, video: video)
    }

    #if DEBUG
    private weak var probingView: WKWebView?
    private var loadingSince: TimeInterval?
    private var watchGeneration = 0

    func pageLoadBegan() {
        watchGeneration += 1
        probingView = nil
        loadingSince = ProcessInfo.processInfo.systemUptime
    }

    /// One outstanding request at most. A hung page cannot drain a queue of
    /// expensive checks when it starts answering again.
    func watchPage() {
        guard let webView else { return }
        let started = ProcessInfo.processInfo.systemUptime
        let frame = webView.frame
        let scroll = webView.scrollView
        let viewSize = "web view \(Int(frame.width))x\(Int(frame.height)), y=\(Int(scroll.contentOffset.y)), keyboard=\(keyboardUp), cover=\(swipeBack?.covering == true)"
        if webView.isLoading {
            if let loadingSince {
                PerfLog.write("PAGE STILL LOADING for at least \(Int(started - loadingSince)) s, \(viewSize)")
            } else {
                loadingSince = started
            }
            return
        }
        loadingSince = nil
        guard probingView !== webView else { return }
        probingView = webView
        let generation = watchGeneration
        let trace = UserDefaults.standard.bool(forKey: "watchPageTrace")
        let ask = """
        (() => {
          const media = Array.prototype.some.call(document.querySelectorAll('img, video, canvas, svg, iframe'), el => {
            const rect = el.getBoundingClientRect();
            if (rect.width < 24 || rect.height < 24 || rect.bottom <= 0 || rect.right <= 0 ||
                rect.top >= innerHeight || rect.left >= innerWidth) return false;
            const style = getComputedStyle(el);
            return style.visibility === 'visible' && Number(style.opacity) > 0;
          });
          // Finding one visible graphic is enough. Avoid extracting all page
          // text on healthy media pages unless the fixture requests a trace.
          const chars = media && !\(trace) ? -1 : (document.body?.innerText || '').trim().length;
          const hits = [0.2, 0.5, 0.8].filter(y => {
            const el = document.elementFromPoint(innerWidth / 2, innerHeight * y);
            return el && el !== document.body && el !== document.documentElement;
          }).length;
          return { chars, media: Number(media), hits, width: innerWidth, height: innerHeight };
        })()
        """
        var answered = false
        let record: (String) -> Void = { message in
            PerfLog.write(message)
            DebugLog.write(message)
        }
        webView.evaluateJavaScript(ask) { [weak self, weak webView] result, error in
            answered = true
            guard let self, let webView, self.watchGeneration == generation, self.probingView === webView else { return }
            self.probingView = nil
            guard self.webView === webView, !webView.isLoading else { return }
            if let error = error as NSError? {
                record("PAGE PROBE ERROR: \(error.domain) \(error.code), \(viewSize)")
                return
            }
            guard let page = result as? [String: Int], let chars = page["chars"], let media = page["media"],
                  let width = page["width"], let height = page["height"] else {
                record("PAGE PROBE ERROR: unexpected response, \(viewSize)")
                return
            }
            let textCount = chars < 0 ? "unchecked" : String(chars)
            let summary = "\(textCount) chars, \(media) media, hits=\(page["hits"] ?? 0)/3, page \(width)x\(height), \(viewSize)"
            if ProcessInfo.processInfo.systemUptime - started >= 4 {
                record("PAGE PROBE ANSWERED LATE: \(summary)")
            }
            if frame.height < 200 || height < 200 {
                record("PAGE VIEWPORT SHORT: \(summary)")
            }
            if chars < 15 && media == 0 {
                record("PAGE LOOKS EMPTY: \(summary)")
            } else if trace {
                DebugLog.write("PAGE PROBE OK: \(summary)")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self, weak webView] in
            if !answered, let webView, self?.watchGeneration == generation, self?.webView === webView, !webView.isLoading {
                record("PAGE DID NOT ANSWER in 4 s, \(viewSize)")
            }
        }
    }
    #endif

    /// One finish path for local hang-up, a closed popup and the site’s end screen.
    func closeCallWindow() {
        guard popup != nil else { return }
        if let start = callPage.connectedAt {
            let seconds = max(0, Int(Date().timeIntervalSince(start)))
            let duration = seconds >= 3600
                ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
                : String(format: "%d:%02d", seconds / 60, seconds % 60)
            showToast("Call ended · " + duration, duration: 4)
        }
        popup = nil
        callPage = CallPage()
        showCallPage = false
        calls.windowClosed()
    }

    /// Settings > Log out: removes the Instagram login and everything Instagram saved here, then shows the login page.
    func logOut() {
        calls.stop()
        guard let webView else { return }
        let store = webView.configuration.websiteDataStore
        store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { [weak self] in
            Task { @MainActor in
                self?.barVisible = false
                self?.barInstalled = false
                self?.chatThread = nil
                self?.webView?.load(URLRequest(url: RuleStore.shared.loginURL))
            }
        }
    }

    /// A button in the bottom bar was tapped: send the page there.
    func go(_ tab: BarState.Tab) {
        webView?.evaluateJavaScript("window.__unhookedGo && window.__unhookedGo('\(tab.rawValue)')")
    }

    func showToast(_ text: String, duration: TimeInterval = 2.6) {
        toastRound += 1
        let round = toastRound
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            if self?.toastRound == round { self?.toast = nil }
        }
    }

    func finishIntro() {
        UserDefaults.standard.set(true, forKey: "hasSeenIntro")
        showIntro = false
    }

    /// Rebuilds the page script from the current settings and reloads, if anything changed.
    func applyRulesIfEdited() {
        guard settingsEdits != appliedEdits else { return }
        appliedEdits = settingsEdits
        RuleStore.shared.refresh()
        glassBar = RuleStore.shared.active.glassBar
        swipeBack?.setEnabled(RuleStore.shared.smoothSwipe)
        readout?.setEnabled(RuleStore.shared.scrollReadout)
        guard let webView else { return }
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        for script in Injector.userScripts(for: RuleStore.shared.active) {
            controller.addUserScript(script)
        }
        needsFloatingGear = RuleStore.shared.bareMode
        barVisible = false
        barInstalled = false
        // A page that the new settings close (the feed, in messages-only mode) is left for the new home page.
        if let path = webView.url?.path, RuleStore.shared.isBlocked(path: path) {
            webView.load(URLRequest(url: RuleStore.shared.homeURL))
        } else {
            webView.reload()
        }
    }
}

/// A pull down to reload, from 0 (not pulling) to 1 (let go now and the page reloads).
@MainActor
final class PullState: ObservableObject {
    @Published private(set) var progress: CGFloat = 0
    /// True while a finger is pulling. False when the arrow is on its way back up.
    @Published private(set) var live = false
    private var armed = false

    func set(_ value: CGFloat, live: Bool) {
        let clamped = min(max(value, 0), 1)
        // A small tick in the hand at the point where letting go will reload.
        if clamped >= 1, !armed, live {
            Haptics.play(.select)
        }
        armed = clamped >= 1
        if self.live != live { self.live = live }
        if clamped != progress { progress = clamped }
    }
}
