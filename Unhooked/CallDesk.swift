import SwiftUI
import WebKit

/// Someone is calling right now.
struct IncomingCall: Equatable {
    var name: String
    var picture: URL?
    var video: Bool
}

/// Who a call is with.
struct CallPeer: Equatable {
    var name = ""
    var picture: URL?
}

/// Keep all four positions stable while the call page discovers controls and devices.
struct CallBar: View {
    let page: CallPage
    let press: (String) -> Void
    let end: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            item(page.video == true ? "video.fill" : "video.slash.fill",
                 page.video == true ? "Camera off" : "Camera on", lit: page.video == false,
                 enabled: page.hasVideo) { press("video") }
            item(page.mic == false ? "mic.slash.fill" : "mic.fill",
                 page.mic == false ? "Unmute" : "Mute", lit: page.mic == false,
                 enabled: page.hasMic) { press("mic") }
            item(page.speaker && page.hasSpeaker ? "speaker.wave.2.fill" : "speaker.fill",
                 page.speaker ? "Speaker off" : "Speaker on", lit: page.speaker && page.hasSpeaker,
                 enabled: page.hasSpeaker) { press("speaker") }
            item("phone.down.fill", "End", destructive: true, action: end)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.13)))
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: 378)
    }

    private func item(_ icon: String, _ label: String, lit: Bool = false, enabled: Bool = true,
                      destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(lit ? Color.black : Color.white)
                .frame(width: 56, height: 56)
                .background(destructive ? Color.red : (lit ? .white : .white.opacity(0.16)), in: Circle())
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(enabled ? label : "Unavailable: " + label)
    }
}

/// What Instagram's call window offers right now, as far as its buttons could be recognised.
struct CallPage: Equatable {
    /// A "Start call" or "Join" button is waiting to be pressed.
    var canStart = false
    /// There is a button to end the call: the call is on (ringing or talking).
    var canEnd = false
    /// There is a microphone button.
    var hasMic = false
    /// true: microphone live. false: muted. nil: could not tell.
    var mic: Bool?
    var remoteMuted = false
    /// There is a camera button, and whether the camera is on (nil: could not tell).
    var hasVideo = false
    var video: Bool?
    /// The sound can be switched between the loudspeaker and the ear, and whether it is the loudspeaker.
    var hasSpeaker = false
    var speaker = true
    /// How many moving pictures the page shows. 0 in an audio call.
    var videos = 0
    var videoLayout = false
    var remoteVideo = false
    var selfPreview = false
    var fitVideo = false
    var canFlipCamera = false
    var rearCamera = false
    /// A short line from Instagram's page, such as "Calling..." or the call time. Empty when none was found.
    var status = ""
    var connectedAt: Date?

    /// The page shows the other side as in the call ("+ 1 other", "2 people").
    var together = false

    mutating func updateClock(previous: Date?, receivingAudio: Bool) {
        connectedAt = previous
        let parts = status.split(separator: ":").compactMap { Int($0) }
        if (2...3).contains(parts.count) {
            let seconds = parts.reduce(0) { $0 * 60 + $1 }
            let start = Date().addingTimeInterval(-Double(seconds))
            if abs(previous?.timeIntervalSince(start) ?? 10) > 1.5 { connectedAt = start }
        } else if previous == nil && canEnd && (together || (status.isEmpty && (remoteVideo || receivingAudio))) {
            connectedAt = Date()
        }
    }
}

/// Calls.
///
/// Instagram's site for phones has no calls at all: no call button and no ringing. Its site for computers
/// has both (checked in Instagram's own code: calling is switched on only when the browser says it is a
/// computer). So Unhooked keeps a second copy of Instagram that says it is a computer. It is never shown.
/// It does two jobs:
///   1. Ringing. Instagram's computer site puts up an "Incoming call" box. The script below sees that box
///      and Unhooked shows its own Decline / Join screen. The answer is passed back by pressing Instagram's
///      own button in that box.
///   2. Calling. For a call from a chat, the copy opens the same chat and presses Instagram's own
///      "Audio call" or "Video call" button.
/// Either way Instagram then opens its call window, and that window is what you see.
/// Nothing here talks to Instagram directly: every step is Instagram's own page pressing its own buttons.
@MainActor
final class CallDesk: NSObject, WKScriptMessageHandler, WKUIDelegate, WKNavigationDelegate {
    static let computer = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15"
    private static let inbox = URL(string: "https://www.instagram.com/direct/inbox/")!

    private weak var model: WebModel?
    private(set) var webView: WKWebView?
    /// A call waiting for the copy's page to be ready: true for video, false for audio.
    private var pendingDial: Bool?
    private var dialRound = 0
    /// True once the copy was sent to the login page. It is then left alone until the next start.
    private var loggedOut = false
    /// True once Instagram's "Start call" button in the call window has been pressed for this call.
    private var startPressed = false
    private var windowOpened = Date()
    /// The last thing that happened, in plain words. Shown in Settings so a problem can be reported.
    private(set) var lastEvent = "Not started."

    init(model: WebModel) {
        self.model = model
        super.init()
    }

    private func note(_ text: String) {
        lastEvent = text
        #if DEBUG
        print("[Unhooked] calls: \(text)")
        DebugLog.write("calls \(text)")
        #endif
    }

