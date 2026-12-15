import SwiftUI
import WebKit

struct ContentView: View {
    @StateObject private var model = WebModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The keyboard changes nothing here: it comes up over the bar, and the page ends at the keyboard.
        let showBar = model.barVisible && model.failure == nil
        // On the way into a chat the page grows to its full height while the list is still on screen,
        // hidden behind the bar, which lies over the page for that moment. The chat is then drawn at
        // its full height from the first frame, and all that happens when it appears is the bar going.
        let barOver = showBar && model.barOverPage
        // The Liquid Glass bar floats over the page, which then runs all the way down underneath it.
        let shortPage = showBar && !barOver && !model.glassBar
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
            if model.barInstalled && model.failure == nil, model.glassBar, #available(iOS 26.0, *) {
                GlassBottomBar(bar: model.bar, dark: isDark(model.topColor ?? model.pageColor),
                               messagesOnly: RuleStore.shared.active.messagesOnly,
                               go: { model.go($0) }, openSettings: { model.showSettings = true })
                    // No fade either way, like the normal bar that the page simply covers: going into a chat
                    // the chat takes its place at once, and on the way back the bar is already in the
                    // picture of the page that slides in (see currentPicture in SwipeBack), so the real
                    // one takes over from it without a change.
                    .opacity(showBar ? 1 : 0)
                    .allowsHitTesting(showBar)
                    .accessibilityHidden(!showBar)
                    .zIndex(2)
            } else if model.barInstalled && model.failure == nil {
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
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: model.callMenu)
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
                CallInvitation(peer: model.callPeer, status: status, cancel: model.calls.cancelDial)
            }
        }
        .overlay {
            if let call = model.ringing {
                CallInvitation(peer: CallPeer(name: call.name, picture: call.picture),
                               status: call.video ? "Incoming video call" : "Incoming audio call",
                               video: call.video, cancel: { model.calls.answer(false) },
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
        // The scroll reminder and the "done for now" screen. Never over a call.
        .overlay {
            if model.ringing == nil, model.popup == nil {
                if let posts = model.postReminder {
                    PostReminderView(posts: posts, used: UsageTracker.shared.todayText,
                                     done: { model.doneScrolling() },
                                     more: { model.keepScrolling() },
                                     settings: { model.postReminder = nil; model.showSettings = true })
                        .transition(.opacity)
                } else if model.doneForNow {
                    DoneForNowView(back: { model.doneForNow = false })
                        .transition(.opacity)
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.postReminder)
        .animation(.easeInOut(duration: 0.25), value: model.doneForNow)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            model.swipeBack?.reduceMemoryUse()
        }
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
        // Reserve space above the page so the return control never covers a navigation button.
        .safeAreaInset(edge: .top, spacing: 0) {
          VStack(spacing: 0) {
            if model.popup != nil && model.callHidden {
                Button { model.callHidden = false } label: {
                    HStack(spacing: 10) {
                        Image(systemName: model.callPage.remoteVideo ? "video.fill" : "phone.fill")
                        Text(model.callPeer.displayName).lineLimit(1)
                        CallTime(page: model.callPage).layoutPriority(1)
                        if model.callPage.mic == false { Image(systemName: "mic.slash.fill") }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .frame(height: 44)
                    .foregroundStyle(.white)
                    .background(Color(red: 0.02, green: 0.42, blue: 0.28))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to call")
                .accessibilityValue(model.callPeer.displayName)
                .transition(.opacity)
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
                    .id(ObjectIdentifier(popup))
                    .scaleEffect(model.callHidden && !reduceMotion ? 0.18 : 1, anchor: .top)
                    .opacity(model.callHidden ? 0 : 1)
                    .allowsHitTesting(!model.callHidden)
                    .accessibilityHidden(model.callHidden)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.32), value: model.callHidden)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.popup != nil)
        .onAppear { if !model.onLoginPage { UsageTracker.shared.start() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                if !model.onLoginPage { UsageTracker.shared.start() }
                model.checkLimits()
            } else {
                UsageTracker.shared.stop()
                // Left Unhooked after "I'm done for now": next time it opens as usual.
                if phase == .background { model.doneForNow = false }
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
            InstagramWebView(model: model)
                .ignoresSafeArea(.all, edges: showBar ? [] : .bottom)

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

private func isDark(_ color: UIColor) -> Bool {
    var white: CGFloat = 0
    color.getWhite(&white, alpha: nil)
    return white < 0.5
}

/// Keep the same web view mounted through every state, including minimisation.
struct PopupWindow: View {
    @ObservedObject var model: WebModel
    let webView: WKWebView
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var page: CallPage { model.callPage }
    private enum Problem { case missingControls, ambiguousPlayers }
    private var problem: Problem? {
        if !page.canEnd { return .missingControls }
        return page.videos > 0 && !page.videoLayout ? .ambiguousPlayers : nil
    }
    private var waiting: Bool { page.connectedAt == nil && !page.videoLayout }

    var body: some View {
        let fallback = model.showCallPage && problem != nil
        ZStack {
            CallBackdrop()
            if !page.remoteVideo && !fallback {
                VStack(spacing: 54) {
                    CallPortrait(peer: model.callPeer, ringing: page.connectedAt == nil)
                    if waiting {
                        VStack(spacing: 10) {
                            Text(model.callPeer.displayName).font(.title.weight(.semibold))
                                .lineLimit(2).multilineTextAlignment(.center)
                            CallTime(page: page).foregroundStyle(.white.opacity(0.8))
                                .accessibilityIdentifier("call-phase")
                        }
                        .padding(.horizontal, 24)
                    } else if page.videoLayout && page.connectedAt != nil {
                        Label("No remote video", systemImage: "video.slash")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.8))
                    }
                }
                .offset(y: -24)
            }
            PopupWebView(webView: webView, interactive: fallback && !model.callHidden)
                .ignoresSafeArea(.container, edges: fallback ? [] : .all)
                .background(fallback ? Color.white : Color.clear)
                .padding(.top, fallback ? 60 : 0)
                .opacity(page.videoLayout || fallback ? 1 : 0)
                .transaction { if !page.videoLayout { $0.animation = nil } }
                .allowsHitTesting(fallback)
                .accessibilityHidden(!fallback)
            if page.remoteVideo && !fallback {
                LinearGradient(stops: [.init(color: .black.opacity(0.65), location: 0),
                                       .init(color: .clear, location: 0.23),
                                       .init(color: .clear, location: 0.73),
                                       .init(color: .black.opacity(0.55), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea().allowsHitTesting(false)
            }
            VStack {
                header(fallback)
                // The page's own toast lies under this screen, so a notice during the call shows here.
                if let toast = model.toast, model.popup === webView {
                    Text(toast).font(.subheadline)
                        .padding(12).background(.black.opacity(0.8), in: Capsule())
                }
                Spacer()
                if !fallback {
                    CallBar(page: page, press: model.calls.press, end: hangUp)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 12)
                }
            }
            CallPreviewDragTarget(active: page.selfPreview, calls: model.calls)
        }
        .foregroundStyle(.white)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: page.remoteVideo)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: waiting)
        .task(id: problem) {
            model.showCallPage = false
            guard problem != nil else { return }
            do {
                try await Task.sleep(for: .seconds(problem == .missingControls ? 8 : 2))
                model.showCallPage = true
            } catch { return }
        }
    }

    private func header(_ fallback: Bool) -> some View {
        HStack(spacing: 6) {
            tool("chevron.down", "Hide call") { model.callHidden = true }
            if !waiting || fallback {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.callPeer.displayName)
                        .font(.headline).lineLimit(1)
                        .accessibilityIdentifier(page.videoLayout ? "call-video-header" : "call-header")
                    if fallback {
                        Text("Instagram controls").font(.caption)
                    } else {
                        CallTime(page: page).font(.subheadline).foregroundStyle(.white.opacity(0.84))
                    }
                }
                .shadow(radius: 3)
            }
            Spacer(minLength: 0)
            if fallback {
                tool("xmark", "Close", close)
            } else {
                if page.remoteVideo {
                    tool(page.fitVideo ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left",
                         page.fitVideo ? "Fill video" : "Fit video") { model.calls.press("fit") }
                }
                if page.selfPreview || (page.canFlipCamera && page.video != false) {
                    tool("arrow.triangle.2.circlepath.camera", "Switch camera") { model.calls.press("flip") }
                        .accessibilityValue(page.rearCamera ? "Rear camera" : "Front camera")
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }

    private func tool(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44).background(.black.opacity(0.32), in: Circle())
        }
        .accessibilityLabel(label)
    }

    private func hangUp() {
        model.calls.press("end")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            if model.popup === webView { close() }
        }
    }
}

/// SwiftUI owns position and safe areas. WebKit only paints the original player at that point.
private struct CallPreviewDragTarget: View {
    let active: Bool
    let calls: CallDesk
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var left = false
    @State private var top = false
    @State private var translation = CGSize.zero

    var body: some View {
        if active {
            GeometryReader { stage in
                let size = stage.size
                let center = position(size)
                Rectangle().fill(.clear)
                    .frame(width: 94, height: 132)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(coordinateSpace: .global)
                        .onChanged { drag in
                            translation = drag.translation
                            move(stage, snap: false)
                        }
                        .onEnded { _ in
                            let point = position(size)
                            left = point.x < size.width / 2
                            top = point.y < size.height / 2
                            translation = .zero
                            move(stage, snap: true)
                        })
                    .gesture(TapGesture(count: 2).onEnded { calls.press("flip") }
                        .exclusively(before: TapGesture().onEnded { next(stage) }))
                    .accessibilityElement()
                    .accessibilityLabel("Move self preview")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(.default) { next(stage) }
                    .accessibilityAction(named: "Switch camera") { calls.press("flip") }
                    .position(center)
                    .onChange(of: stage.frame(in: .global), initial: true) { _, _ in move(stage, snap: false) }
            }
        }
    }

    private func position(_ size: CGSize) -> CGPoint {
        let x = left ? 61 : size.width - 61
        let y = top ? 132 : size.height - 174
        return CGPoint(x: max(61, min(size.width - 61, x + translation.width)),
                       y: max(132, min(size.height - 174, y + translation.height)))
    }

    private func next(_ stage: GeometryProxy) {
        if left { top.toggle() }
        left.toggle()
        move(stage, snap: true)
    }

    private func move(_ stage: GeometryProxy, snap: Bool) {
        let center = position(stage.size)
        calls.movePreview(x: stage.safeAreaInsets.leading + center.x - 47,
                          y: stage.safeAreaInsets.top + center.y - 66, snap: snap && !reduceMotion)
    }
}

struct PopupWebView: UIViewRepresentable {
    let webView: WKWebView
    let interactive: Bool
    func makeUIView(context: Context) -> WKWebView {
        // The page fits the screen and stays put: no rubber band that shows a white strip above it.
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        // Let the native portrait show through when only the self camera is live.
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.underPageBackgroundColor = .clear
        return webView
    }
    func updateUIView(_ view: WKWebView, context: Context) {
        view.accessibilityElementsHidden = !interactive
        view.isUserInteractionEnabled = interactive
    }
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
                .accessibilityHidden(true)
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
