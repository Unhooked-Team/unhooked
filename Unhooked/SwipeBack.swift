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
    /// The page's bottom edge: on the keyboard while there is one, on this view's own bottom edge otherwise.
    private var toKeyboard: NSLayoutConstraint!
    private var toBottom: NSLayoutConstraint!

    /// While a keyboard is on screen (or on its way in or out) the page ends where the keyboard begins,
    /// and follows it. The rest of the time it is tied to this view and to nothing else, so that a
    /// keyboard that has gone can never leave the page short.
    func followKeyboard(_ follow: Bool) {
        guard toKeyboard.isActive != follow else { return }
        if follow {
            toBottom.isActive = false
            toKeyboard.isActive = true
        } else {
            toKeyboard.isActive = false
            toBottom.isActive = true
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
        // The page ends where the keyboard begins, and follows it: up when it comes, down with the
        // finger when it is dragged away, down with it when it leaves. The system's keyboard guide
        // does the following. Without a keyboard the page ends where this view ends.
        webView.translatesAutoresizingMaskIntoConstraints = false
        filler.translatesAutoresizingMaskIntoConstraints = false
        filler.isUserInteractionEnabled = false
        addSubview(filler)
        addSubview(webView)
        keyboardLayoutGuide.usesBottomSafeArea = false
        toKeyboard = webView.bottomAnchor.constraint(equalTo: keyboardLayoutGuide.topAnchor)
        toKeyboard.priority = UILayoutPriority(999)
        toBottom = webView.bottomAnchor.constraint(equalTo: bottomAnchor)
        NSLayoutConstraint.activate([
            toBottom,
            webView.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            filler.topAnchor.constraint(equalTo: webView.bottomAnchor),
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
final class SwipeBackController: NSObject, UIGestureRecognizerDelegate {
    private weak var container: WebContainerView?
    private weak var model: WebModel?
    private let edgePan = UIScreenEdgePanGestureRecognizer()

    /// A page as it looked, and whether the bottom bar was showing under it.
    private struct Picture {
        let view: UIView
        let withBar: Bool
    }
    /// One picture per step forward since the page was loaded. nil where we have none.
    private var pictures: [Picture?] = []
    /// The page as it looked when a finger last went down on it.
    private var atLastTouch: Picture?
    /// The picture in use by the swipe in progress.
    private var shown: Picture?
    /// True from the moment a swipe back puts the bar up itself until the picture comes off.
    private(set) var raisedBar = false
    /// Called when the picture comes off the page after a swipe back.
    var onUncover: (() -> Void)?
    /// The keyboard was up when this swipe began. It stays until the swipe is decided: let go far
    /// enough (or fast enough) and it goes down while the page slides off, call the swipe off and it
    /// is still there and you are still typing.
    ///
    /// It cannot follow the finger. On the iPhone the keyboard is drawn by the system, outside the
    /// app: the app can neither move it nor take a picture of it to move in its place (both tried,
    /// 7 Dec 2026). Apps get the sliding keyboard from Apple's own page-to-page transition, which a
    /// single web view showing both pages cannot use.
    private var keyboardToDismiss = false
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
        edgePan.isEnabled = enabled
        container?.webView.allowsBackForwardNavigationGestures = !enabled
        if !enabled { pictures.removeAll(); atLastTouch = nil }
    }

    // MARK: Messages from the page script

    /// The page moved. `overlay` is true when the "step" is something that opened on top of the page
    /// (the Reel viewer in a chat), where the screen has already changed by the time we hear of it.
    func route(kind: String, depth: Int, overlay: Bool) {
        guard isEnabled else { return }
        switch kind {
        case "init":
            pictures.removeAll()
        case "push":
            // An ordinary step: the screen still shows the page being left, so copy it now.
            pictures.append(overlay ? atLastTouch : (currentPicture() ?? atLastTouch))
        default:
            break
        }
        while pictures.count > depth { pictures.removeLast() }
        while pictures.count < depth { pictures.append(nil) }
        // Keep memory in check: only the most recent pages keep their picture.
        if pictures.count > 8 {
            for index in 0..<(pictures.count - 8) { pictures[index] = nil }
        }
    }

    func touched() {
        guard isEnabled, !isSwiping, !isCovering else { return }
        atLastTouch = currentPicture()
    }

    func settled() {
        if isCovering { uncover() }
    }

    private func currentPicture() -> Picture? {
        guard let webView = container?.webView, webView.window != nil,
              let view = webView.snapshotView(afterScreenUpdates: false) else { return nil }
        return Picture(view: view, withBar: model?.barVisible ?? false)
    }

    // MARK: The gesture

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard isEnabled, !isCovering, let webView = container?.webView else { return false }
        #if DEBUG
        if !webView.canGoBack { DebugLog.write("swipe back: nothing to go back to") }
        #endif
        return webView.canGoBack
    }

    @objc private func handlePan(_ gesture: UIScreenEdgePanGestureRecognizer) {
        guard let container else { return }
        let width = max(container.bounds.width, 1)
        let x = min(max(0, gesture.translation(in: container).x), width)

        switch gesture.state {
        case .began:
            isSwiping = true
            swipeRound += 1
            keyboardToDismiss = model?.keyboardUp == true
            #if DEBUG
            DebugLog.write("swipe back began, keyboard \(keyboardToDismiss ? "up" : "down"), picture \(pictures.last.flatMap { $0 } == nil ? "none" : "yes")")
            #endif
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
                if keyboardToDismiss {
                    // Decided: leaving. The keyboard goes down while the page slides off.
                    keyboardToDismiss = false
                    container.window?.endEditing(true)
                    #if DEBUG
                    DebugLog.write("swipe back let go: leaving, keyboard sent away")
                    #endif
                }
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
        container.webView.transform = CGAffineTransform(translationX: x, y: 0)
        container.filler.transform = container.webView.transform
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
            self.keyboardToDismiss = false
        }
    }

    /// The live page has slid off. Put the picture on top, go back underneath it, and wait for the page to be ready.
    private func finish() {
        guard let container else { return }
        container.shade.isHidden = true
        container.bringSubviewToFront(container.underlay)
        container.underlay.transform = .identity
        container.webView.transform = .identity
        container.filler.transform = .identity
        isSwiping = false
        isCovering = true
        // Going back to a page that had the bottom bar: put the bar up now, not when the page reports in.
        if shown?.withBar == true {
            raisedBar = true
            model?.barVisible = true
        }
        coverRound += 1
        let round = coverRound
        container.webView.goBack()
        // Safety net only. The page normally reports in well under half a second.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            if self?.isCovering == true, self?.coverRound == round { self?.uncover() }
        }
    }

    private func uncover() {
        guard let container, isCovering else { return }
        isCovering = false
        raisedBar = false
        shown = nil
        onUncover?()
        let swipe = swipeRound
        UIView.animate(withDuration: 0.12) {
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
        }
    }

    /// For the scroll readout (Settings > Lab).
    var readoutText: String {
        let names = ["possible", "began", "changed", "ended", "cancelled", "failed"]
        let state = edgePan.state.rawValue
        return "edge \(isEnabled ? (state < names.count ? names[state] : "?") : "off")"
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