    /// The unseen copy. Built the first time it is needed.
    private func desk() -> WKWebView {
        if let webView { return webView }
        let configuration = WKWebViewConfiguration()
        // The same saved login as the page you see.
        configuration.websiteDataStore = model?.webView?.configuration.websiteDataStore ?? .default()
        configuration.allowsInlineMediaPlayback = true
        // The ringtone is part of Instagram's "Incoming call" box and must be allowed to start on its own.
        configuration.mediaTypesRequiringUserActionForPlayback = []
        // The call window is opened by a button that this app presses, not by a finger.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        // The call window is made from this same setup, so its script is added here too.
        #if DEBUG
        let record = "true"
        #else
        let record = "false"
        #endif
        // Before the call page's own code: keep hold of its connections and camera streams, so the
        // camera can be switched and the other side's sound watched (see earlyScript).
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.earlyScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.windowScript.replacingOccurrences(of: "%RECORD%", with: record),
                         injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        configuration.userContentController.add(self, name: "unhookedDesk")
        // A computer-sized page, so Instagram lays out its computer site as usual.
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1100, height: 760), configuration: configuration)
        view.customUserAgent = Self.computer
        view.uiDelegate = self
        view.navigationDelegate = self
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        #if DEBUG
        view.isInspectable = true
        #endif
        webView = view
        model?.deskView = view
        return view
    }

    /// Start listening for incoming calls. Called once Instagram is open and logged in.
    func listen() {
        guard RuleStore.shared.incomingCalls, webView == nil, !loggedOut else { return }
        #if DEBUG
        let defaults = UserDefaults.standard
        // Tests and probes use their own pages. The copy stays off unless a test asks for it.
        if defaults.string(forKey: "deskPage") == nil,
           defaults.string(forKey: "testPage") != nil || defaults.string(forKey: "probeScript") != nil { return }
        #endif
        open(Self.inbox)
        note("Listening for calls.")
    }

    /// Stop everything and let the copy go.
    func stop() {
        pendingDial = nil
        model?.callStatus = nil
        model?.ringing = nil
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "unhookedDesk")
        webView?.stopLoading()
        webView = nil
        model?.deskView = nil
        note("Stopped.")
    }

    /// The setting was changed.
    func settingsChanged() {
        loggedOut = false
        if RuleStore.shared.incomingCalls { listen() } else if model?.popup == nil { stop() }
    }

    private func open(_ url: URL) {
        let view = desk()
        #if DEBUG
        // Testing aid: "-deskPage <html file>" gives the copy a page of our own instead of Instagram.
        if let file = UserDefaults.standard.string(forKey: "deskPage") {
            let html = (try? String(contentsOfFile: file, encoding: .utf8)) ?? "<p>Local call fixture could not be read.</p>"
            view.loadHTMLString(html, baseURL: url)
            return
        }
        #endif
        view.load(URLRequest(url: url))
    }

    /// Call the chat that is open. Opens the same chat in the copy and presses Instagram's call button there.
    func dial(thread: String, video: Bool) {
        guard let url = URL(string: "https://www.instagram.com/direct/t/\(thread)/") else { return }
        loggedOut = false
        dialRound += 1
        let round = dialRound
        pendingDial = video
        model?.callStatus = video ? "Starting video call" : "Starting call"
        note("Opening the chat to call.")
        if webView?.url?.path == url.path, webView?.isLoading == false {
            pressCallButton()
        } else {
            open(url)
        }
        // Give up after a while, so the "Starting call" notice never stays for good.
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self, self.dialRound == round, self.model?.callStatus != nil else { return }
            self.fail("The call did not start. Instagram took too long.")
        }
    }

    func cancelDial() {
        dialRound += 1
        pendingDial = nil
        model?.callStatus = nil
        webView?.evaluateJavaScript("window.__unhookedDial && window.__unhookedDial(null)")
        note("Call cancelled before it started.")
    }

    private func pressCallButton() {
        guard let video = pendingDial else { return }
        pendingDial = nil
        webView?.evaluateJavaScript("window.__unhookedDial && window.__unhookedDial(\(video))")
    }

    private func fail(_ text: String) {
        pendingDial = nil
        model?.callStatus = nil
        model?.showToast(text)
        note(text)
    }

    /// Decline or Join was tapped on Unhooked's incoming call screen.
    func answer(_ join: Bool) {
        if join, let call = model?.ringing { model?.callPeer = CallPeer(name: call.name, picture: call.picture) }
        model?.ringing = nil
        if join { model?.callStatus = "Joining call" }
        webView?.evaluateJavaScript("window.__unhookedAnswer ? window.__unhookedAnswer(\(join)) : false") { [weak self] result, _ in
            Task { @MainActor in
                guard let self else { return }
                if (result as? Bool) != true {
                    self.fail(join ? "The call ended before it could be joined." : "The call had already ended.")
                } else {
                    self.note(join ? "Join pressed." : "Call declined.")
                    if join {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
                            guard let self, self.model?.callStatus == "Joining call" else { return }
                            self.fail("The call window did not open.")
                        }
                    }
                }
            }
        }
    }

    /// The call window was closed with Unhooked's own close button.
    func windowClosed() {
        note("Call window closed.")
        // After a call the copy goes back to its waiting place. Without the setting it is not kept at all.
        if RuleStore.shared.incomingCalls {
            if webView?.url?.path != Self.inbox.path { open(Self.inbox) }
        } else {
            stop()
        }
    }

    /// A button on Unhooked's call screen: press the matching button on Instagram's call page.
    /// `what` is "start", "end", "mic" or "video".
    func press(_ what: String) {
        model?.popup?.evaluateJavaScript("window.__unhookedCall ? window.__unhookedCall('\(what)') : false")
    }

    func movePreview(x: CGFloat, y: CGFloat, snap: Bool) {
        model?.popup?.evaluateJavaScript("window.__unhookedMovePreview?.(\(x), \(y), \(snap))")
    }

    /// Messages from the call window's script.
    private func callWindow(_ body: [String: Any], type: String) {
        switch type {
        case "callState":
            var page = CallPage()
            page.canStart = body["canStart"] as? Bool ?? false
            page.canEnd = body["canEnd"] as? Bool ?? false
            page.hasMic = body["hasMic"] as? Bool ?? false
            page.mic = body["mic"] as? Bool
            page.remoteMuted = body["remoteMuted"] as? Bool ?? false
            page.hasVideo = body["hasVideo"] as? Bool ?? false
            page.video = body["video"] as? Bool
            page.hasSpeaker = body["hasSpeaker"] as? Bool ?? false
            page.speaker = body["speaker"] as? Bool ?? true
            page.videos = body["videos"] as? Int ?? 0
            page.videoLayout = body["videoLayout"] as? Bool ?? false
            page.remoteVideo = body["remoteVideo"] as? Bool ?? false
            page.selfPreview = body["selfPreview"] as? Bool ?? false
            page.fitVideo = body["fitVideo"] as? Bool ?? false
            page.canFlipCamera = body["canFlipCamera"] as? Bool ?? false
            page.rearCamera = body["rearCamera"] as? Bool ?? false
            page.status = body["status"] as? String ?? ""
            page.together = body["together"] as? Bool ?? false
            page.updateClock(previous: model?.callPage.connectedAt, receivingAudio: body["receivingAudio"] as? Bool == true)
            if model?.callPage != page { model?.callPage = page }
            if !page.canEnd && page.status.lowercased().hasPrefix("call ended") {
                model?.closeCallWindow()
                return
            }
            // The choice between audio and video was already made, so Instagram's "Start call" is pressed at once.
            if page.canStart, !startPressed {
                startPressed = true
                press("start")
                note("Pressed Start in Instagram's call window.")
            } else if page.canEnd, lastEvent != "The call is on." {
                note("The call is on.")
            }
        case "flipFailed":
            model?.showToast("Camera switch unavailable")
        case "flipLog":
            #if DEBUG
            PerfLog.write("CALL camera switched by \(body["how"] ?? "?") to \(body["to"] ?? "?"), \(body["senders"] ?? 0) sender(s)")
            #endif
        case "callDump":
            #if DEBUG
            // Testing aid: what Instagram's call page is made of (its buttons and short texts), kept in the
            // app's Documents folder so the call screen can be fitted to the real page.
            guard let json = body["json"] as? String,
                  let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
            let file = folder.appendingPathComponent("call-page.jsonl")
            let line = String(format: "{\"at\":%.1f,\"page\":%@}\n", Date().timeIntervalSince(windowOpened), json)
            if let handle = try? FileHandle(forWritingTo: file) {
                if (try? handle.seekToEnd()) ?? 0 < 600_000 { handle.write(Data(line.utf8)) }
                try? handle.close()
            } else {
                try? Data(line.utf8).write(to: file)
            }
            #endif
        default:
            break
        }
    }

    // MARK: Messages from the copy's script

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame,
              let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }
        // The call window shares the copy's setup, so its messages arrive here too.
        if let popup = model?.popup, message.webView === popup {
            callWindow(body, type: type)
            return
        }
        guard message.webView === webView else { return }
        switch type {
        case "ready":
            let path = body["path"] as? String ?? ""
            #if DEBUG
            // Testing aid: note where the copy is and whether Instagram has calling switched on for it.
            let view = webView
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                view?.evaluateJavaScript("(function(){try{var g=require('PolarisCallGatingHelpers');return 'calling='+g.isWebCallingEnabled()+' ringing='+g.isIncomingCallEnabled();}catch(e){return 'switches not readable';}})()") { result, _ in
                    DebugLog.write("calls copy ready at \(path.hasPrefix("/direct/t/") ? "/direct/t/..." : path), \(result as? String ?? "no answer")")
                }
            }
            #endif
            if path.hasPrefix("/accounts/") || path.hasPrefix("/challenge") {
                loggedOut = true
                let wasDialing = pendingDial != nil
                stop()
                if wasDialing { model?.showToast("Instagram wants a login first.") }
                note("Instagram's computer site asked for a login.")
            } else if path.hasPrefix("/direct/t/") {
                pressCallButton()
            }
        case "ring":
            let picture = (body["picture"] as? String).flatMap { URL(string: $0) }
            let call = IncomingCall(name: body["name"] as? String ?? "", picture: picture, video: body["video"] as? Bool ?? false)
            guard model?.popup == nil else { return }   // Already in a call.
            if model?.ringing != call {
                model?.ringing = call
                Haptics.play(.ring)
                note("Incoming call.")
            }
        case "ringEnd":
            if model?.ringing != nil {
                model?.ringing = nil
                note("The incoming call stopped ringing.")
            }
        case "dialing":
            note((body["join"] as? Bool ?? false) ? "Pressed Instagram's Join button." : "Pressed Instagram's call button.")
        case "noButton":
            let labels = (body["labels"] as? [String] ?? []).joined(separator: ", ")
            fail("Instagram showed no call button for this chat.")
            note("No call button found. Page \(body["path"] as? String ?? "?"). Buttons seen: \(labels.isEmpty ? "none" : labels)")
        default:
            break
        }
    }

    // MARK: Windows the copy opens (the call itself)

    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        // Instagram opens the call window empty and fills in the address a moment later.
        let host = navigationAction.request.url?.host
        guard host == nil || host == "" || RuleStore.shared.isInstagramHost(host) else { return nil }
        let window = WKWebView(frame: .zero, configuration: configuration)
        window.customUserAgent = Self.computer
        window.uiDelegate = self
        window.allowsLinkPreview = false
        #if DEBUG
        window.isInspectable = true
        #endif
        startPressed = false
        windowOpened = Date()
        #if DEBUG
        if let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent("call-page.jsonl"))
        }
        #endif
        model?.callStatus = nil
        model?.ringing = nil
        model?.callPage = CallPage()
        model?.showCallPage = false
        model?.popup = window
        note("Instagram opened its call window.")
        return window
    }

    func webViewDidClose(_ webView: WKWebView) {
        if webView === model?.popup {
            model?.closeCallWindow()
        }
    }

    func webView(_ webView: WKWebView,
                 requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(RuleStore.shared.isInstagramHost(origin.host) ? .grant : .prompt)
    }

    func webView(_ webView: WKWebView,
                 didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        if webView === self.webView, pendingDial != nil { fail("Can't reach Instagram to start the call.") }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // iOS closed the copy to save memory. Start it again quietly.
        guard webView === self.webView else { return }
        note("The copy was closed by iOS and restarted.")
        if RuleStore.shared.incomingCalls { open(Self.inbox) }
    }

    // MARK: The script that runs in the copy

    /// Labels are the ones in Instagram's own code on 7 December 2026: "Audio call", "Video call",
    /// "Join Call", and the box text "Incoming audio call..." / "Incoming video call...".
    private static let script = """
    (function () {
      if (window.__unhookedDesk) return;
      // Not in the call window. That one has its own script.
      if (window.opener || /^\\/call/.test(location.pathname)) return;
      window.__unhookedDesk = true;
      function send(o) { try { window.webkit.messageHandlers.unhookedDesk.postMessage(o); } catch (e) {} }
      function buttonOf(node) { return node ? (node.closest('[role="button"], button') || node.parentElement) : null; }
      function byLabel(label) {
        var want = label.toLowerCase();
        var all = document.querySelectorAll('svg[aria-label], [role="button"][aria-label], button[aria-label]');
        for (var i = 0; i < all.length; i++) {
          if ((all[i].getAttribute('aria-label') || '').toLowerCase() === want) return all[i];
        }
        return null;
      }

      // The "Incoming call" box.
      function ringBox() {
        var boxes = document.querySelectorAll('[role="dialog"]');
        for (var i = 0; i < boxes.length; i++) {
          var text = boxes[i].textContent || '';
          if (/Incoming (audio|video) call/i.test(text)) return boxes[i];
        }
        return null;
      }
      function ringButtons(box) {
        var seen = [], out = [];
        var icons = box.querySelectorAll('svg[aria-label]');
        for (var i = 0; i < icons.length; i++) {
          var b = buttonOf(icons[i]);
          if (b && seen.indexOf(b) < 0) { seen.push(b); out.push({ button: b, label: (icons[i].getAttribute('aria-label') || '').toLowerCase() }); }
        }
        return out;
      }

      var lastRing = '';
      var want = null;
      function check() {
        var box = ringBox();
        var key = '';
        if (box) {
          var title = box.querySelector('h2');
          var img = box.querySelector('img');
          var video = /Incoming video call/i.test(box.textContent || '');
          var name = title ? (title.textContent || '').trim() : '';
          key = name + '|' + video;
          if (key !== lastRing) send({ type: 'ring', name: name, picture: img ? img.src : '', video: video });
        } else if (lastRing) {
          send({ type: 'ringEnd' });
        }
        lastRing = key;

        if (want) {
          var join = byLabel('Join Call');
          var target = join ? buttonOf(join) || join : buttonOf(byLabel(want.video ? 'Video call' : 'Audio call'));
          if (target) {
            want = null;
            send({ type: 'dialing', join: !!join });
            target.click();
          } else if (Date.now() > want.until) {
            want = null;
            var labels = [];
            var all = document.querySelectorAll('svg[aria-label]');
            for (var i = 0; i < all.length && labels.length < 24; i++) {
              var l = all[i].getAttribute('aria-label');
              if (l && labels.indexOf(l) < 0) labels.push(l);
            }
            send({ type: 'noButton', path: location.pathname, labels: labels });
          }
        }
      }

      window.__unhookedDial = function (video) {
        want = video === null ? null : { video: !!video, until: Date.now() + 16000 };
        check();
      };
      window.__unhookedAnswer = function (join) {
        var box = ringBox();
        if (!box) return false;
        var buttons = ringButtons(box);
        if (!buttons.length) return false;
        var pick = null;
        for (var i = 0; i < buttons.length; i++) {
          var decline = /decline|ignore|reject|dismiss|close/.test(buttons[i].label);
          if (join ? !decline : decline) { pick = buttons[i].button; break; }
        }
        // Instagram's box has two round buttons: decline first, join second.
        if (!pick) pick = join ? buttons[buttons.length - 1].button : buttons[0].button;
        pick.click();
        return true;
      };

      var queued = false;
      function soon() { if (!queued) { queued = true; setTimeout(function () { queued = false; check(); }, 120); } }
      new MutationObserver(soon).observe(document.documentElement, { childList: true, subtree: true });
      setInterval(check, 1000);
      send({ type: 'ready', path: location.pathname });
    })();
    """
}

