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

/// Unhooked's own row of call buttons. It lies over Instagram's call page, whose own row (small and
/// made for a mouse) is see-through underneath, and presses Instagram's buttons.
struct CallBar: View {
    let page: CallPage
    let press: (String) -> Void
    let end: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if page.hasVideo {
                item(icon: page.video == true ? "video.fill" : "video.slash.fill", lit: page.video != true,
                     label: page.video == true ? "Camera off" : "Camera on") { press("video") }
            }
            if page.hasMic {
                item(icon: page.mic == false ? "mic.slash.fill" : "mic.fill", lit: page.mic == false,
                     label: page.mic == false ? "Unmute" : "Mute") { press("mic") }
            }
            if page.hasSpeaker {
                item(icon: page.speaker ? "speaker.wave.2.fill" : "speaker.fill", lit: page.speaker,
                     label: page.speaker ? "Speaker off" : "Speaker on") { press("speaker") }
            }
            Button(action: end) {
                Image(systemName: "phone.down.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 60, height: 60)
                    .background(Color.red, in: Circle())
                    .frame(maxWidth: .infinity)
            }
            .accessibilityLabel("End")
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(Color(white: 0.16), in: Capsule())
    }

    /// `lit`: switched off or muted, shown as a white disc.
    private func item(icon: String, lit: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(lit ? Color.black : Color.white)
                .frame(width: 52, height: 52)
                .background(lit ? Color.white : Color.white.opacity(0.14), in: Circle())
                .frame(maxWidth: .infinity)
        }
        .accessibilityLabel(label)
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
    var canOpenCameraSettings = false
    var cameraSettings = false
    /// A short line from Instagram's page, such as "Calling..." or the call time. Empty when none was found.
    var status = ""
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

