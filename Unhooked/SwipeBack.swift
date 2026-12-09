import UIKit
import WebKit

/// Holds the web view, plus a picture of the previous page that sits underneath it during a swipe back.
final class WebContainerView: UIView {
    let webView: WKWebView
    /// Carries the picture of the previous page.
    let underlay = UIView()
    let shade = UIView()
    /// Fills the room behind the keyboard, below the page, with the page's colour. The keyboard is a
    /// little see-through, and without this the bottom bar would shimmer through it in a chat.
    let filler = UIView()
    // MARK: The keyboard
    //
    // Normally the web view changes height once, then follows interactive
    // movement via the keyboard guide. The Debug live list stays full height.
    // ignoreKeyboard prevents WebKit from applying a second inset.

    private var toBottom: NSLayoutConstraint!
    private var toHeight: NSLayoutConstraint!
    /// Sits on the top edge of the system's keyboard guide. It is there so that this view is laid out
    /// anew whenever the guide moves.
    private let guideMark = UIView()
    /// A keyboard is up (or under a finger), and the page's height is the guide's.
    private var tracksGuide = false
    /// Pins the outer scroll offset during a single keyboard resize.
    private var paceLink: CADisplayLink?
    private var paceRound = 0
    /// Lies over the page below its top part while the messages glide (see `glide`).
    private var curtain: UIView?
    /// Where the page as a whole stood when a glide began. It is kept there while the glide lasts.
    private var pinned = CGPoint.zero

    /// What the page said about the box being typed in, at the moment it was tapped (see "typing" in
    /// GuardScript): where the list of messages begins, where the strip with the box ends, how tall
    /// the page was, and whether the list stood at its end.
    struct Typing {
        let listTop: CGFloat
        let stripBottom: CGFloat
        let pageHeight: CGFloat
        let atEnd: Bool
        let at: Date
        /// How long the list is and how tall the strip: changes when the chat does (the page says so).
        var sig = ""
        /// The list is filled from the bottom up: it keeps its distance to its end when the page
        /// gets shorter or taller, so its messages move with the box wherever it is scrolled to.
        var upside = false
        var live = false
        /// How far the page lifts the box above the iPhone's home bar while the keyboard is down. It
        /// goes while typing, so the box ends just above the keyboard as in Instagram's app.
        var lift: CGFloat = 0
    }
    var typing: Typing?

    /// The chat as it stood before the keyboard came up: a picture, shown again above the messages
    /// while they glide back down, so that the older ones are there at once and not a moment later.
    /// Only right while the chat has not changed since (`sig`).
    private struct Kept {
        let picture: UIView
        let sig: String
        let listTop: CGFloat
        let height: CGFloat
        let at: Date
    }
    private var kept: Kept?

    func discardKeyboardPicture() { kept = nil }
    #if DEBUG
    private var usedKept = false
    #endif
    /// Live messages: the page keeps its full height and moves its own list and message box.
    private var liveKeyboard = false
    /// How far the page moved its list and box up for the keyboard (0: not moved).
    private var liveInset: CGFloat = 0
    /// The app itself is sliding the whole page with the keyboard (see `liveSlide`).
    private var liveSliding = false
    /// Under the page while it slides: the room it leaves at the bottom shows the page's colour, not
    /// the bottom bar behind this view (seen in a recording when the keyboard was a moment late).
    private let floor = UIView()

    /// The page lost hold of the list it was moving: back to a page that ends at the keyboard.
    func liveListLost() {
        guard liveKeyboard else { return }
        liveKeyboard = false
        liveInset = 0
        typing = nil
        followKeyboard(true)
    }

    /// How tall the page may be with the keyboard where the guide says it is.
    private var guideHeight: CGFloat {
        min(bounds.height, max(1, keyboardLayoutGuide.layoutFrame.minY))
    }

    /// A keyboard that is simply there (`true`) or simply gone. One that is on its way goes through `keyboardMoves`.
    func followKeyboard(_ follow: Bool) {
        if !follow && liveKeyboard {
            liveKeyboard = false
            liveInset = 0
            webView.evaluateJavaScript("window.__unhookedLiveKeyboard?.(0, 0)")
        }
        paceRound += 1
        dropCurtain()
        arrive(up: follow)
    }

    /// The keyboard has stopped moving. Should the page not be where the keyboard is, it is put there.
    func keyboardRests() {
        guard tracksGuide, paceLink == nil, curtain == nil else { return }
        UIView.performWithoutAnimation {
            toHeight.constant = guideHeight
            layoutIfNeeded()
        }
    }

