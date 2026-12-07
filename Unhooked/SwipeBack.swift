import UIKit
import WebKit

/// Holds the web view, plus a picture of the previous page that sits underneath it during a swipe back.
final class WebContainerView: UIView {
    let webView: WKWebView
    /// Carries the picture of the previous page.
    let underlay = UIView()
    let shade = UIView()

    init(webView: WKWebView) {
        self.webView = webView
        super.init(frame: .zero)
        clipsToBounds = true
        for view in [underlay, shade, webView] as [UIView] {
            view.frame = bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(view)
        }
        underlay.isUserInteractionEnabled = false
        underlay.clipsToBounds = true
        underlay.isHidden = true
        shade.isUserInteractionEnabled = false
        shade.backgroundColor = .black
        shade.alpha = 0
        shade.isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func showPicture(_ picture: UIView?) {
        underlay.subviews.forEach { $0.removeFromSuperview() }
        // The picture layer is only as tall as its picture. A page pictured with the bottom bar
        // showing is shorter than the screen, and what lies below it stays see-through, so the
        // bar (which sits behind this view) shows there during a swipe back.
        underlay.frame = bounds
        underlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        guard let picture else { return }
        if picture.bounds.height < bounds.height - 1 {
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

    /// One picture per step forward since the page was loaded. nil where we have none.
    private var pictures: [UIView?] = []
    /// The page as it looked when a finger last went down on it.
    private var atLastTouch: UIView?
    private var isSwiping = false
    private var isCovering = false
    /// Count the swipes and the covers, so that a timer left over from an earlier one cannot act on a later one.
    private var swipeRound = 0
    private var coverRound = 0
    private(set) var isEnabled = false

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

    private func currentPicture() -> UIView? {
        guard let webView = container?.webView, webView.window != nil else { return nil }
        return webView.snapshotView(afterScreenUpdates: false)
    }

    // MARK: The gesture

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard isEnabled, !isCovering, let webView = container?.webView else { return false }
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
            container.showPicture(pictures.last ?? nil)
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
            self.isSwiping = false
        }
    }

    /// The live page has slid off. Put the picture on top, go back underneath it, and wait for the page to be ready.
    private func finish() {
        guard let container else { return }
        container.shade.isHidden = true
        container.bringSubviewToFront(container.underlay)
        container.underlay.transform = .identity
        container.webView.transform = .identity
        isSwiping = false
        isCovering = true
        // Going back to a page that had the bottom bar: put the bar up now, not when the page reports in.
        if container.underlay.frame.height < container.bounds.height - 1 { model?.barVisible = true }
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
        container.showPicture(atLastTouch)
        container.underlay.backgroundColor = .red
        container.underlay.isHidden = false
        container.bringSubviewToFront(container.underlay)
    }
    #endif
}