    func movePreview(x: CGFloat, y: CGFloat, snap: Bool = false) {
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
            page.canOpenCameraSettings = body["canOpenCameraSettings"] as? Bool ?? false
            page.cameraSettings = body["cameraSettings"] as? Bool ?? false
            page.status = body["status"] as? String ?? ""
            if model?.callPage != page { model?.callPage = page }
            // The choice between audio and video was already made, so Instagram's "Start call" is pressed at once.
            if page.canStart, !startPressed {
                startPressed = true
                press("start")
                note("Pressed Start in Instagram's call window.")
            } else if page.canEnd, lastEvent != "The call is on." {
                note("The call is on.")
            }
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
            model?.popup = nil
            model?.callPage = CallPage()
            model?.showCallPage = false
            windowClosed()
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
      function kind(b) {
        var s = (b.label || b.text).toLowerCase();
        if (!s) return null;
        // "Your video, microphone on" is your own picture, not a button for the microphone.
        if (/^your video/.test(s) || /^to enable/.test(s)) return null;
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

      var cameraSettings = false;
      var cameraPanel, cameraStyle, cameraViewport, cameraViewportContent;
      function settingsButton() {
        var glyph = document.querySelector('[aria-label="Settings"]');
        var button = glyph && glyph.closest('button, [role="button"]');
        return button && !button.matches(':disabled, [aria-disabled="true"]') ? button : null;
      }

      function layOutCameraSettings() {
        var root = document.documentElement;
        var panel = cameraSettings && Array.from(document.querySelectorAll('[role="dialog"], dialog[open]')).find(function (node) {
          var box = node.getBoundingClientRect();
          return box.width > 0 && box.height > 0 && getComputedStyle(node).visibility === 'visible';
        });
        if (panel === cameraPanel || (!panel && !cameraPanel)) return;
        if (cameraPanel) cameraPanel.removeAttribute('data-unhooked-camera-dialog');
        cameraPanel = panel;
        root.toggleAttribute('data-unhooked-camera-panel', !!panel);
        if (!panel) {
          if (cameraViewport) cameraViewport.content = cameraViewportContent;
          cameraViewport = null;
          return;
        }
        if (!cameraStyle) {
          cameraStyle = document.createElement('style');
          cameraStyle.textContent = `
            html[data-unhooked-camera-panel] body * { visibility: hidden !important; }
            html[data-unhooked-camera-panel] [data-unhooked-camera-dialog],
            html[data-unhooked-camera-panel] [data-unhooked-camera-dialog] * { visibility: visible !important; }
            html[data-unhooked-camera-panel] [data-unhooked-camera-dialog] {
              position: fixed !important; inset: 12px 12px auto !important; width: auto !important;
              max-height: calc(100dvh - 24px) !important; margin: 0 !important; box-sizing: border-box !important;
              transform: none !important; overflow: auto !important; z-index: 20 !important;
              padding: 18px !important; border-radius: 20px !important;
              background: #202024 !important; color: white !important; color-scheme: dark;
              font: 16px -apple-system, sans-serif !important;
            }
            html[data-unhooked-camera-panel] [data-unhooked-camera-dialog] select { min-height: 36px; font-size: 16px; }`;
          document.head.appendChild(cameraStyle);
        }
        if (!cameraViewport) {
          cameraViewport = document.querySelector('meta[name="viewport"]');
          if (cameraViewport) {
            cameraViewportContent = cameraViewport.content;
            cameraViewport.content = 'width=device-width, initial-scale=1, user-scalable=no';
          }
        }
        panel.setAttribute('data-unhooked-camera-dialog', '');
      }

      function tidy() {
        // "Enter Full Screen" does nothing useful on a phone, and Unhooked's close button sits there.
        var full = document.querySelector('[aria-label="Enter Full Screen"]');
        if (full && full.style.display !== 'none') full.style.display = 'none';
        var gear = settingsButton();
        if (gear && gear.style.visibility !== (cameraSettings ? '' : 'hidden')) {
          gear.style.visibility = cameraSettings ? '' : 'hidden';
        }
        // No pinching the page smaller or bigger: this is a call screen, not a page to zoom.
        var port = document.querySelector('meta[name="viewport"]');
        if (port && !/user-scalable/.test(port.getAttribute('content') || '')) {
          port.setAttribute('content', (port.getAttribute('content') || 'width=device-width') + ', user-scalable=no');
        }
      }

      var videoStyle, videoViewport, savedViewport;
      var videoTiles = [], videoParents = [];
      var seenVideoLayout = false, lastRemote, fitVideo = false;

      function mirrorPreview(video) {
        var tracks = video.srcObject && video.srcObject.getVideoTracks ? video.srcObject.getVideoTracks() : [];
        var track = tracks[0];
        var facing = track && track.getSettings ? track.getSettings().facingMode : '';
        var switchLabel = found.flip ? found.flip.label || found.flip.text : '';
        var rear = facing === 'environment' || (!facing && (/\\b(back|rear)\\b/i.test(track && track.label || '') || /to front|use (the )?front/i.test(switchLabel)));
        video.toggleAttribute('data-unhooked-mirrored', !rear);
      }

      // Restyle the original players in place. Leave group calls and ambiguous feeds on the old layout.
      function layOutVideo(players, connected, cameraOn) {
        var own = players.filter(function (v) { return v.closest('[aria-label^="Your video" i]'); });
        var remote = players.filter(function (v) { return own.indexOf(v) < 0; });
        // A lone unlabelled player could still be the local camera while the other person joins.
        var knownRemote = remote.length === 1 && (own.length === 1 || (own.length === 0 && (cameraOn === false || remote[0] === lastRemote)));
        if (knownRemote) lastRemote = remote[0];
        var waitingForRemote = remote.length === 0 && (own.length === 1 || (own.length === 0 && seenVideoLayout));
        var active = connected && !cameraSettings && (knownRemote || waitingForRemote);
        var tiles = active ? (knownRemote ? remote.concat(own) : own) : [];
        var root = document.documentElement;
        if (active && own.length === 1) mirrorPreview(own[0]);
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
              background: #101013 !important; overflow: hidden !important;
            }
            html[data-unhooked-video-layout] body * { visibility: hidden !important; }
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
              inset: var(--unhooked-preview-y, calc(100dvh - 144px)) auto auto var(--unhooked-preview-x, calc(100vw - 106px)) !important;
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
          videoViewport.content = 'width=device-width, initial-scale=1, user-scalable=no';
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
        style.setProperty('--unhooked-preview-x', snap ? (x === 0 ? '12px' : 'calc(100vw - 106px)') : x + 'px');
        style.setProperty('--unhooked-preview-y', snap ? (y === 0 ? '12px' : 'calc(100dvh - 144px)') : y + 'px');
      };

      var found = {};
      var last = '', lastDump = '';
      function read() {
        try { tidy(); } catch (e) {}
        var list = buttons();
        found = {};
        for (var i = 0; i < list.length; i++) {
          var k = kind(list[i]);
          if (k && !found[k]) found[k] = list[i];
        }
        var videos = 0;
        var players = [];
        var all = document.querySelectorAll('video');
        for (var j = 0; j < all.length; j++) {
          var r = all[j].getBoundingClientRect();
          if (all[j].videoWidth > 0 && r.width > 60 && r.height > 60) videos++;
          if (all[j].videoWidth > 0 && r.width > 10 && r.height > 10) players.push(all[j]);
        }
        var texts = shortTexts(60);
        var cameraOn = found.video ? isOn(found.video) : null;
        var videoLayout = layOutVideo(players, !!found.end, cameraOn);
        layOutCameraSettings();
        if (found.end) findOuts();
        sendOut();
        var state = { type: 'callState', canStart: !!found.start && !found.end, canEnd: !!found.end,
                      hasMic: !!found.mic, mic: found.mic ? isOn(found.mic) : null,
                      hasVideo: !!found.video, video: cameraOn,
                      hasSpeaker: !!outs, speaker: outWant !== 'receiver',
                      videos: videos, videoLayout: videoLayout, fitVideo: fitVideo,
                      remoteVideo: videoLayout && videoTiles.indexOf(lastRemote) >= 0,
                      selfPreview: videoLayout && videoTiles.some(function (v) { return v !== lastRemote; }),
                      canFlipCamera: !!found.flip, canOpenCameraSettings: !!settingsButton(),
                      cameraSettings: cameraSettings, status: statusLine(texts) };
        // The call is on: Unhooked shows its own row of buttons at the bottom, which press these.
        // Instagram's own row is made see-through (not removed: it still has to be found and pressed).
        if (found.end && !window.__unhookedOutputs && navigator.mediaDevices && navigator.mediaDevices.enumerateDevices) {
          window.__unhookedOutputs = true;
          navigator.mediaDevices.enumerateDevices().then(function (list) {
            var names = [];
            for (var i = 0; i < list.length; i++) names.push(list[i].kind + ' | ' + list[i].label);
            send({ type: 'callDump', json: JSON.stringify({ devices: names, setSinkId: typeof HTMLMediaElement.prototype.setSinkId, selectAudioOutput: typeof navigator.mediaDevices.selectAudioOutput }) });
          }, function () {});
        }
        if (found.end) {
          ['end', 'mic', 'video', 'flip'].forEach(function (k) { if (found[k] && found[k].el.style.opacity !== '0') found[k].el.style.opacity = '0'; });
          var more = document.querySelector('[aria-label="More call controls"]');
          if (more && more.style.opacity !== '0') more.style.opacity = '0';
        }
        var key = JSON.stringify(state);
        if (key !== last) { last = key; send(state); }
        if (RECORD) {
          var page = { path: location.pathname, title: document.title.slice(0, 60), width: window.innerWidth, height: window.innerHeight,
            buttons: list.slice(0, 50).map(function (b) { return { label: b.label.slice(0, 60), text: b.text, pressed: b.pressed, tag: b.el.tagName,
              x: Math.round(b.rect.left), y: Math.round(b.rect.top), w: Math.round(b.rect.width), h: Math.round(b.rect.height) }; }),
            videos: Array.prototype.map.call(all, function (v) { var q = v.getBoundingClientRect(); return { vw: v.videoWidth, vh: v.videoHeight, muted: v.muted, paused: v.paused,
              x: Math.round(q.left), y: Math.round(q.top), w: Math.round(q.width), h: Math.round(q.height) }; }),
            audios: document.querySelectorAll('audio').length, texts: texts.slice(0, 40) };
          var dumpKey = JSON.stringify([page.path, page.buttons.map(function (b) { return b.label + '|' + b.text; }), page.videos.length, page.texts]);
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
      window.__unhookedCall = function (what) {
        if (what === 'fit') {
          fitVideo = !fitVideo;
          document.documentElement.toggleAttribute('data-unhooked-video-fit', fitVideo);
          read();
          return true;
        }
        if (what === 'cameraSettings' || what === 'closeCameraSettings') {
          var gear = settingsButton();
          if (what === 'cameraSettings' && !gear) return false;
          cameraSettings = what === 'cameraSettings';
          if (cameraSettings) gear.click();
          else {
            var close = document.querySelector('[aria-label="Close settings" i], [role="dialog"] button[aria-label="Close" i]');
            if (close) close.click();
            layOutCameraSettings();
          }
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
        if (fits >= 4 || !document.body || !document.head || cameraPanel || document.documentElement.hasAttribute('data-unhooked-video-layout')) return;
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

/// Unhooked's own call screen. It lies over Instagram's call page and works that page's buttons.
struct CallScreen: View {
    let peer: CallPeer
    let page: CallPage
    let press: (String) -> Void
    let end: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                Spacer()
                AsyncImage(url: peer.picture) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Image(systemName: "person.crop.circle.fill")
                        .resizable()
                        .foregroundStyle(.gray)
                }
                .frame(width: 124, height: 124)
                .clipShape(Circle())
                Text(peer.name.isEmpty ? "Instagram call" : peer.name)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                Text(line)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                if page.canEnd {
                    // The same row of buttons as over Instagram's page: camera, microphone, speaker, end.
                    CallBar(page: page, press: press, end: end)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 6)
                } else {
                    round(icon: "phone.down.fill", back: .red, front: .white, label: "Cancel", action: end)
                        .padding(.bottom, 56)
                }
            }
        }
    }

    private var line: String {
        if !page.canEnd { return "Starting call" }
        return page.status.isEmpty ? "Instagram audio call" : page.status
    }

    private func round(icon: String, back: Color, front: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(front)
                    .frame(width: 68, height: 68)
                    .background(back, in: Circle())
                Text(label)
                    .font(.footnote)
                    .foregroundStyle(.white)
            }
        }
        .accessibilityLabel(label)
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

/// Unhooked's own screen for an incoming call.
struct IncomingCallView: View {
    let call: IncomingCall
    let decline: () -> Void
    let join: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                Spacer()
                AsyncImage(url: call.picture) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Image(systemName: "person.crop.circle.fill")
                        .resizable()
                        .foregroundStyle(.gray)
                }
                .frame(width: 112, height: 112)
                .clipShape(Circle())
                Text(call.name.isEmpty ? "Instagram call" : call.name)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                Text(call.video ? "Incoming video call" : "Incoming audio call")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                HStack(spacing: 72) {
                    round(icon: "phone.down.fill", colour: .red, label: "Decline", action: decline)
                    round(icon: call.video ? "video.fill" : "phone.fill", colour: .green, label: "Join", action: join)
                }
                .padding(.bottom, 56)
            }
        }
        .transition(.opacity)
    }

    private func round(icon: String, colour: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 68, height: 68)
                    .background(colour, in: Circle())
                Text(label)
                    .font(.footnote)
                    .foregroundStyle(.white)
            }
        }
        .accessibilityLabel(label)
    }
}

/// The small notice while a call is being set up.
struct CallStatusView: View {
    let text: String
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(text).font(.subheadline)
            Button("Cancel", action: cancel)
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
    }
}