    /// The keyboard is coming up or going down by itself (not under a finger). `inset` is how much of
    /// this view it covers once it has arrived, `duration` and `curve` are the keyboard's own.
    ///
    /// The web view cannot be made to move like an app's own screen: when its size changes, the page
    /// lays itself out anew a few frames later, never in step.
    ///
    /// In a chat that stands at its newest message (`glide`): the page is given its final height at
    /// once, and a picture of how it looked lies over it from the top of the list down. The picture
    /// slides with the keyboard, in the keyboard's own animation and so exactly in step: the messages
    /// and the box ride on the keyboard, the top of the page stays where it is. When the keyboard has
    /// arrived the picture comes off, and the page underneath looks the same.
    ///
    /// Other layouts resize once without animating the web content.
    func keyboardMoves(to inset: CGFloat, duration: TimeInterval, curve: UInt) {
        #if DEBUG
        let started = CACurrentMediaTime()
        #endif
        let from = webView.frame.height
        let to = max(1, bounds.height - inset)
        paceRound += 1
        let round = paceRound
        stopPace()
        dropCurtain()
        // Live messages, moved by the app: the real page slides with the keyboard at the screen's own
        // rate (120 a second on a ProMotion iPhone) and from the keyboard's first frame. Measured on
        // W's phone (9 Dec): the page's own animation ran at 53 to 63 a second and started up to 65 ms late.
        if let listTop = typing?.listTop, listTop >= 0, webView.transform.isIdentity, duration > 0.05, window != nil,
           (inset > 100 && typing?.live == true && !liveKeyboard) || (inset == 0 && liveKeyboard && liveInset > 0) {
            liveSlide(to: inset, listTop: listTop, lift: min(typing?.lift ?? 0, inset), duration: duration, curve: curve, round: round)
            #if DEBUG
            PerfLog.write(String(format: "live %@ by the app, %.0f pt, keyboard %.0f ms", inset > 0 ? "up" : "down",
                                 inset > 0 ? inset : liveInset, duration * 1000))
            #endif
            return
        }
        // Live messages, moved by the page itself (the page is being swiped, or nothing said where the list is).
        if liveKeyboard || (inset > 100 && typing?.live == true && webView.transform.isIdentity) {
            liveKeyboard = inset > 0
            liveInset = inset
            kept = nil
            arrive(up: false)
            let script = "window.__unhookedLiveKeyboard?.(\(Int(inset.rounded())), \(Int(duration * 1000)))"
            webView.evaluateJavaScript(script) { [weak self] value, _ in
                guard let self, self.paceRound == round else { return }
                // "moved": movement only. "clipped": the list's top is cut off inside the animation.
                if let way = value as? String {
                    #if DEBUG
                    DebugLog.write("keyboard live inset=\(Int(inset)) \(way)")
                    PerfLog.write(String(format: "live %@ %@, keyboard %.0f ms, page answered after %.0f ms",
                                         inset > 0 ? "up" : "down", way, duration * 1000, (CACurrentMediaTime() - started) * 1000))
                    #endif
                } else if inset > 0 {
                    self.liveKeyboard = false
                    self.liveInset = 0
                    self.arrive(up: true)
                    #if DEBUG
                    DebugLog.write("keyboard live fallback")
                    #endif
                }
            }
            return
        }
        guard duration > 0.05, abs(from - to) > 1, window != nil else {
            arrive(up: inset > 0)
            return
        }
        let options = UIView.AnimationOptions(rawValue: curve << 16)
        // The messages glide with the keyboard under a picture where that fits (a chat). Elsewhere
        // the page takes its final height in one step. (Making the page smaller frame by frame was
        // tried and is always slow for Instagram's page.)
        let why = typing.map { whyNoGlide($0, from: from, to: to) ?? "" } ?? "the page said nothing about the box"
        if why.isEmpty, let typing, let picture = webView.snapshotView(afterScreenUpdates: false) {
            glide(picture, listTop: typing.listTop, from: from, to: to, up: inset > 0, duration: duration, options: options, round: round)
            #if DEBUG
            let full = max(from, to)
            let odd = abs(typing.pageHeight - full) >= 2 ? String(format: ", page was %.0f at the tap, is %.0f", typing.pageHeight, full) : ""
            perfBegan(started, "glide", odd + (usedKept ? ", kept picture" : ""), inset: inset, duration: duration)
            #endif
            return
        }
        #if DEBUG
        perfBegan(started, "once", ", no glide: " + why, inset: inset, duration: duration)
        #endif
        once(to: to, up: inset > 0, duration: duration, round: round)
    }

