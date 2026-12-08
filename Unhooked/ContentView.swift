import SwiftUI
import WebKit

struct ContentView: View {
    @StateObject private var model = WebModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // The keyboard changes nothing here: it comes up over the bar, and the page ends at the keyboard.
        let showBar = model.barVisible && model.failure == nil
        // On the way into a chat the page grows to its full height while the list is still on screen,
        // hidden behind the bar, which lies over the page for that moment. The chat is then drawn at
        // its full height from the first frame, and all that happens when it appears is the bar going.
        let barOver = showBar && model.barOverPage
        let shortPage = showBar && !barOver
        // The bar sits at the bottom, behind the page. Where the bar belongs the page stops above it.
        // Elsewhere (a chat, a story) the page covers it, and it shows again the moment the page slides away.
        return ZStack(alignment: .bottom) {
            // The unseen copy of Instagram that does the calling. Two points wide, behind everything.
            if let desk = model.deskView {
                DeskHolder(webView: desk)
                    .frame(width: 2, height: 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            if model.barInstalled && model.failure == nil {
                BottomBar(bar: model.bar, color: model.topColor ?? model.pageColor,
                          messagesOnly: RuleStore.shared.active.messagesOnly,
                          go: { model.go($0) }, openSettings: { model.showSettings = true })
                    .background(Color(uiColor: model.topColor ?? model.pageColor).ignoresSafeArea(edges: .bottom))
                    .accessibilityHidden(!showBar)
                    .zIndex(barOver ? 2 : 0)
            }
            page(showBar: shortPage)
                .padding(.bottom, shortPage ? 49 : 0)
                .zIndex(1)
        }
        // The keyboard does not push this screen up. The page itself ends at the keyboard and follows it
        // (see WebContainerView), and the bar stays where it is, behind the keyboard.
        .ignoresSafeArea(.keyboard)
        // The call button itself is part of the page (see "call button" in GuardScript). Its little menu
        // opens right under it. The system's own question box was drawn in the wrong place on iOS 26 and later.
        .overlay(alignment: .topLeading) {
            if let spot = model.callMenu {
                CallMenu(spot: spot,
                         pick: { video in model.callMenu = nil; model.startCall(video: video) },
                         dismiss: { model.callMenu = nil })
            }
        }
        .animation(.easeOut(duration: 0.12), value: model.callMenu)
        // Fill the strips at the top and bottom with the page's own colour, so there are no bars.
        .background(
            // Only the strip behind the status bar is ours to paint. It takes the colour of the page's top edge.
            Color(uiColor: model.topColor ?? model.pageColor)
                .ignoresSafeArea()
        )
        // Fallback way into Settings, only shown if the gear could not go into Instagram's bottom bar.
        .overlay(alignment: .bottomTrailing) {
            if model.needsFloatingGear && (!showBar || RuleStore.shared.bareMode) {
                Button {
                    model.showSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.title3)
                        .padding(12)
                        .background(.thinMaterial, in: Circle())
                }
                .accessibilityLabel("Unhooked settings")
                .padding(.trailing, 16)
                .padding(.bottom, 72)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                Text(toast)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.horizontal, 24)
                    .padding(.bottom, 80)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.toast)
        .overlay {
            if let status = model.callStatus {
                CallStatusView(text: status) { model.calls.cancelDial() }
            }
        }
        .overlay {
            if let call = model.ringing {
                IncomingCallView(call: call,
                                 decline: { model.calls.answer(false) },
                                 join: { model.calls.answer(true) })
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.ringing)
        .overlay(alignment: .top) {
            if let notice = model.breakNotice {
                BreakNotice(text: notice) { model.breakNotice = nil }
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.breakNotice)
        .overlay {
            if model.limitReached {
                LimitView(minutes: RuleStore.shared.dailyLimit,
                          extra: RuleStore.shared.extraMinutesToday,
                          used: UsageTracker.shared.todayText,
                          messagesOnly: { model.messagesOnlyForToday() },
                          more: { model.moreTime() },
                          settings: { model.showSettings = true })
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.limitReached)
        .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { _ in
            if scenePhase == .active { model.checkLimits() }
            #if DEBUG
            if scenePhase == .active { model.watchPage() }
            #endif
        }
        .sheet(isPresented: $model.showSettings, onDismiss: {
            model.applyRulesIfEdited(); model.checkLimits()
            // Unless Settings is making way for the intro, go back to where it was opened from.
            if model.afterIntro != .settings { model.returnAfter(&model.afterSettings) }
        }) {
            SettingsView(model: model)
        }
        .fullScreenCover(isPresented: $model.showIntro, onDismiss: {
            model.applyRulesIfEdited()
            model.returnAfter(&model.afterIntro)
        }) {
            IntroView(model: model)
        }
        .sheet(isPresented: $model.showHelp) {
            HelpSheet(openSettings: {
                model.afterSettings = .help
                model.showHelp = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { model.showSettings = true }
            }, showIntro: {
                model.afterIntro = .help
                model.showHelp = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { model.showIntro = true }
            })
        }
        // The call's screen lies over everything. Put away (the arrow at its top left), it stays in
        // place unseen, so the call goes on, and a green bar at the top brings it back.
        .safeAreaInset(edge: .top, spacing: 0) {
          VStack(spacing: 0) {
            if model.popup != nil && model.callHidden {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { model.callHidden = false }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "phone.fill")
                        Text("Back to call")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .background(Color.green)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to call")
            }
            // On Instagram's login pages: the way to Help, above the page so it covers nothing.
            if model.onLoginPage && model.failure == nil {
                LoginHelpBar(background: model.topColor ?? model.pageColor) { model.showHelp = true }
                    .background(Color(uiColor: model.topColor ?? model.pageColor))
            }
            // Today's time and posts seen. Not on the login pages, where nothing has been seen yet.
            if RuleStore.shared.showUsageBar && !model.onLoginPage && model.failure == nil && !RuleStore.shared.bareMode {
                UsageBar(flashAfter: RuleStore.shared.usageFlashAfter, background: model.topColor ?? model.pageColor) { model.showSettings = true }
                    .background(Color(uiColor: model.topColor ?? model.pageColor))
            }
          }
        }
        .overlay {
            if let popup = model.popup {
                PopupWindow(model: model, webView: popup) { model.closeCallWindow() }
                    .opacity(model.callHidden ? 0 : 1)
                    .allowsHitTesting(!model.callHidden)
                    .accessibilityHidden(model.callHidden)
            }
        }
        .onAppear { if !model.onLoginPage { UsageTracker.shared.start() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                if !model.onLoginPage { UsageTracker.shared.start() }
                model.checkLimits()
            } else {
                UsageTracker.shared.stop()
            }
        }
    }

    /// The web page, with the things that sit on top of it.
    private func page(showBar: Bool) -> some View {
        ZStack(alignment: .top) {
            // Without Unhooked's bar the page goes all the way down to the screen's edge and
            // Instagram pads its own bar for the home indicator. With it, the page ends where the bar begins.
            // (All regions, not only the screen's own: with the keyboard up the bottom edge counts as
            // the keyboard's, and the page's space jumped 34 points up and back with every keyboard.)
            if model.systemSwipe {
                InstagramWebController(model: model)
                    .ignoresSafeArea(.all, edges: showBar ? [] : .bottom)
            } else {
                InstagramWebView(model: model)
                    .ignoresSafeArea(.all, edges: showBar ? [] : .bottom)
            }

            if model.isLoading {
                ProgressView(value: model.progress)
                    .progressViewStyle(.linear)
            }

            PullIndicator(state: model.pull)


            if let failure = model.failure {
                OfflineView(message: failure) {
                    model.retry()
                }
            }
        }
    }
}

/// A window Instagram opened for itself, in practice a call. It fills the screen until it closes
/// itself or is closed here. Closing it ends whatever ran in it.
///
/// Instagram's call page is made for computers. So while it can, Unhooked shows its own call screen on
/// top and works Instagram's buttons from there (see "call window" in CallDesk). Instagram's page stays
/// one tap away, and it is what shows whenever Unhooked's screen cannot do the job (a video call, or a
/// page whose buttons were not recognised).
struct PopupWindow: View {
    @ObservedObject var model: WebModel
    let webView: WKWebView
    let close: () -> Void
    /// The first seconds after the window opens, while the call is being set up.
    @State private var settingUp = true

    var body: some View {
        let page = model.callPage
        // Until Instagram's page has a call to show, Unhooked's own "Calling" screen lies over it.
        let waiting = settingUp && !page.canEnd
        // A call without pictures shows Unhooked's own screen all the way through: Instagram's page
        // for it is made for a computer and looks like a web page.
        let own = waiting || (page.canEnd && page.videos == 0)
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            PopupWebView(webView: webView)
                .ignoresSafeArea(.container, edges: .bottom)
                .accessibilityHidden(own)
            if own {
                CallScreen(peer: model.callPeer, page: page, press: { model.calls.press($0) }, end: hangUp)
            } else if page.canEnd {
                // The call is on: Instagram's page, with Unhooked's own row of buttons at the bottom.
                VStack {
                    Spacer()
                    CallBar(page: page, press: { model.calls.press($0) }, end: hangUp)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 6)
                }
            } else {
                // Instagram's page could not be read. It is shown as it is, with a way out.
                HStack {
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(10)
                            .background(.black.opacity(0.55), in: Circle())
                    }
                    .accessibilityLabel("Close")
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
            }
            // Put the call's screen away and go on using the app. The call goes on.
            HStack {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { model.callHidden = true }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(.black.opacity(0.45), in: Circle())
                }
                .accessibilityLabel("Hide call")
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
        }
        .task {
            // If the call has not come up after a while, stop covering Instagram's page.
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            settingUp = false
        }
    }

    private func hangUp() {
        model.calls.press("end")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { close() }
    }
}

struct PopupWebView: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView {
        // The page fits the screen and stays put: no rubber band that shows a white strip above it.
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        // Black all round, should the page ever be smaller than the screen.
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.underPageBackgroundColor = .black
        return webView
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

/// The small arrow that comes down from the top while the page is pulled down to reload.
/// It turns as the pull goes on and takes the accent colour at the point where letting go reloads.
struct PullIndicator: View {
    @ObservedObject var state: PullState

    var body: some View {
        let progress = state.progress
        Image(systemName: "arrow.clockwise")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(progress >= 1 ? Color.accentColor : Color.secondary)
            .rotationEffect(.degrees(Double(progress) * 270))
            .frame(width: 36, height: 36)
            .background(.regularMaterial, in: Circle())
            .shadow(color: .black.opacity(0.18), radius: 4, y: 1)
            .offset(y: -44 + 60 * progress)
            .opacity(Double(min(1, progress * 2)))
            .animation(state.live ? nil : .easeOut(duration: 0.2), value: progress)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Shown instead of a blank page when Instagram cannot be reached.
struct OfflineView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("Can't reach Instagram")
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Try again", action: retry)
                .buttonStyle(.borderedProminent)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
}