extension CallDesk {
    /// The script that runs in Instagram's call window.
    ///
    /// Instagram's call page is made for a computer screen. This script does three things:
    ///   1. It shrinks the page until all of it fits on the phone, for the times the page itself is shown.
    ///   2. It works out which of the page's buttons start the call, end it and mute the microphone, by
    ///      their labels, tells the app, and presses them when the app asks. That is how Unhooked's own
    ///      call screen works: it is a remote control for Instagram's page underneath.
    ///   3. In test builds it keeps a list of the page's buttons and short texts (see "callDump").
    /// The labels are guesses from how such buttons are usually named. They were not read from a real call.
    /// Runs in the call window before Instagram's code. Every connection the page makes and every
    /// camera stream it asks for is kept in a list. Nothing about them is changed here.
    static let earlyScript = """
    (function () {
      if (window.__unhookedPCs) return;
      if (!window.opener && location.pathname.indexOf('/call') !== 0) return;
      window.__unhookedPCs = [];
      window.__unhookedErrors = [];
      function note(text) {
        var list = window.__unhookedErrors;
        if (list.length < 30) list.push(String(text).slice(0, 200));
      }
      window.addEventListener('error', function (e) { note('error: ' + (e.message || e)); });
      window.addEventListener('unhandledrejection', function (e) {
        var r = e.reason; note('rejected: ' + (r && (r.name + ' ' + r.message) || r));
      });
      var Original = window.RTCPeerConnection;
      if (Original) {
        // A subclass, so the page's connections behave exactly as before; they are only kept in a list.
        var Kept = class extends Original {
          constructor() { super(...arguments); window.__unhookedPCs.push(this); }
        };
        window.RTCPeerConnection = Kept;
        if (window.webkitRTCPeerConnection) window.webkitRTCPeerConnection = Kept;
      }
      // After a camera switch the page still holds its old track. Whatever it hands to a
      // connection later is swapped for the newest camera track (see replaceCamera).
      function newest(track) {
        while (track && track.__unhookedNext) track = track.__unhookedNext;
        return track;
      }
      var Sender = window.RTCRtpSender;
      if (Sender && Sender.prototype.replaceTrack) {
        var replace = Sender.prototype.replaceTrack;
        Sender.prototype.replaceTrack = function (track) { return replace.call(this, newest(track)); };
      }
      if (Original && Original.prototype.addTrack) {
        var add = Original.prototype.addTrack;
        Original.prototype.addTrack = function (track) {
          var rest = Array.prototype.slice.call(arguments, 1);
          return add.apply(this, [newest(track)].concat(rest));
        };
      }
    })();
    """