    /// Is this the case the picture is right for? The box sits at the bottom of the page with a list
    /// above it, and the list stands at its end, so that the newest messages stay just above the box.
    /// Coming up, what the page said must be fresh (the box was just tapped) and the page script sees
    /// to it that the list stands at its end again afterwards. Going down, the list is asked directly.
    /// Live messages, moved by the app. The page keeps its full height. The whole web view slides with
    /// the keyboard, in the keyboard's own animation, while a still picture of the chat's header lies
    /// over the top (the messages slide in under it, as they do in the page's own way). At rest the page
    /// itself holds the list and the box up (`__unhookedLiveKeyboard` with no animation), so the web
    /// view can stand in its place again. Every change between the two is made under a still picture
    /// of the page, so it never shows.
    ///   Up: slide the page up, then at rest hand the shift over to the page.
    ///   Down: take the shift back from the page under a picture, slide page and picture down together,
    ///   and drop the picture once the page has drawn itself in its new state.
    private func liveSlide(to inset: CGFloat, listTop: CGFloat, lift: CGFloat, duration: TimeInterval, curve: UInt, round: Int) {
        let up = inset > 0
        // The box rides `lift` above the bottom while the keyboard is down, and the page drops that
        // room when it takes over the shift: so the slide itself is that much shorter.
        let shift = max(0, (up ? inset : liveInset) - lift)
        guard let headerPicture = webView.snapshotView(afterScreenUpdates: false) else {
            liveKeyboard = up; liveInset = inset; arrive(up: up)
            return
        }
        let still = up ? nil : webView.snapshotView(afterScreenUpdates: false)
        let cover = UIView(frame: bounds)
        let header = UIView(frame: CGRect(x: 0, y: 0, width: bounds.width, height: listTop))
        UIView.performWithoutAnimation {
            kept = nil
            arrive(up: false)
            cover.isUserInteractionEnabled = false
            cover.clipsToBounds = true
            header.clipsToBounds = true
            header.addSubview(headerPicture)
            if let still { cover.addSubview(still) }
            cover.addSubview(header)
            insertSubview(cover, aboveSubview: webView)
            floor.isUserInteractionEnabled = false
            floor.backgroundColor = webView.underPageBackgroundColor ?? .systemBackground
            floor.frame = CGRect(x: 0, y: bounds.height - shift, width: bounds.width, height: shift)
            insertSubview(floor, belowSubview: webView)
            curtain = cover
            liveSliding = true
            if !up { webView.transform = CGAffineTransform(translationX: 0, y: -shift) }
        }
        // Down: the page lets go of its shift now. The still picture hides it until the page has drawn.
        var stillGone = still == nil
        func dropStill() {
            guard !stillGone else { return }
            stillGone = true
            still?.removeFromSuperview()
        }
        if !up {
            liveKeyboard = false
            liveInset = 0
            settlePage(inset: 0) { _ in dropStill() }
        }
        UIView.animate(withDuration: duration, delay: 0, options: UIView.AnimationOptions(rawValue: curve << 16)) {
            self.webView.transform = up ? CGAffineTransform(translationX: 0, y: -shift) : .identity
            still?.transform = CGAffineTransform(translationX: 0, y: shift)
        } completion: { _ in
            guard self.paceRound == round, self.curtain === cover else { return }
            if !up {
                dropStill()
                self.endLiveSlide()
                return
            }
            // At rest: the page takes over the shift, under a still picture of how it looks right now.
            guard let held = self.webView.snapshotView(afterScreenUpdates: false) else {
                self.endLiveSlide(); self.liveKeyboard = false; self.arrive(up: true)
                return
            }
            UIView.performWithoutAnimation {
                held.frame.origin.y = -shift
                cover.insertSubview(held, belowSubview: header)
                self.webView.transform = .identity
            }
            // Counted as the page's from the moment it is asked, not when it answers: a keyboard that
            // goes again in between (open and swipe away quickly) must find the shift to take back.
            // Otherwise the page was left holding the list up with no keyboard (W's phone, 9 Dec).
            self.liveKeyboard = true
            self.liveInset = inset
            self.settlePage(inset: inset) { took in
                if !took, self.liveInset == inset, self.liveKeyboard {
                    self.liveKeyboard = false
                    self.liveInset = 0
                }
                guard self.paceRound == round, self.curtain === cover else { return }
                if took {
                    self.endLiveSlide()
                } else {
                    // The page could not take it over: it ends at the keyboard instead.
                    self.liveKeyboard = false
                    self.liveInset = 0
                    self.arrive(up: true)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        if self.curtain === cover { self.endLiveSlide() }
                    }
                }
            }
        }
    }

    /// The page holds its list and box `inset` up (0: in their own place), at once, and answers once
    /// it has drawn itself so (three frames later), with whether it could.
    private func settlePage(inset: CGFloat, done: @escaping (Bool) -> Void) {
        let script = """
        const took = window.__unhookedLiveKeyboard ? window.__unhookedLiveKeyboard(\(Int(inset.rounded())), 0) : false;
        await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(() => requestAnimationFrame(r))));
        return took || '';
        """
        webView.callAsyncJavaScript(script, arguments: [:], in: nil, in: .page) { result in
            // "moved" or "clipped": how the page holds the list (see __unhookedLiveKeyboard). Empty: it could not.
            var way = ""
            if case .success(let value) = result { way = value as? String ?? "" }
            #if DEBUG
            DebugLog.write("keyboard live inset=\(Int(inset)) \(way.isEmpty ? "not taken" : way), slid by the app")
            #endif
            done(!way.isEmpty)
        }
    }

    private func endLiveSlide() {
        liveSliding = false
        webView.layer.removeAllAnimations()
        webView.transform = .identity
        floor.removeFromSuperview()
        curtain?.removeFromSuperview()
        curtain = nil
    }

    /// In one step: the page takes its final height now, not animated, and is held where it stands
    /// while the keyboard moves, exactly as under the picture of a glide. (Changed inside the
    /// keyboard's own animation and left to itself, the whole page is slid down and rides back up.)
    private func once(to: CGFloat, up: Bool, duration: TimeInterval, round: Int) {
        hold(height: to)
        pinned = webView.scrollView.contentOffset
        let link = CADisplayLink(target: self, selector: #selector(pinStep))
        link.add(to: .main, forMode: .common)
        paceLink = link
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            guard self.paceRound == round else { return }
            self.pinStep()
            self.arrive(up: up)
        }
    }

    /// nil when it is, and otherwise what stands in the way (for the log).
    private func whyNoGlide(_ typing: Typing, from: CGFloat, to: CGFloat) -> String? {
        // (The page's height at the tap may differ from now: a bar came or went, or the box was tapped
        // again with the keyboard up. The list still begins where it began, and that is all that is used.)
        if typing.listTop < 0 { return "no list found above the box" }
        if typing.listTop >= min(from, to) * 0.6 { return "list begins too low" }
        if typing.stripBottom <= typing.pageHeight - 70 { return "box is not at the bottom" }
        if abs(from - to) <= 100 { return "small move" }
        if !webView.transform.isIdentity { return "page is being swiped" }
        if to < from {
            if !typing.atEnd && !typing.upside { return "list not at its end" }
            if Date().timeIntervalSince(typing.at) >= 1.5 { return "box was tapped a while ago" }
            return nil
        }
        return typing.upside || listStandsAtEnd(top: typing.listTop) ? nil : "list not at its end"
    }

    /// The list of messages scrolls by itself, inside the page. Is it at its end?
    private func listStandsAtEnd(top: CGFloat) -> Bool {
        var list: UIScrollView?
        func visit(_ view: UIView, depth: Int) {
            guard depth < 14, list == nil else { return }
            for inner in view.subviews {
                if let scroller = inner as? UIScrollView, scroller !== webView.scrollView,
                   scroller.bounds.width >= bounds.width * 0.8, scroller.bounds.height > 80,
                   let place = scroller.superview?.convert(scroller.frame, to: webView), abs(place.minY - top) < 3 {
                    list = scroller
                    return
                }
                visit(inner, depth: depth + 1)
            }
        }
        visit(webView.scrollView, depth: 0)
        guard let list else { return false }
        return list.contentOffset.y + list.bounds.height >= list.contentSize.height - 4
    }

    private func glide(_ picture: UIView, listTop: CGFloat, from: CGFloat, to: CGFloat, up: Bool,
                       duration: TimeInterval, options: UIView.AnimationOptions, round: Int) {
        let color = webView.underPageBackgroundColor ?? .systemBackground
        let curtain = UIView(frame: CGRect(x: 0, y: listTop, width: bounds.width, height: max(0, bounds.height - listTop)))
        // Going down, older messages come into sight at the top of the list. They are the page's own,
        // underneath, and it needs a few frames to lay itself out. Until then a veil in the page's colour.
        let veil = UIView(frame: curtain.bounds)
        // Better than a veil: the picture from when the keyboard came up has those older messages in
        // it already. It is used if the chat is as it was then.
        var before: UIView?
        if !up, let kept, !kept.sig.isEmpty, kept.sig == typing?.sig, abs(kept.height - to) < 1,
           abs(kept.listTop - listTop) < 1, abs(kept.picture.bounds.width - bounds.width) < 1,
           Date().timeIntervalSince(kept.at) < 600 {
            before = kept.picture
        }
        kept = nil
        #if DEBUG
        usedKept = before != nil
        #endif
        let sig = typing?.sig ?? ""
        // The picture from the top of the list down, cut off above it: this is what slides.
        let sheet = UIView(frame: CGRect(x: 0, y: 0, width: bounds.width, height: max(0, picture.bounds.height - listTop)))
        // All of this at once and not animated: the keyboard's notice arrives inside the keyboard's
        // own animation, and anything changed there would be animated along from where it was.
        UIView.performWithoutAnimation {
            curtain.clipsToBounds = true
            curtain.isUserInteractionEnabled = false
            // Coming up, the picture leaves room below it for the keyboard. The page's colour shows there.
            curtain.backgroundColor = up ? color : .clear
            veil.backgroundColor = color
            veil.isHidden = up || before != nil
            sheet.clipsToBounds = true
            picture.frame.origin = CGPoint(x: 0, y: -listTop)
            sheet.addSubview(picture)
            curtain.addSubview(veil)
            if let before {
                before.alpha = 1
                // It starts as far up as the page is short, and comes down with the rest: one list.
                before.frame.origin = CGPoint(x: 0, y: -listTop - (to - from))
                curtain.addSubview(before)
            }
            curtain.addSubview(sheet)
            curtain.transform = webView.transform
            insertSubview(curtain, aboveSubview: webView)
            self.curtain = curtain
            hold(height: to)
        }
        #if DEBUG
        DebugLog.write("keyboard: messages glide \(up ? "up" : "down") \(Int(abs(from - to))) under a picture, list begins at \(Int(listTop))")
        #endif
        // The page as a whole must not move meanwhile. (A web view that suddenly ends above the box
        // being typed in slides the page up to bring the box back, before the page has laid itself out.)
        pinned = webView.scrollView.contentOffset
        let link = CADisplayLink(target: self, selector: #selector(pinStep))
        link.add(to: .main, forMode: .common)
        paceLink = link
        let older = before
        UIView.animate(withDuration: duration, delay: 0, options: options) {
            sheet.frame.origin.y = to - from
            older?.frame.origin.y = -listTop
        } completion: { _ in
            guard self.paceRound == round else { return }
            self.pinStep()
            self.arrive(up: up)
            // Faded, not lifted: should the page underneath differ after all, it shows less.
            UIView.animate(withDuration: 0.1) {
                curtain.alpha = 0
            } completion: { _ in
                curtain.removeFromSuperview()
                if self.curtain === curtain { self.curtain = nil }
                if up, !sig.isEmpty, self.paceRound == round {
                    picture.removeFromSuperview()
                    self.kept = Kept(picture: picture, sig: sig, listTop: listTop, height: from, at: Date())
                }
            }
        }
        if !up {
            UIView.animate(withDuration: 0.12, delay: 0.1, options: []) { veil.alpha = 0 }
        }
    }

    #if DEBUG
    // For keyboard-perf.log (see PerfLog). Debug builds only write it.
    private var perfPath = ""
    private var perfText = ""
    private var perfStart = 0.0
    private var perfLast = 0.0
    private var perfFrames = 0
    private var perfWorst = 0.0
    private var perfSlow = 0

    private func perfBegan(_ started: CFTimeInterval, _ path: String, _ note: String, inset: CGFloat, duration: TimeInterval) {
        let now = CACurrentMediaTime()
        perfPath = path
        perfText = String(format: "%@ %@, page %.0f, keyboard %.0f ms, set up in %.1f ms",
                          inset > 0 ? "up" : "down", path, webView.frame.height, duration * 1000, (now - started) * 1000)
            + note
        perfStart = now
        perfLast = 0
        perfFrames = 0
        perfWorst = 0
        perfSlow = 0
    }

    private func perfFrame() {
        let now = CACurrentMediaTime()
        if perfLast > 0 {
            let gap = (now - perfLast) * 1000
            perfWorst = max(perfWorst, gap)
            if gap > 25 { perfSlow += 1 }
        }
        perfLast = now
        perfFrames += 1
    }

    private func perfEnded() {
        guard !perfPath.isEmpty else { return }
        perfPath = ""
        PerfLog.write(String(format: "%@ | %d frames in %.0f ms, longest wait %.0f ms, %d waits over 25 ms",
                             perfText, perfFrames, (CACurrentMediaTime() - perfStart) * 1000, perfWorst, perfSlow))
    }
    #endif

    @objc private func pinStep() {
        #if DEBUG
        perfFrame()
        #endif
        let scroll = webView.scrollView
        guard scroll.contentOffset != pinned else { return }
        for key in scroll.layer.animationKeys() ?? [] where key.hasPrefix("bounds") { scroll.layer.removeAnimation(forKey: key) }
        scroll.setContentOffset(pinned, animated: false)
    }

    private func stopPace() {
        paceLink?.invalidate()
        paceLink = nil
    }

    /// The app's own swipe back slides the page sideways, with everything that belongs to it.
    func slide(to x: CGFloat) {
        if liveSliding { endLiveSlide() }
        let transform = CGAffineTransform(translationX: x, y: 0)
        webView.transform = transform
        filler.transform = transform
        curtain?.transform = transform
    }

    /// Takes the picture off the page at once (the keyboard changes its mind).
    func dropCurtain() {
        if liveSliding {
            // Cut off half way: the page is put back in its own place.
            endLiveSlide()
            return
        }
        guard let curtain else { return }
        curtain.subviews.forEach { $0.layer.removeAllAnimations() }
        curtain.layer.removeAllAnimations()
        curtain.removeFromSuperview()
        self.curtain = nil
    }

    /// The page gets exactly this height, now, in one step.
    private func hold(height: CGFloat) {
        UIView.performWithoutAnimation {
            tracksGuide = false
            toBottom.isActive = false
            toHeight.constant = height
            toHeight.isActive = true
            layoutIfNeeded()
        }
    }

    /// The keyboard has arrived. Up: from here on the page's height is the keyboard guide's, so that a
    /// finger dragging the keyboard down takes the page along. Gone: the page ends where this view ends.
    private func arrive(up: Bool) {
        #if DEBUG
        perfEnded()
        #endif
        stopPace()
        UIView.performWithoutAnimation {
            if up {
                toBottom.isActive = false
                toHeight.constant = guideHeight
                toHeight.isActive = true
            } else {
                toHeight.isActive = false
                toBottom.isActive = true
            }
            tracksGuide = up
            layoutIfNeeded()
        }
    }

    init(webView: WKWebView) {
        self.webView = webView
        super.init(frame: .zero)
        clipsToBounds = true
        for view in [underlay, shade] as [UIView] {
            view.frame = bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(view)
        }
        webView.translatesAutoresizingMaskIntoConstraints = false
        filler.translatesAutoresizingMaskIntoConstraints = false
        filler.isUserInteractionEnabled = false
        guideMark.translatesAutoresizingMaskIntoConstraints = false
        guideMark.isUserInteractionEnabled = false
        guideMark.isHidden = true
        addSubview(guideMark)
        addSubview(filler)
        addSubview(webView)
        keyboardLayoutGuide.usesBottomSafeArea = false
        toBottom = webView.bottomAnchor.constraint(equalTo: bottomAnchor)
        toHeight = webView.heightAnchor.constraint(equalToConstant: 1)
        // While `toHeight` holds the page it may for a moment be taller than this view (the view itself
        // changing size at the same time). These then give way without complaint.
        let within = webView.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor)
        within.priority = UILayoutPriority(998)
        let fillerTop = filler.topAnchor.constraint(equalTo: webView.bottomAnchor)
        fillerTop.priority = UILayoutPriority(998)
        let markTop = guideMark.topAnchor.constraint(equalTo: keyboardLayoutGuide.topAnchor)
        markTop.priority = UILayoutPriority(998)
        NSLayoutConstraint.activate([
            toBottom,
            within,
            fillerTop,
            markTop,
            guideMark.leadingAnchor.constraint(equalTo: leadingAnchor),
            guideMark.widthAnchor.constraint(equalToConstant: 1),
            guideMark.heightAnchor.constraint(equalToConstant: 1),
            filler.leadingAnchor.constraint(equalTo: webView.leadingAnchor),
            filler.trailingAnchor.constraint(equalTo: webView.trailingAnchor),
            filler.bottomAnchor.constraint(equalTo: bottomAnchor),
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        underlay.isUserInteractionEnabled = false
        underlay.clipsToBounds = true
        underlay.isHidden = true
        shade.isUserInteractionEnabled = false
        shade.backgroundColor = .black
        shade.alpha = 0
        shade.isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        // The keyboard is up or under a finger: the page ends where the keyboard guide says. Not while
        // the keyboard moves by itself (`keyboardMoves` is in charge then), and not inside an animation:
        // the guide jumps to where the keyboard is going before the keyboard's notice arrives, and the
        // page must still be where it was when that notice is dealt with.
        if tracksGuide, paceLink == nil, curtain == nil, UIView.inheritedAnimationDuration == 0 {
            let height = guideHeight
            if abs(toHeight.constant - height) > 0.25 { toHeight.constant = height }
        }
        super.layoutSubviews()
        filler.backgroundColor = webView.underPageBackgroundColor ?? .systemBackground
    }

    /// `withBar`: the page was pictured with the bottom bar showing under it.
    func showPicture(_ picture: UIView?, withBar: Bool = false) {
        underlay.subviews.forEach { $0.removeFromSuperview() }
        // Back to its own place first. A swipe that was called off leaves this layer shifted to the
        // left (where it waits at the start of a swipe), and a frame set on a shifted view lands in the
        // wrong spot: the next swipe then showed the previous page a fifth of the screen too far right.
        underlay.transform = .identity
        // A page pictured with the bottom bar showing is shorter than the screen. Its picture layer is
        // only as tall as the picture, and what lies below it stays see-through, so the bar (which sits
        // behind this view) shows there during a swipe back. A picture that is short for another
        // reason (it was taken with the keyboard up) gets the page's colour below it instead.
        underlay.frame = bounds
        underlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        guard let picture else { return }
        if withBar, picture.bounds.height < bounds.height - 1 {
            underlay.frame = CGRect(x: 0, y: 0, width: bounds.width, height: picture.bounds.height)
            underlay.autoresizingMask = [.flexibleWidth]
        }
        // Kept at the size it was taken at, from the top. The page is a little shorter while the
        // bottom bar shows, and a picture stretched to fit would look squashed.
        picture.frame = CGRect(origin: .zero, size: picture.bounds.size)
        picture.autoresizingMask = []
        underlay.addSubview(picture)
    }
}

/// The app's own swipe-back gesture, used instead of the system's.
///
/// The system gesture slides in an old screenshot, lets go of it, and only then does Instagram redraw.
/// For a moment you see the page you just left. Here the app runs the gesture itself:
/// it keeps its own picture of each page you leave, slides the live page away to reveal that picture,
/// and keeps the picture on top until Instagram reports that the previous page is drawn.
///
/// The pictures are copies of what is already on screen, made by the system's compositor.
/// That is instant and asks nothing of the web page, so it cannot hold up scrolling.
@MainActor
final class SwipeBackController: NSObject, UIGestureRecognizerDelegate, UINavigationControllerDelegate {
    private weak var container: WebContainerView?
    private weak var model: WebModel?
    private let edgePan = UIScreenEdgePanGestureRecognizer()
    /// Only with the system's swipe (see "The system's swipe" below): the navigation controller that
    /// runs it, the page with the web view, and the page behind it that shows the picture.
    private weak var navigation: UINavigationController?
    private var livePage: UIViewController?
    private var previousPage: PreviousPageController?
    /// The system has started sliding the page for the swipe in progress.
    private var systemSlideSeen = false

    /// A page as it looked, whether the bottom bar was showing under it, and which of the bar's
    /// buttons belonged to it.
    private struct Picture {
        let view: UIView
        let withBar: Bool
        let tab: BarState.Tab?
    }
    /// Up to eight history steps, oldest first. Missing pictures are nil.
    private var pictures: [Picture?] = []
    /// The page as it looked when a finger last went down on it.
    private var atLastTouch: Picture?
    /// The picture in use by the swipe in progress.
    private var shown: Picture?
    /// True from the moment a swipe back puts the bar up itself until the picture comes off.
    private(set) var raisedBar = false
    /// Called when the picture comes off the page after a swipe back.
    var onUncover: (() -> Void)?
    private var isSwiping = false
    private var isCovering = false
    /// Count the swipes and the covers, so that a timer left over from an earlier one cannot act on a later one.
    private var swipeRound = 0
    private var coverRound = 0
    private(set) var isEnabled = false
    /// True while the picture of the previous page lies over the live page, after a swipe back.
    var covering: Bool { isCovering }

    init(model: WebModel) {
        self.model = model
    }

    func attach(to container: WebContainerView) {
        self.container = container
        edgePan.edges = .left
        edgePan.delegate = self
        edgePan.addTarget(self, action: #selector(handlePan(_:)))
        container.addGestureRecognizer(edgePan)
        // Scrolling waits for the edge swipe to say "not me". It says so at once unless the touch starts at the edge.
        container.webView.scrollView.panGestureRecognizer.require(toFail: edgePan)
        setEnabled(RuleStore.shared.smoothSwipe)
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        if let navigation {
            navigation.interactivePopGestureRecognizer?.isEnabled = enabled
        } else {
            edgePan.isEnabled = enabled
        }
        container?.webView.allowsBackForwardNavigationGestures = !enabled
        if !enabled { pictures.removeAll(); atLastTouch = nil }
    }

    // Keep the immediate destination for the next swipe. Older history entries
    // can release their pictures without changing the page's history depth.
    func reduceMemoryUse() {
        container?.discardKeyboardPicture()
        atLastTouch = nil
        for index in pictures.indices.dropLast() { pictures[index] = nil }
    }

    // MARK: Messages from the page script

    /// The page moved. `overlay` is true when the "step" is something that opened on top of the page
    /// (the Reel viewer in a chat), where the screen has already changed by the time we hear of it.
    func route(kind: String, depth: Int, overlay: Bool) {
        guard isEnabled else { return }
        container?.discardKeyboardPicture()
        defer { atLastTouch = nil }
        switch kind {
        case "init":
            pictures.removeAll()
        case "pop":
            if !pictures.isEmpty { pictures.removeLast() }
        case "push":
            // An ordinary step: the screen still shows the page being left, so copy it now.
            pictures.append(overlay ? atLastTouch : (currentPicture() ?? atLastTouch))
        default:
            break
        }
        // The script reports its absolute history depth. Bound storage and work
        // even on long sessions or a malformed message from the web page.
        let target = min(8, max(0, depth))
        if pictures.count > 8 { pictures.removeFirst() }
        while pictures.count > target { pictures.removeLast() }
        while pictures.count < target { pictures.insert(nil, at: 0) }
    }

    func touched() {
        guard isEnabled, !isSwiping, !isCovering else { return }
        atLastTouch = currentPicture()
    }

    func settled() {
        if isCovering { uncover() }
    }

    private func currentPicture() -> Picture? {
        guard let container, let window = container.webView.window else { return nil }
        let webView = container.webView
        let withBar = model?.barVisible ?? false
        // The Liquid Glass bar floats over the page, outside the web view. There the screen itself is
        // pictured, bar included, so on a swipe back out of a chat the bar comes in with the page it
        // belongs to, already there, as in Instagram's app (instead of fading in once the page is back).
        let view: UIView?
        if withBar, model?.glassBar == true {
            view = window.resizableSnapshotView(from: container.convert(container.bounds, to: window),
                                                afterScreenUpdates: false, withCapInsets: .zero)
        } else {
            view = webView.snapshotView(afterScreenUpdates: false)
        }
        guard let view else { return nil }
        // The button the page itself last named. Not the one filled in: after a tap on the bar that is
        // already the button of the page being gone to.
        return Picture(view: view, withBar: withBar, tab: model?.bar.pageTab)
    }

    // MARK: The gesture

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard isEnabled, !isCovering, let webView = container?.webView else { return false }
        #if DEBUG
        if !webView.canGoBack { DebugLog.write("swipe back: nothing to go back to") }
        #endif
        guard webView.canGoBack else { return false }
        if let navigation {
            // The system's swipe: one at a time, and only with both pages in place.
            guard !isSwiping, navigation.viewControllers.count == 2 else { return false }
            beginSystemSwipe()
        }
        return true
    }

    @objc private func handlePan(_ gesture: UIScreenEdgePanGestureRecognizer) {
        guard let container else { return }
        let width = max(container.bounds.width, 1)
        let x = min(max(0, gesture.translation(in: container).x), width)

        switch gesture.state {
        case .began:
            isSwiping = true
            swipeRound += 1
            #if DEBUG
            DebugLog.write("swipe back began, keyboard \(model?.keyboardUp == true ? "up" : "down"), picture \(pictures.last.flatMap { $0 } == nil ? "none" : "yes")")
            #endif
            // Leaving a chat: the keyboard goes down the moment the swipe begins, whether the swipe
            // goes through or not. (W tried it staying until the swipe was decided, and following the
            // finger with the system's swipe, and found this the most dependable, 7 Dec 2026.)
            sendKeyboardAway()
            shown = pictures.last ?? nil
            container.showPicture(shown?.view, withBar: shown?.withBar ?? false)
            container.underlay.backgroundColor = model?.topColor ?? model?.pageColor ?? .systemBackground
            container.underlay.alpha = 1
            container.underlay.isHidden = false
            container.shade.isHidden = false
            container.sendSubviewToBack(container.shade)
            container.sendSubviewToBack(container.underlay)
            place(x: x, width: width)
        case .changed:
            place(x: x, width: width)
        case .ended:
            let fast = gesture.velocity(in: container).x > 600
            if x > width * 0.4 || fast {
                fillButtonOfPreviousPage()
                UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut]) {
                    self.place(x: width, width: width)
                } completion: { _ in
                    self.finish()
                }
            } else {
                cancel()
            }
        default:
            cancel()
        }
    }

    private func place(x: CGFloat, width: CGFloat) {
        guard let container else { return }
        container.slide(to: x)
        container.underlay.transform = CGAffineTransform(translationX: -width * 0.3 * (1 - x / width), y: 0)
        container.shade.alpha = 0.3 * (1 - x / width)
    }

    private func cancel() {
        guard let container else { return }
        let round = swipeRound
        UIView.animate(withDuration: 0.2) {
            self.place(x: 0, width: max(container.bounds.width, 1))
        } completion: { _ in
            // A new swipe may have started while this one was sliding back. Leave that one alone.
            guard self.swipeRound == round, !self.isCovering else { return }
            container.underlay.isHidden = true
            container.shade.isHidden = true
            container.showPicture(nil)
            self.shown = nil
            self.isSwiping = false
        }
    }

    /// The swipe is decided: back it goes. The bar fills in the button of the page being returned to
    /// now, while the page is still sliding off, as in its picture. The page itself reports in later.
    private func fillButtonOfPreviousPage() {
        if let shown { model?.bar.wentBack(to: shown.tab) }
    }

    private func sendKeyboardAway() {
        guard model?.keyboardUp == true else { return }
        container?.window?.endEditing(true)
    }

    /// The live page has slid off. Put the picture on top, go back underneath it, and wait for the page to be ready.
    private func finish() {
        guard let container else { return }
        container.shade.isHidden = true
        container.bringSubviewToFront(container.underlay)
        container.underlay.transform = .identity
        container.slide(to: 0)
        isSwiping = false
        isCovering = true
        // Going back to a page that had the bottom bar: put the bar up now, not when the page reports in.
        if shown?.withBar == true {
            raisedBar = true
            model?.barVisible = true
        }
        fillButtonOfPreviousPage()
        coverRound += 1
        let round = coverRound
        guard container.webView.goBack() != nil else {
            uncover()
            return
        }
        // Safety net only. The page normally reports in well under half a second.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            if self?.isCovering == true, self?.coverRound == round { self?.uncover() }
        }
    }

    private func uncover() {
        guard let container, isCovering else { return }
        #if DEBUG
        DebugLog.write("back picture fading")
        #endif
        isCovering = false
        raisedBar = false
        shown = nil
        onUncover?()
        let swipe = swipeRound
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.12,
                       delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            container.underlay.alpha = 0
        } completion: { _ in
            // A new swipe may have started during the fade and is using the picture layer again.
            guard self.swipeRound == swipe, !self.isCovering else {
                container.underlay.alpha = 1
                return
            }
            container.underlay.isHidden = true
            container.underlay.alpha = 1
            container.showPicture(nil)
            container.sendSubviewToBack(container.underlay)
            self.previousPage?.show(nil, withBar: false, color: self.previousColor, size: container.bounds.size)
        }
    }

    // MARK: The system's swipe
    //
    // The second way to run the swipe back (Settings > Lab, "iPhone's own swipe back"): the web view
    // sits in the top page of a navigation controller, the page behind it shows the picture of the
    // previous page, and the system runs the swipe between the two, with its own look and feel.
    //
    // (It was first built so that the keyboard would slide off with a chat under the finger, which
    // only the system's swipe can do. That worked, but W preferred the keyboard to go down the moment
    // the swipe begins, 7 Dec 2026. The system only takes the keyboard along if it is still up when
    // the swipe begins, so sending it away first is all it takes.)
    //
    // When a swipe goes through, the system has taken the top page away and the picture is showing.
    // The top page is put back at once, with the same picture lying over it, and from there on
    // everything is as with the app's own swipe: go back underneath, uncover when the page is drawn.

    func attach(to container: WebContainerView, navigation: UINavigationController,
                livePage: UIViewController, previousPage: PreviousPageController) {
        self.container = container
        self.navigation = navigation
        self.livePage = livePage
        self.previousPage = previousPage
        navigation.delegate = self
        if let swipe = navigation.interactivePopGestureRecognizer {
            // With the navigation bar hidden the system switches its swipe off. A delegate of our own brings it back.
            swipe.delegate = self
            swipe.addTarget(self, action: #selector(systemSwipeMoved(_:)))
            // Scrolling waits for the edge swipe to say "not me", as with the app's own swipe.
            container.webView.scrollView.panGestureRecognizer.require(toFail: swipe)
        }
        // The swipe back from anywhere on the page (iOS 26 and later) would fight swipe to reply and photo carousels.
        if #available(iOS 26.0, *) { navigation.interactiveContentPopGestureRecognizer?.isEnabled = false }
        setEnabled(RuleStore.shared.smoothSwipe)
    }

    /// The screen is being taken down: let go of the pages, so that nothing is kept alive in a circle.
    func detach() {
        navigation?.delegate = nil
        navigation?.interactivePopGestureRecognizer?.delegate = nil
        livePage = nil
        previousPage = nil
    }

    private var previousColor: UIColor { model?.topColor ?? model?.pageColor ?? .systemBackground }

    /// Called just before the system's swipe begins.
    private func beginSystemSwipe() {
        guard let container, let previousPage else { return }
        isSwiping = true
        swipeRound += 1
        systemSlideSeen = false
        shown = pictures.last ?? nil
        #if DEBUG
        DebugLog.write("system swipe back began, keyboard \(model?.keyboardUp == true ? "up" : "down"), picture \(shown == nil ? "none" : "yes")")
        #endif
        // Before the system starts: it would take a keyboard that is still up along with the page.
        sendKeyboardAway()
        previousPage.show(shown?.view, withBar: shown?.withBar ?? false, color: previousColor, size: container.bounds.size)
    }

    func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
        guard isSwiping, viewController === previousPage else { return }
        systemSlideSeen = true
        let round = swipeRound
        guard let coordinator = navigationController.transitionCoordinator else { return }
        coordinator.notifyWhenInteractionChanges { [weak self] context in
            #if DEBUG
            DebugLog.write(String(format: "system swipe back let go at %.0f per cent: %@", context.percentComplete * 100,
                                  context.isCancelled ? "called off" : "leaving"))
            #endif
            if !context.isCancelled { self?.fillButtonOfPreviousPage() }
        }
        coordinator.animate(alongsideTransition: nil) { [weak self] context in
            guard let self, self.swipeRound == round, self.isSwiping else { return }
            if context.isCancelled {
                self.systemSwipeCalledOff()
            } else {
                self.systemSwipeWentThrough()
            }
        }
    }

    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        // Safety net: the page behind is showing and nobody has dealt with it yet.
        if viewController === previousPage, isSwiping { systemSwipeWentThrough() }
    }

    /// Safety net: the swipe began and ended without the system ever sliding the page.
    @objc private func systemSwipeMoved(_ gesture: UIGestureRecognizer) {
        switch gesture.state {
        case .ended, .cancelled, .failed:
            #if DEBUG
            if let pan = gesture as? UIPanGestureRecognizer, let view = pan.view {
                let names: [UIGestureRecognizer.State: String] = [.ended: "lifted", .cancelled: "broken off", .failed: "failed"]
                DebugLog.write("system edge swipe \(names[pan.state] ?? "?"), moved \(Int(pan.translation(in: view).x)) pt, speed \(Int(pan.velocity(in: view).x)) pt/s")
            }
            #endif
            if isSwiping, !systemSlideSeen { systemSwipeCalledOff() }
        default:
            break
        }
    }

    /// The page is back where it was, and so is the keyboard if there was one.
    private func systemSwipeCalledOff() {
        guard isSwiping else { return }
        isSwiping = false
        shown = nil
        previousPage?.show(nil, withBar: false, color: previousColor, size: container?.bounds.size ?? .zero)
        #if DEBUG
        DebugLog.write("system swipe back called off")
        #endif
    }

    /// The system has slid the live page off, and the picture of the previous page is showing.
    private func systemSwipeWentThrough() {
        guard isSwiping, let container, let navigation, let previousPage else { return }
        // The live page goes back into place with a copy of what is on screen now lying over it, so
        // nothing is seen to change. (A copy, so that the page behind keeps its picture and it does
        // not matter at which moment the system really puts the top page back.)
        let cover = previousPage.copyOfPicture() ?? shown?.view
        container.showPicture(cover, withBar: shown?.withBar ?? false)
        container.underlay.backgroundColor = previousColor
        container.underlay.alpha = 1
        container.underlay.isHidden = false
        // A new top page around the same web view. The system keeps the keyboard of a page it has put
        // aside and gives it back when that page returns. A new page has nothing to be given back.
        let fresh = LivePageController(container: container)
        self.livePage = fresh
        navigation.setViewControllers([previousPage, fresh], animated: false)
        navigation.view.layoutIfNeeded()
        #if DEBUG
        DebugLog.write("system swipe back went through, live page put back under the picture")
        #endif
        finish()
    }

    /// For the scroll readout (Settings > Lab).
    var readoutText: String {
        let names = ["possible", "began", "changed", "ended", "cancelled", "failed"]
        let state = (navigation?.interactivePopGestureRecognizer ?? edgePan).state.rawValue
        return "\(navigation == nil ? "edge" : "system edge") \(isEnabled ? (state < names.count ? names[state] : "?") : "off")"
            + (isSwiping ? " SWIPING" : "") + (isCovering ? " COVER" : "") + " pics \(pictures.count)"
    }

    #if DEBUG
    /// Testing aids: remember the page as it is now, and later lay that picture over the live page.
    func debugRemember() { atLastTouch = currentPicture() }
    func debugCover() {
        guard let container else { return }
        container.showPicture(atLastTouch?.view, withBar: atLastTouch?.withBar ?? false)
        container.underlay.backgroundColor = .red
        container.underlay.isHidden = false
        container.bringSubviewToFront(container.underlay)
    }
    #endif
}

