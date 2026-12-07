import UIKit
import WebKit

/// Testing aid (Settings, Lab, "Scroll readout"). A few lines of small text in the top left corner
/// that show what the scrolling machinery is doing at this moment.
///
/// It exists for one bug: sometimes the page will not scroll for a few seconds. That cannot be
/// reproduced in the simulator, so the phone has to say what is stuck. When it happens, take a
/// screenshot. The lines mean:
///
///   page   how long the web page takes to answer a do-nothing question. Normally a few ms.
///          A large number, or "BUSY", means Instagram's own code is keeping the page occupied.
///   main   the scroll view of the whole page: is a finger on it, is it coasting, where is it.
///   inner  scrolling areas inside the page (the chat, the messages list), same details.
///   edge   the app's swipe-back gesture, and whether its picture is covering the page.
///   load   whether a page is loading, how often iOS has restarted the page since the app opened,
///          and which address is showing.
///   rules  which switches are on.
///   feed   how many batches of posts came in and how many posts were cut from them, how many
///          were hidden late instead, and counts of posts jumping, shaking or going missing.
///   jump / shake / blank   the last three such events, with the numbers around them.
@MainActor
final class ScrollReadout {
    private let label = UILabel()
    private weak var container: WebContainerView?
    private weak var swipeBack: SwipeBackController?
    private var timer: Timer?
    private var askedAt: CFTimeInterval?
    private var lastAnswer: Double = 0
    private var worstAnswer: Double = 0
    private var worstAt: CFTimeInterval = 0
    /// How often iOS has shut down and restarted the page's process since the app was opened.
    var pageRestarts = 0
    /// What the page script last said about the feed, and its latest reports of posts jumping.
    private var feedStats = ""
    private var feedEvents: [String] = []

    func note(kind: String, text: String) {
        if kind == "stats" {
            feedStats = text
        } else {
            feedEvents.append(text)
            if feedEvents.count > 3 { feedEvents.removeFirst(feedEvents.count - 3) }
        }
    }

    func attach(to container: WebContainerView, swipeBack: SwipeBackController) {
        self.container = container
        self.swipeBack = swipeBack
        label.numberOfLines = 0
        label.lineBreakMode = .byCharWrapping
        label.font = .monospacedSystemFont(ofSize: 9, weight: .medium)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.72)
        label.isUserInteractionEnabled = false
        label.isHidden = true
        container.addSubview(label)
        setEnabled(RuleStore.shared.scrollReadout)
    }

    func setEnabled(_ enabled: Bool) {
        timer?.invalidate()
        timer = nil
        label.isHidden = !enabled
        guard enabled else { return }
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        // The common mode keeps the timer running while a finger is scrolling.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func refresh() {
        guard let container else { return }
        let webView = container.webView
        let now = CACurrentMediaTime()

        // 1. Is the page answering?
        if askedAt == nil {
            askedAt = now
            webView.evaluateJavaScript("0") { [weak self] _, _ in
                Task { @MainActor in
                    guard let self, let asked = self.askedAt else { return }
                    let answered = CACurrentMediaTime()
                    self.lastAnswer = (answered - asked) * 1000
                    if self.lastAnswer > self.worstAnswer || answered - self.worstAt > 8 {
                        self.worstAnswer = self.lastAnswer
                        self.worstAt = answered
                    }
                    self.askedAt = nil
                }
            }
        }
        let waiting = askedAt.map { (now - $0) * 1000 } ?? 0
        var lines: [String] = []
        if waiting > 400 {
            lines.append(String(format: "page BUSY %.0f ms", waiting))
        } else {
            lines.append(String(format: "page %.0f ms (worst %.0f)", lastAnswer, worstAnswer))
        }

        // 2. The scroll views.
        let main = webView.scrollView
        lines.append("main " + describe(main))
        var inner: [UIScrollView] = []
        collectScrollViews(in: main, into: &inner)
        if inner.isEmpty {
            lines.append("inner none")
        } else {
            // The ones a finger is on come first. Only two lines, to keep the readout small.
            let busy = inner.filter { $0.isTracking || $0.isDragging || $0.isDecelerating }
            for (index, view) in (busy + inner.filter { !busy.contains($0) }).prefix(2).enumerated() {
                lines.append("inner\(index + 1) " + describe(view))
            }
            if inner.count > 2 { lines.append("inner +\(inner.count - 2) more") }
        }

        // 3. The app's own gesture, and loading.
        lines.append(swipeBack?.readoutText ?? "edge ?")
        let path = webView.url?.path ?? "-"
        lines.append("load \(webView.isLoading ? "YES" : "no") restarts \(pageRestarts) \(path.prefix(20))")

        // 4. Which switches are on, and what the page script reports about the feed.
        lines.append(RuleStore.shared.readoutText)
        if !feedStats.isEmpty { lines.append(feedStats) }
        lines.append(contentsOf: feedEvents)

        label.text = lines.joined(separator: "\n")
        let size = label.sizeThatFits(CGSize(width: container.bounds.width - 16, height: 600))
        label.frame = CGRect(x: 6, y: 6, width: size.width + 6, height: size.height + 4)
        container.bringSubviewToFront(label)
    }

    private func describe(_ view: UIScrollView) -> String {
        var flags: [String] = []
        if view.isTracking { flags.append("FINGER") }
        if view.isDragging { flags.append("drag") }
        if view.isDecelerating { flags.append("coast") }
        if flags.isEmpty { flags.append("idle") }
        let names = ["possible", "began", "changed", "ended", "cancelled", "failed"]
        let pan = view.panGestureRecognizer.state.rawValue
        return flags.joined(separator: "+")
            + (view.isScrollEnabled ? "" : " OFF")
            + " pan:" + (pan < names.count ? names[pan] : "?")
            + String(format: " y %.0f of %.0f", view.contentOffset.y, max(0, view.contentSize.height - view.bounds.height))
    }

    private func collectScrollViews(in view: UIView, into found: inout [UIScrollView]) {
        for subview in view.subviews {
            if let scroll = subview as? UIScrollView { found.append(scroll) }
            if found.count < 12 { collectScrollViews(in: subview, into: &found) }
        }
    }
}