    static let windowScript = """
    (function () {
      if (window.__unhookedCallPage) return;
      if (!(window.opener || /^\\/call/.test(location.pathname))) return;
      window.__unhookedCallPage = true;
      var RECORD = %RECORD%;
      function send(o) { try { window.webkit.messageHandlers.unhookedDesk.postMessage(o); } catch (e) {} }

      function labelOf(el) {
        var l = el.getAttribute('aria-label') || '';
        if (!l) { var s = el.querySelector('svg[aria-label]'); if (s) l = s.getAttribute('aria-label') || ''; }
        if (!l) { var t = el.querySelector('svg title'); if (t) l = t.textContent || ''; }
        return l.replace(/\\s+/g, ' ').trim();
      }
      function textOf(el) { return (el.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 40); }
      function buttons() {
        var list = document.querySelectorAll('button, [role="button"]');
        var out = [];
        for (var i = 0; i < list.length && out.length < 80; i++) {
          var r = list[i].getBoundingClientRect();
          if (r.width < 5 || r.height < 5) continue;
          out.push({ el: list[i], label: labelOf(list[i]), text: textOf(list[i]), pressed: list[i].getAttribute('aria-pressed'), rect: r });
        }
        return out;
      }
      // A participant tile often has role=button too. Never press it as the local mic control.
      function participantMuted(label) {
        return !/^(mic(?:rophone)?\\b|your\\b|you\\b|mute\\b|unmute\\b)/i.test(label) &&
          /(?:, | is | has |'s |’s |: )(?:muted(?: (?:their )?(?:mic|microphone))?|(?:microphone|mic) (?:is )?(?:muted|off))$/i.test(label);
      }
      function remoteMuted(texts) {
        if (texts.some(participantMuted)) return true;
        var nodes = document.querySelectorAll('[aria-label], [title]');
        for (var i = 0; i < nodes.length; i++) {
          var node = nodes[i], label = (node.getAttribute('aria-label') || node.getAttribute('title') || '').trim();
          if (!/muted|mic(?:rophone)? off/i.test(label) || !node.getClientRects().length ||
              node.closest('[aria-label^="Your video" i], [aria-hidden=true]')) continue;
          if (participantMuted(label)) return true;
          // Bare mute glyphs only count inside the known remote tile, never in the toolbar.
          if (!/^(microphone off|mic off|microphone muted|muted)$/i.test(label) || !lastRemote) continue;
          var tile = lastRemote.parentElement;
          for (var depth = 0; tile && depth < 3 && tile !== document.body; depth++, tile = tile.parentElement) {
            if (tile.querySelectorAll('video').length !== 1 || (found.mic && tile.contains(found.mic.el))) break;
            if (tile.contains(node)) return true;
          }
        }
        return false;
      }
      function kind(b) {
        var s = (b.label || b.text).toLowerCase();
        if (!s) return null;
        // "Your video, microphone on" is your own picture, not a button for the microphone.
        if (participantMuted(s) || /, (?:mic|microphone) on$/.test(s) || /^your video/.test(s) || /^to enable/.test(s)) return null;
        if (/\\b(end call|hang ?up|leave call|leave|end)\\b/.test(s)) return 'end';
        if (/^(start call|join call|join|start|call now)$/.test(s)) return 'start';
        if (/^(switch|flip|swap|reverse) (your )?camera$|^(switch to|use) (the )?(front|rear|back) camera$/.test(s)) return 'flip';
        if (/microphone|\\bmic\\b|\\bmute\\b|\\bunmute\\b/.test(s)) return 'mic';
        if (/\\bvideo\\b|camera/.test(s)) return 'video';
        return null;
      }
      function isOn(b) {
        var s = (b.label || b.text).toLowerCase();
        if (/unmute|turn on|\\bstart\\b|enable/.test(s)) return false;
        if (/mute|turn off|\\bstop\\b|disable/.test(s)) return true;
        return null;
      }
      function shortTexts(limit) {
        var out = [];
        if (!document.body) return out;
        var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
        var node, seen = 0;
        while ((node = walker.nextNode()) && seen < 900 && out.length < limit) {
          seen++;
          var t = (node.nodeValue || '').replace(/\\s+/g, ' ').trim();
          if (!t || t.length > 50) continue;
          var p = node.parentElement;
          if (!p || /^(SCRIPT|STYLE|NOSCRIPT|TITLE)$/.test(p.tagName)) continue;
          var r = p.getBoundingClientRect();
          if (r.width < 2 || r.height < 2) continue;
          if (out.indexOf(t) < 0) out.push(t);
        }
        return out;
      }
      function statusLine(texts) {
        for (var i = 0; i < texts.length; i++) {
          if (/^(calling|ringing|connecting|contacting|waiting|no answer|call ended|didn.t answer|unavailable|reconnecting)\\b/i.test(texts[i]) ||
              /^\\d{1,2}:\\d{2}(:\\d{2})?$/.test(texts[i])) return texts[i];
        }
        return '';
      }

      var videoStyle, videoViewport, savedViewport;
      var videoTiles = [], videoParents = [];
      var seenVideoLayout = false, lastRemote, fitVideo = false;

      var rearCamera = false;
      function mirrorPreview(video) {
        var tracks = video.srcObject && video.srcObject.getVideoTracks ? video.srcObject.getVideoTracks() : [];
        var track = tracks[0];
        var facing = track && track.getSettings ? track.getSettings().facingMode : '';
        var switchLabel = found.flip ? found.flip.label || found.flip.text : '';
        var rear = facing === 'environment' || (!facing && (/\\b(back|rear)\\b/i.test(track && track.label || '') || /to front|use (the )?front/i.test(switchLabel)));
        video.toggleAttribute('data-unhooked-mirrored', !rear);
        return rear;
      }

      // Restyle the original players in place. Leave group calls and ambiguous feeds on the old layout.
      function layOutVideo(players, connected, cameraOn) {
        var own = players.filter(function (v) { return v.closest('[aria-label^="Your video" i]'); });
        var remote = players.filter(function (v) { return own.indexOf(v) < 0; });
        // A lone unlabelled player could still be the local camera while the other person joins.
        var knownRemote = remote.length === 1 && (own.length === 1 || (own.length === 0 && (cameraOn === false || remote[0] === lastRemote)));
        if (knownRemote) lastRemote = remote[0];
        var waitingForRemote = remote.length === 0 && (own.length === 1 || (own.length === 0 && seenVideoLayout));
        var active = connected && (knownRemote || waitingForRemote);
        var tiles = active ? (knownRemote ? remote.concat(own) : own) : [];
        var root = document.documentElement;
        if (active && own.length === 1) rearCamera = mirrorPreview(own[0]);
        if (active === root.hasAttribute('data-unhooked-video-layout') &&
            tiles.length === videoTiles.length && tiles.every(function (v, i) { return v === videoTiles[i]; })) {
          return active;
        }
        videoTiles.forEach(function (v) { v.removeAttribute('data-unhooked-video-tile'); });
        videoParents.forEach(function (p) { p.removeAttribute('data-unhooked-video-parent'); });
        videoTiles = tiles;
        videoParents = [];
        if (!active) {
          root.removeAttribute('data-unhooked-video-layout');
          if (videoViewport) videoViewport.content = savedViewport;
          return false;
        }
        seenVideoLayout = true;
        if (!videoStyle) {
          videoStyle = document.createElement('style');
          videoStyle.textContent = `
            html[data-unhooked-video-layout], html[data-unhooked-video-layout] body {
              background: transparent !important; overflow: hidden !important;
            }
            html[data-unhooked-video-layout] body, html[data-unhooked-video-layout] body * { visibility: hidden !important; }
            html[data-unhooked-video-layout] dialog::backdrop { background: transparent !important; }
            html[data-unhooked-video-layout] body *:not(video) { pointer-events: none !important; }
            html[data-unhooked-video-layout] [data-unhooked-video-parent] {
              transform: none !important; filter: none !important; perspective: none !important;
              contain: none !important; will-change: auto !important; clip-path: none !important;
              overflow: visible !important; opacity: 1 !important; z-index: auto !important;
            }
            html[data-unhooked-video-layout] video[data-unhooked-video-tile] {
              visibility: visible !important; position: fixed !important; margin: 0 !important;
              transform: none !important; clip-path: none !important; opacity: 1 !important;
              max-width: none !important; max-height: none !important; pointer-events: none !important;
              background: #101013 !important;
            }
            html[data-unhooked-video-layout] video[data-unhooked-video-tile="remote"] {
              inset: 0 !important; width: 100vw !important; height: 100dvh !important;
              object-fit: cover !important; z-index: 1 !important;
            }
            html[data-unhooked-video-fit] video[data-unhooked-video-tile="remote"] {
              object-fit: contain !important;
            }
            html[data-unhooked-video-layout] video[data-unhooked-video-tile="self"] {
              inset: var(--unhooked-preview-y, calc(100dvh - 270px)) auto auto var(--unhooked-preview-x, calc(100vw - 106px)) !important;
              transition: var(--unhooked-preview-motion, none) !important;
              width: 94px !important; height: 132px !important;
              object-fit: cover !important; z-index: 2 !important; border-radius: 16px !important;
              border: 1px solid #ffffff44 !important; box-sizing: border-box !important;
              box-shadow: 0 3px 14px #0008 !important;
            }
            html[data-unhooked-video-layout] video[data-unhooked-video-tile="self"][data-unhooked-mirrored] {
              transform: scaleX(-1) !important;
            }`;
          document.head.appendChild(videoStyle);
        }
        if (!root.hasAttribute('data-unhooked-video-layout')) {
          videoViewport = document.querySelector('meta[name="viewport"]');
          if (!videoViewport) {
            videoViewport = document.createElement('meta');
            videoViewport.name = 'viewport';
            document.head.appendChild(videoViewport);
          }
          savedViewport = videoViewport.content || 'width=device-width, user-scalable=no';
          videoViewport.content = 'width=device-width, initial-scale=1, user-scalable=no, viewport-fit=cover';
          root.setAttribute('data-unhooked-video-layout', '');
        }
        tiles.forEach(function (v) {
          v.setAttribute('data-unhooked-video-tile', v === lastRemote ? 'remote' : 'self');
          for (var p = v.parentElement; p && p !== root; p = p.parentElement) {
            if (videoParents.indexOf(p) < 0) {
              p.setAttribute('data-unhooked-video-parent', '');
              videoParents.push(p);
            }
          }
        });
        return true;
      }

      window.__unhookedMovePreview = function (x, y, snap) {
        var style = document.documentElement.style;
        style.setProperty('--unhooked-preview-motion', snap ? 'left 220ms ease-out, top 220ms ease-out' : 'none');
        style.setProperty('--unhooked-preview-x', x + 'px');
        style.setProperty('--unhooked-preview-y', y + 'px');
      };

      var found = {};
      var last = '', lastDump = '';
      // Whether the other side's sound stopped arriving. Instagram's page shows no muted label for the
      // other person, so the sound itself is watched: a receiving track the browser marks as muted,
      // or no sound packets for 1.5 seconds while the call is on.
      var heard = { packets: -1, since: 0, silent: false, info: '' };
      async function listen() {
        var pcs = liveConnections();
        if (!pcs.length || !found.end) { heard.silent = false; return; }
        var packets = 0, level = null, trackMuted = false, tracks = 0;
        for (var i = 0; i < pcs.length; i++) {
          pcs[i].getReceivers().forEach(function (r) {
            if (r.track && r.track.kind === 'audio' && r.track.readyState === 'live') { tracks++; if (r.track.muted) trackMuted = true; }
          });
          try {
            var report = await pcs[i].getStats();
            report.forEach(function (st) {
              if (RECORD && st.type === 'inbound-rtp' && !heard.sample) {
                heard.sample = true;
                send({ type: 'callDump', json: JSON.stringify({ inboundSample: st }) });
              }
              if (st.type === 'inbound-rtp' && (st.kind === 'audio' || st.mediaType === 'audio')) {
                packets += st.packetsReceived || 0;
                if (typeof st.audioLevel === 'number') level = Math.max(level || 0, st.audioLevel);
              }
            });
          } catch (e) {}
        }
        var t = Date.now();
        if (packets !== heard.packets) { heard.packets = packets; heard.since = t; }
        // (A muted receiving track says nothing: Instagram keeps a spare one muted all call long.
        // Packets that stop for 2 s mean the other side stopped sending.)
        var together = /\\+ ?1 other|2 people/i.test(shortTexts(20).join(' '));
        var stalled = together && tracks > 0 && t - heard.since > 2000;
        var silent = stalled;
        var info = JSON.stringify({ tracks: tracks, trackMuted: trackMuted, stalled: stalled,
                                    level: level === null ? null : Math.round(level * 1000) / 1000 });
        if (RECORD && (silent !== heard.silent || (info !== heard.info && t - (heard.logged || 0) > 1000))) {
          heard.logged = t;
          send({ type: 'callDump', json: JSON.stringify({ heard: JSON.parse(info), silent: silent }) });
        }
        heard.info = info;
        heard.silent = silent;
      }
      setInterval(listen, 500);
      function read() {
        var list = buttons();
        found = {};
        for (var i = 0; i < list.length; i++) {
          var k = kind(list[i]);
          if (k && !found[k]) found[k] = list[i];
        }
        var players = [];
        var all = document.querySelectorAll('video');
        for (var j = 0; j < all.length; j++) {
          var r = all[j].getBoundingClientRect();
          if (all[j].videoWidth > 0 && r.width > 10 && r.height > 10) players.push(all[j]);
        }
        var texts = shortTexts(60);
        var cameraOn = found.video ? isOn(found.video) : null;
        var videoLayout = layOutVideo(players, !!found.end, cameraOn);
        if (found.end) findOuts();
        sendOut();
        var state = { type: 'callState', canStart: !!found.start && !found.end, canEnd: !!found.end,
                      receivingAudio: Array.from(document.querySelectorAll('audio,video')).some(function (v) {
                        return !v.paused && !v.muted && v.srcObject && v.srcObject.getAudioTracks &&
                          v.srcObject.getAudioTracks().some(function (t) { return !t.muted && t.readyState === 'live'; });
                      }),
                      // The badge only trusts a label: the incoming sound gave no usable signal (8 Dec).
                      remoteMuted: !!found.end && remoteMuted(texts),
                      // "Panagis Xydis + 1 other", "2 people": shown from the moment the other side is in.
                      together: !!found.end && texts.some(function (t) { return /^\\d+ people$|\\+ ?\\d+ others?$/i.test(t); }),
                      hasMic: !!found.mic, mic: found.mic ? isOn(found.mic) : null,
                      hasVideo: !!found.video, video: cameraOn,
                      hasSpeaker: !!outs, speaker: outWant !== 'receiver',
                      videos: players.length, videoLayout: videoLayout, fitVideo: fitVideo,
                      remoteVideo: videoLayout && videoTiles.indexOf(lastRemote) >= 0,
                      selfPreview: videoLayout && videoTiles.some(function (v) { return v !== lastRemote; }),
                      canFlipCamera: !!found.flip, rearCamera: rearCamera, status: statusLine(texts) };
        if (found.end && !window.__unhookedOutputs && navigator.mediaDevices && navigator.mediaDevices.enumerateDevices) {
          window.__unhookedOutputs = true;
          navigator.mediaDevices.enumerateDevices().then(function (list) {
            var names = [];
            for (var i = 0; i < list.length; i++) names.push(list[i].kind + ' | ' + list[i].label);
            send({ type: 'callDump', json: JSON.stringify({ devices: names, setSinkId: typeof HTMLMediaElement.prototype.setSinkId, selectAudioOutput: typeof navigator.mediaDevices.selectAudioOutput }) });
          }, function () {});
        }
        var key = JSON.stringify(state);
        if (key !== last) { last = key; send(state); }
        if (RECORD) {
          var page = { path: location.pathname, title: document.title.slice(0, 60), width: window.innerWidth, height: window.innerHeight,
            buttons: list.slice(0, 50).map(function (b) { return { label: b.label.slice(0, 60), text: b.text, pressed: b.pressed, tag: b.el.tagName,
              x: Math.round(b.rect.left), y: Math.round(b.rect.top), w: Math.round(b.rect.width), h: Math.round(b.rect.height) }; }),
            videos: Array.prototype.map.call(all, function (v) { var q = v.getBoundingClientRect(); return { vw: v.videoWidth, vh: v.videoHeight, muted: v.muted, paused: v.paused,
              x: Math.round(q.left), y: Math.round(q.top), w: Math.round(q.width), h: Math.round(q.height) }; }),
            audios: document.querySelectorAll('audio').length, texts: texts.slice(0, 40),
            errors: (window.__unhookedErrors || []).slice(-10),
            labels: Array.from(new Set(Array.from(document.querySelectorAll('[aria-label], [title], img[alt]')).map(function (n) {
              return (n.getAttribute('aria-label') || n.getAttribute('title') || n.getAttribute('alt') || '').trim().slice(0, 60); })
              .filter(function (l) { return l; }))).slice(0, 60) };
          var dumpKey = JSON.stringify([page.path, page.buttons.map(function (b) { return b.label + '|' + b.text; }), page.videos.length, page.texts, page.labels, page.errors]);
          if (dumpKey !== lastDump) { lastDump = dumpKey; send({ type: 'callDump', json: JSON.stringify(page) }); }
        }
      }

      // Sound from the loudspeaker or from the small one at the ear: the page's players are sent to
      // the one wanted. (The iPhone names them "Speaker" and "Receiver", read from a real call.)
      var outs = null, outWant = '';
      function findOuts() {
        if (outs || !navigator.mediaDevices || !navigator.mediaDevices.enumerateDevices || !HTMLMediaElement.prototype.setSinkId) return;
        navigator.mediaDevices.enumerateDevices().then(function (list) {
          var o = {};
          for (var i = 0; i < list.length; i++) {
            if (list[i].kind !== 'audiooutput') continue;
            if (/^speaker$/i.test(list[i].label)) o.speaker = list[i].deviceId;
            if (/^receiver$/i.test(list[i].label)) o.receiver = list[i].deviceId;
          }
          if (o.speaker && o.receiver) outs = o;
        }, function () {});
      }
      function sendOut() {
        if (!outs || !outWant) return;
        var players = document.querySelectorAll('audio, video');
        for (var i = 0; i < players.length; i++) {
          if (!players[i].setSinkId || players[i].sinkId === outs[outWant]) continue;
          try { players[i].setSinkId(outs[outWant]).catch(function () {}); } catch (e) {}
        }
      }
      // Keep Instagram in charge of the outgoing stream. Never create a preview-only capture.
      var switching = false;
      function cameraSide(label) {
        if (/\\b(front|user|facetime)\\b/i.test(label)) return 'user';
        if (/\\b(back|rear|environment)\\b/i.test(label)) return 'environment';
        return '';
      }
      async function pickCamera(gear) {
        var dialog, close;
        var dialogs = '[role="dialog"], dialog[open]';
        if (Array.from(document.querySelectorAll(dialogs)).some(d => d.getClientRects().length)) return false;
        gear.click();
        try {
          for (var n = 0; n < 12; n++) {
            await new Promise(resolve => setTimeout(resolve, 80));
            dialog = Array.from(document.querySelectorAll(dialogs)).find(d => d.getClientRects().length);
            if (!dialog) continue;
            close = dialog.querySelector('[aria-label="Close settings" i], [aria-label="Close" i]');
            for (var select of dialog.querySelectorAll('select:not(:disabled)')) {
              var current = cameraSide(select.selectedOptions[0]?.text || '');
              if (!current) continue;
              var target = Array.from(select.options).find(o => !o.disabled &&
                cameraSide(o.text) === (current === 'user' ? 'environment' : 'user'));
              if (!target || !/camera|video/i.test(select.parentElement.textContent + ' ' + select.getAttribute('aria-label'))) continue;
              select.selectedIndex = target.index;
              select.dispatchEvent(new Event('input', { bubbles: true }));
              select.dispatchEvent(new Event('change', { bubbles: true }));
              // A changed menu alone does not establish that the camera switched.
              for (var attempt = 0; attempt < 12; attempt++) {
                await new Promise(resolve => setTimeout(resolve, 150));
                var preview = document.querySelector('video[data-unhooked-video-tile="self"]');
                var source = preview?.srcObject?.getVideoTracks?.()[0];
                if (!source) continue;
                var side = source.getSettings?.().facingMode || cameraSide(source.label);
                if (side && side === cameraSide(target.text)) return true;
              }
              throw new Error('No camera confirmation');
            }
          }
          return false;
        } finally {
          if (dialog && dialog.getClientRects().length) {
            if (close) (close.closest('button,[role="button"]') || close).click();
            else gear.click();
          }
        }
      }
      // The site has no switch button. So: open the other camera, hand it to every connection that
      // sends the current one (replaceTrack, no new call setup), and put it in the preview. The page
      // keeps its old track object; that one is made to pass "enabled" and "stop" on to the new one,
      // so Instagram's own camera off and hang up still work.
      function liveConnections() {
        return (window.__unhookedPCs || []).filter(function (pc) { return pc.signalingState !== 'closed'; });
      }
      async function replaceCamera() {
        var senders = [];
        liveConnections().forEach(function (pc) {
          pc.getSenders().forEach(function (s) {
            if (s.track && s.track.kind === 'video' && s.track.readyState === 'live') senders.push(s);
          });
        });
        if (!senders.length || !navigator.mediaDevices) return false;
        var old = senders[0].track;
        var now = old.getSettings ? old.getSettings() : {};
        var side = now.facingMode || (rearCamera ? 'environment' : 'user');
        var target = side === 'environment' ? 'user' : 'environment';
        var want = { facingMode: { exact: target } };
        if (now.width) want.width = { ideal: now.width };
        if (now.height) want.height = { ideal: now.height };
        if (now.frameRate) want.frameRate = { ideal: now.frameRate };
        var stream;
        try {
          stream = await navigator.mediaDevices.getUserMedia({ video: want, audio: false });
        } catch (first) {
          // Some iPhones will not open the second camera while the first one is still running.
          (old.__unhookedStop || old.stop.bind(old))();
          stream = await navigator.mediaDevices.getUserMedia({ video: want, audio: false });
        }
        var fresh = stream.getVideoTracks()[0];
        if (!fresh) return false;
        fresh.enabled = old.enabled;
        for (var i = 0; i < senders.length; i++) {
          if (senders[i].track === old) await senders[i].replaceTrack(fresh);
        }
        Array.from(document.querySelectorAll('video')).forEach(function (v) {
          var st = v.srcObject;
          if (st && st.getVideoTracks && st.getVideoTracks().indexOf(old) >= 0) { st.removeTrack(old); st.addTrack(fresh); }
        });
        // The page still holds the old track and does not know about the new one. What it does to
        // the old one is passed on: camera off ("enabled"), hang up and camera off ("stop"), and
        // handing it to a connection again (earlyScript swaps it for the newest).
        var stopOld = old.__unhookedStop || old.stop.bind(old);
        fresh.__unhookedStop = fresh.stop.bind(fresh);
        old.__unhookedNext = fresh;
        old.stop = function () { fresh.stop(); stopOld(); };
        try {
          Object.defineProperty(old, 'enabled', { configurable: true,
            get: function () { return fresh.enabled; }, set: function (v) { fresh.enabled = v; } });
          Object.defineProperty(old, 'readyState', { configurable: true, get: function () { return fresh.readyState; } });
        } catch (e) {}
        // The old camera is let go without telling the page (a script stop raises no "ended").
        stopOld();
        rearCamera = target === 'environment';
        send({ type: 'flipLog', how: 'replaceTrack', to: target, senders: senders.length });
        return true;
      }
      async function switchCamera() {
        if (switching) return;
        switching = true;
        try {
          if (found.flip) { found.flip.el.click(); return; }
          if (await replaceCamera()) return;
          var self = document.querySelector('video[data-unhooked-video-tile="self"]');
          if (!self || !found.end || (found.video && isOn(found.video) === false)) return;
          var gear = document.querySelector('[aria-label="Settings" i], [aria-label="Call settings" i]')?.closest('button,[role="button"]');
          if (gear && await pickCamera(gear)) return;
          // Some engines can switch a live track. Request the exact side and check the result.
          var track = self.srcObject?.getVideoTracks?.()[0];
          var target = rearCamera ? 'user' : 'environment';
          if (track && track.readyState === 'live' && track.applyConstraints && track.getSettings().facingMode) {
            var constraints = Object.assign({}, track.getConstraints(), { facingMode: { exact: target } });
            await track.applyConstraints(constraints);
            if (track.getSettings().facingMode === target) return;
          }
          send({ type: 'flipFailed' });
        } catch (_) {
          send({ type: 'flipFailed' });
        } finally {
          setTimeout(function () { switching = false; read(); }, 350);
        }
      }
      window.__unhookedCall = function (what) {
        if (what === 'flip') { read(); switchCamera(); return true; }
        if (what === 'fit') {
          fitVideo = !fitVideo;
          document.documentElement.toggleAttribute('data-unhooked-video-fit', fitVideo);
          read();
          return true;
        }
        if (what === 'speaker') {
          if (!outs) return false;
          outWant = outWant === 'receiver' ? 'speaker' : 'receiver';
          sendOut();
          setTimeout(read, 100);
          return true;
        }
        read();
        var b = found[what];
        if (!b) return false;
        b.el.click();
        setTimeout(read, 300);
        return true;
      };

      // Shrink the page until all of it is on screen.
      var fits = 0;
      function fit() {
        if (fits >= 4 || !document.body || !document.head || document.documentElement.hasAttribute('data-unhooked-video-layout')) return;
        var min = 0, max = window.innerWidth;
        var all = document.body.querySelectorAll('*');
        for (var i = 0; i < all.length && i < 4000; i++) {
          var r = all[i].getBoundingClientRect();
          if (r.width < 2 || r.height < 2 || r.left < -2500 || r.right > 4000) continue;
          if (r.left < min) min = r.left;
          if (r.right > max) max = r.right;
        }
        var need = Math.min(Math.ceil(max - min), 1500);
        if (need > window.innerWidth + 12) {
          var meta = document.querySelector('meta[name="viewport"]');
          if (!meta) { meta = document.createElement('meta'); meta.setAttribute('name', 'viewport'); document.head.appendChild(meta); }
          meta.setAttribute('content', 'width=' + need + ', user-scalable=no');
          fits++;
        }
      }

      var queued = false;
      function soon() { if (!queued) { queued = true; setTimeout(function () { queued = false; read(); }, 200); } }
      function watch() {
        if (!document.documentElement) { setTimeout(watch, 100); return; }
        new MutationObserver(soon).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['aria-label', 'aria-pressed'] });
      }
      watch();
      setInterval(read, 1000);
      [900, 2200, 4500, 8000].forEach(function (ms) { setTimeout(fit, ms); });
      read();
    })();
    """
}