/// With the system's swipe: the page with the web view. It holds the container and nothing else.
/// A new one is made around the same container each time a swipe back has gone through.
final class LivePageController: UIViewController {
    private let container: WebContainerView

    init(container: WebContainerView) {
        self.container = container
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        container.frame = view.bounds
        container.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(container)
    }
}

/// With the system's swipe: the page behind the live one. It shows the picture of the previous page
/// while the system slides the live page off it. Where the picture is shorter than the screen because
/// it was taken with the bottom bar showing, this page is see-through, and the bar (which sits behind
/// everything) shows there.
final class PreviousPageController: UIViewController {
    private let backing = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        backing.clipsToBounds = true
        view.addSubview(backing)
    }

    /// A copy of what this page shows, made by the system's compositor. Only while the page is on screen.
    func copyOfPicture() -> UIView? {
        guard isViewLoaded, view.window != nil, !backing.subviews.isEmpty else { return nil }
        return backing.snapshotView(afterScreenUpdates: false)
    }

    /// `size`: how big the page is. This page is not on screen between swipes and may not know.
    func show(_ picture: UIView?, withBar: Bool, color: UIColor, size: CGSize) {
        loadViewIfNeeded()
        backing.subviews.forEach { $0.removeFromSuperview() }
        if size.width > 0 { view.frame = CGRect(origin: view.frame.origin, size: size) }
        backing.backgroundColor = color
        backing.frame = view.bounds
        backing.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        guard let picture else { return }
        if withBar, picture.bounds.height < view.bounds.height - 1 {
            backing.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: picture.bounds.height)
            backing.autoresizingMask = [.flexibleWidth]
        }
        picture.frame = CGRect(origin: .zero, size: picture.bounds.size)
        picture.autoresizingMask = []
        backing.addSubview(picture)
    }
}