/// The little menu under the call button in a chat: audio or video.
struct CallMenu: View {
    let spot: CGRect
    let pick: (Bool) -> Void
    let dismiss: () -> Void
    private let width: CGFloat = 190

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                // A tap anywhere else closes the menu.
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture(perform: dismiss)
                VStack(spacing: 0) {
                    row("Audio call", icon: "phone") { pick(false) }
                    Divider()
                    row("Video call", icon: "video") { pick(true) }
                }
                .frame(width: width)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
                // Right under the button, and never off the screen's edge.
                .offset(x: min(max(spot.maxX - width, 8), geometry.size.width - width - 8), y: spot.maxY + 4)
                .transition(.scale(scale: 0.9, anchor: .topTrailing).combined(with: .opacity))
            }
        }
    }

    private func row(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: icon)
            }
            .font(.body)
            .foregroundStyle(.primary)
            .padding(.horizontal, 16)
            .frame(height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

/// Holds the unseen copy inside the app's window. A page that is not in a window is put to sleep by iOS.
/// The holder is two points wide and sits behind the page, so nothing of it is ever seen.
struct DeskHolder: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> UIView {
        let holder = UIView()
        holder.clipsToBounds = true
        holder.isUserInteractionEnabled = false
        holder.accessibilityElementsHidden = true
        return holder
    }

    func updateUIView(_ holder: UIView, context: Context) {
        if webView.superview !== holder {
            holder.subviews.forEach { $0.removeFromSuperview() }
            holder.addSubview(webView)
        }
    }
}
