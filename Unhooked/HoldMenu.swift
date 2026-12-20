import UIKit
import WebKit

/// Lab: press and hold a message in a chat for Instagram's message menu, drawn by the app itself as in
/// Instagram's own app: the chat blurs, the message lifts out of it, a bar of reactions sits above it
/// and a menu below. Keep the finger down and slide onto a reaction or a row, then let go to pick it;
/// let go without sliding and the menu stays open for ordinary taps. A tap anywhere else closes it.
///
/// Measured frame by frame from a recording of Instagram's app (W, 19 Dec 2026, 60 fps):
///   - the bubble sinks in a little while the finger rests, then lifts; the blur is in within ~0.1 s
///   - the bubble slides to make room (left edge 14 pt for someone else's message) and stays sharp
///   - the menu grows out of the bubble's corner in ~0.1 s with a small overshoot
///   - ~0.1 s later the reaction bar opens from its corner and the emoji pop in one after another
///   - the emoji under a sliding finger grows ~1.6x and rises, its neighbours a little
///   - everything shrinks back into the bubble in ~0.2 s; a picked emoji stays big while it goes
///
/// The page side ("press and hold a message" in GuardScript) finds the bubble under the finger and
/// later presses Instagram's own buttons for it (React, Reply, See more options), hidden, so every
/// reaction, reply or unsend is Instagram's own.
final class HoldMenu: NSObject, UIGestureRecognizerDelegate {
    /// What the page says about the message under the finger.
    struct Info: Decodable {
        let x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat
        /// Corner radii of the bubble: top left, top right, bottom right, bottom left.
        let radii: [CGFloat]
        let own: Bool
        let dark: Bool
        let text: Bool
        let react: Bool
        let reply: Bool
        let more: Bool
        /// The time for the menu's first line, as the website shows it ("11:46 PM"); empty when not found.
        var time: String? = nil
        /// The whole time heading above the message ("Sat 23:46"), written out by `heading`.
        var when: String? = nil
        /// Your own reaction to the message, when the page can tell: it gets a dot in the bar.
        var mine: String? = nil
        /// The reaction under the message, which lifts out with the bubble (zero size when there is none).
        var rx: CGFloat? = nil, ry: CGFloat? = nil, rw: CGFloat? = nil, rh: CGFloat? = nil

        var bubble: CGRect { CGRect(x: x, y: y, width: w, height: h) }
        var reaction: CGRect? {
            guard let rx, let ry, let rw, let rh, rw > 4, rh > 4 else { return nil }
            return CGRect(x: rx, y: ry, width: rw, height: rh)
        }
        /// What lifts out of the chat: the bubble and its reaction.
        var shot: CGRect { reaction.map { bubble.union($0) } ?? bubble }
    }

    /// The menu's first line as in Instagram's app: "YESTERDAY AT 11:46 PM", in the phone's own time format.
    /// The website's heading is read as English ("Sat 23:46", "Yesterday 11:46 PM", "Dec 12, 2026, 23:46").
    static func heading(_ when: String?, time: String?, now: Date = Date()) -> String? {
        let raw = (when?.isEmpty == false ? when : time) ?? ""
        guard let match = raw.range(of: #"(\d{1,2}):(\d{2})\s*([AaPp])?\.?[Mm]?\.?"#, options: .regularExpression) else {
            return raw.isEmpty ? nil : raw.uppercased()
        }
        let clock = String(raw[match])
        let digits = clock.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard digits.count >= 2 else { return raw.uppercased() }
        var hour = digits[0] % 24
        let lower = clock.lowercased()
        if lower.contains("p") && hour < 12 { hour += 12 }
        if lower.contains("a") && hour == 12 { hour = 0 }
        var calendar = Calendar.current
        calendar.locale = Locale.current
        let english = Locale(identifier: "en_US_POSIX")
        var dayWords = raw.replacingCharacters(in: match, with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,\u{00A0}"))
        if dayWords.lowercased().hasSuffix(" at") { dayWords = String(dayWords.dropLast(3)).trimmingCharacters(in: .whitespaces) }
        let today = calendar.startOfDay(for: now)
        var day: Date?
        var label: String?
        let lowered = dayWords.lowercased()
        if lowered.isEmpty || lowered == "today" {
            day = today
            label = "TODAY"
        } else if lowered == "yesterday" {
            day = calendar.date(byAdding: .day, value: -1, to: today)
            label = "YESTERDAY"
        } else {
            var englishCalendar = Calendar(identifier: .gregorian)
            englishCalendar.locale = english
            let names = englishCalendar.weekdaySymbols.map { $0.lowercased() }
            let short = englishCalendar.shortWeekdaySymbols.map { $0.lowercased() }
            if let index = names.firstIndex(of: lowered) ?? short.firstIndex(of: lowered) {
                // The website names the weekday for the past week; the same weekday as today is a week ago.
                let back = (calendar.component(.weekday, from: today) - (index + 1) + 7) % 7
                day = calendar.date(byAdding: .day, value: -(back == 0 ? 7 : back), to: today)
                if back == 1 { label = "YESTERDAY" }
            } else {
                let reader = DateFormatter()
                reader.locale = english
                for format in ["MMM d, yyyy", "MMMM d, yyyy", "d MMM yyyy", "d MMMM yyyy", "MMM d", "MMMM d", "d MMM", "d MMMM"] {
                    reader.dateFormat = format
                    if let found = reader.date(from: dayWords) {
                        if format.contains("y") {
                            day = found
                        } else {
                            var parts = calendar.dateComponents([.month, .day], from: found)
                            parts.year = calendar.component(.year, from: today)
                            if let guess = calendar.date(from: parts) {
                                day = guess > now ? calendar.date(byAdding: .year, value: -1, to: guess) : guess
                            }
                        }
                        break
                    }
                }
            }
        }
        guard let date = day.flatMap({ calendar.date(bySettingHour: hour, minute: digits[1], second: 0, of: $0) }) else {
            return raw.uppercased()
        }
        let timeText = DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
        if label == nil {
            let writer = DateFormatter()
            writer.locale = Locale.current
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: today).day ?? 99
            if days < 7 {
                writer.setLocalizedDateFormatFromTemplate("EEEE")
            } else if calendar.component(.year, from: date) == calendar.component(.year, from: today) {
                writer.setLocalizedDateFormatFromTemplate("MMMd")
            } else {
                writer.setLocalizedDateFormatFromTemplate("yMMMd")
            }
            label = writer.string(from: date).uppercased()
        }
        return "\(label ?? "") AT \(timeText)".uppercased()
    }

    enum Pick: Equatable {
        case react(String)
        /// The "+" at the end of the reactions: Instagram's full emoji picker.
        case choose
        case reply
        case copy
        /// An item of Instagram's "See more options" menu, by its words.
        case menu(String)
        /// That menu itself, shown (the "More" row).
        case showMenu
    }

    struct Item {
        let title: String
        let symbol: String
        var red = false
        var chevron = false
        let pick: Pick
    }

    /// Instagram's standard quick reactions. Replaced by the person's own set the first time a menu
    /// opens (the page reads them from Instagram's reaction picker, see `learn`).
    static let standardEmoji = ["❤️", "😂", "😮", "😢", "😡", "👍"]
    static var emoji: [String] {
        get { (UserDefaults.standard.array(forKey: "hold.emoji") as? [String]).flatMap { $0.count >= 3 ? $0 : nil } ?? standardEmoji }
        set { UserDefaults.standard.set(Array(newValue.prefix(8)), forKey: "hold.emoji") }
    }
    private static var learnedThisLaunch = false

    /// From the finger touching down to the menu opening, as in Instagram's app (between iOS's quick
    /// iMessage press and its standard half second).
    /// Counted from the finger touching down, not from the page's answer, so a busy page cannot make it
    /// longer. W measured Instagram's at about half a second to the menu showing (20 Dec 2026); the menu
    /// is in view about 0.1 s after this.
    static let holdTime: TimeInterval = 0.38
    /// When the app first asks the page what is under the finger. Early, so the answer is in long before
    /// the menu is due; a quick tap is over before this.
    private static let firstLook: TimeInterval = 0.06

    private weak var webView: WKWebView?
    private let press = UILongPressGestureRecognizer()
    private enum Phase { case idle, asking, pressing, open }
    private var phase: Phase = .idle
    private var touchStart = CGPoint.zero
    private var touchedAt = Date()
    private var info: Info?
    private var picture: UIImage?
    private var commitWork: DispatchWorkItem?
    /// The menu was due before the page answered: it opens the moment the answer comes.
    private var commitDue = false
    private var overlay: HoldOverlay?
    /// Built while the finger rests, so that nothing has to be built in the frame the menu opens.
    private var ready: HoldOverlay?
    /// The page's scrolling areas, found while the finger rests: they let go of the touch when the menu opens.
    private var scrollers: [UIScrollView] = []
    private var round = 0
    private let thud = UIImpactFeedbackGenerator(style: .medium)

    init(webView: WKWebView) {
        self.webView = webView
        super.init()
        press.minimumPressDuration = Self.firstLook
        press.allowableMovement = 10
        // The page keeps getting the touch: a slow tap stays a tap, and a scroll stays a scroll.
        press.cancelsTouchesInView = false
        press.delaysTouchesBegan = false
        press.delaysTouchesEnded = false
        press.delegate = self
        press.addTarget(self, action: #selector(pressed(_:)))
        webView.addGestureRecognizer(press)
        NotificationCenter.default.addObserver(self, selector: #selector(emojiLearned), name: .holdMenuEmoji, object: nil)
    }

    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard gesture === press else { return true }
        return RuleStore.shared.holdMenu && overlay == nil && phase == .idle
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }

    @objc private func pressed(_ gesture: UILongPressGestureRecognizer) {
        guard let webView else { return }
        let point = gesture.location(in: webView)
        switch gesture.state {
        case .began:
            begin(at: point)
        case .changed:
            switch phase {
            case .asking, .pressing:
                // Moving first: that is a scroll or a swipe, not a hold.
                if hypot(point.x - touchStart.x, point.y - touchStart.y) > 10 { abort() }
            case .open:
                if let overlay { overlay.track(gesture.location(in: overlay), firstFinger: true) }
            case .idle:
                break
            }
        case .ended:
            switch phase {
            case .asking, .pressing: abort()
            case .open: if let overlay { overlay.release(gesture.location(in: overlay), firstFinger: true) }
            case .idle: break
            }
        case .cancelled, .failed:
            switch phase {
            case .asking, .pressing: abort()
            case .open: overlay?.lostFinger()
            case .idle: break
            }
        default:
            break
        }
    }

    private func begin(at point: CGPoint) {
        guard let webView else { return }
        phase = .asking
        touchStart = point
        touchedAt = Date().addingTimeInterval(-Self.firstLook)
        round += 1
        let mine = round
        thud.prepare()
        commitDue = false
        liftedOnPage = false
        // The menu's moment is set now, from the touch, whatever the page is busy with.
        let work = DispatchWorkItem { [weak self] in self?.commit(mine) }
        commitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.02, Self.holdTime - Self.firstLook), execute: work)
        let ask = "window.__unhookedHold ? window.__unhookedHold.begin(\(Double(point.x)), \(Double(point.y))) : null"
        webView.evaluateJavaScript(ask) { [weak self, weak webView] result, _ in
            guard let self, let webView, self.round == mine, self.phase == .asking else { return }
            guard let json = result as? String, let data = json.data(using: .utf8),
                  let info = try? JSONDecoder().decode(Info.self, from: data), info.w > 4, info.h > 4 else {
                self.commitWork?.cancel()
                self.commitWork = nil
                self.commitDue = false
                self.phase = .idle
                return
            }
            self.info = info
            self.picture = nil
            self.phase = .pressing
            // A picture of the bubble and its reaction as they are now. It is what lifts out of the chat.
            let config = WKSnapshotConfiguration()
            config.rect = info.shot.intersection(webView.bounds)
            config.afterScreenUpdates = false
            if !config.rect.isEmpty {
                webView.takeSnapshot(with: config) { [weak self] image, _ in
                    guard let self, self.round == mine, let image else { return }
                    self.picture = image
                    if let overlay = self.overlay {
                        // The menu opened before the picture was ready.
                        overlay.setPicture(image)
                        self.liftOnPage()
                    } else {
                        self.ready?.setPicture(image)
                    }
                }
            }
            self.prepare(info, in: webView)
            if self.commitDue { self.commit(mine) }
        }
    }

    private func prepare(_ info: Info, in webView: WKWebView) {
        guard let window = webView.window else { return }
        let place = webView.convert(info.shot, to: window)
        let overlay = HoldOverlay(frame: window.bounds, info: info, place: place, picture: picture,
                                  emoji: Self.emoji, items: Self.items(for: info), safe: window.safeAreaInsets)
        overlay.onPick = { [weak self] pick in self?.perform(pick) }
        overlay.onClosed = { [weak self] in self?.closed() }
        ready = overlay
        scrollers = []
        collectScrollers(in: webView)
    }

    private func collectScrollers(in view: UIView) {
        if let scroll = view as? UIScrollView { scrollers.append(scroll) }
        for sub in view.subviews { collectScrollers(in: sub) }
    }

    private func abort() {
        commitDue = false
        liftedOnPage = false
        ready = nil
        scrollers = []
        commitWork?.cancel()
        commitWork = nil
        if phase == .asking || phase == .pressing {
            webView?.evaluateJavaScript("window.__unhookedHold && window.__unhookedHold.end()")
        }
        phase = .idle
        info = nil
        picture = nil
    }

    private func commit(_ mine: Int) {
        commitWork = nil
        guard round == mine else { return }
        if phase == .asking {
            commitDue = true
            return
        }
        commitDue = false
        guard phase == .pressing, let info, let webView, let window = webView.window else {
            abort()
            return
        }
        if ready == nil { prepare(info, in: webView) }
        guard let overlay = ready else { abort(); return }
        ready = nil
        phase = .open
        // Nothing under the finger may scroll from here on: each scrolling area lets go of the touch
        // (switched off and on again, which cancels it). Text selection is off in chats (see GuardScript).
        for scroll in scrollers {
            let pan = scroll.panGestureRecognizer
            if pan.isEnabled { pan.isEnabled = false; pan.isEnabled = true }
        }
        scrollers = []
        if RuleStore.shared.haptics { thud.impactOccurred(intensity: 0.8) }
        window.addSubview(overlay)
        self.overlay = overlay
        overlay.open()
        // The real bubble makes way once its picture is up (now, or when the picture comes).
        if picture != nil { liftOnPage() }
    }

    private var liftedOnPage = false
    private func liftOnPage() {
        guard let info, !liftedOnPage, overlay != nil else { return }
        liftedOnPage = true
        let learn = !Self.learnedThisLaunch && info.react
        Self.learnedThisLaunch = Self.learnedThisLaunch || learn
        webView?.evaluateJavaScript("window.__unhookedHold && window.__unhookedHold.lift(\(learn))")
    }

    private func perform(_ pick: Pick) {
        guard let webView else { return }
        func act(_ kind: String, _ arg: String = "") {
            let quoted = String(data: (try? JSONSerialization.data(withJSONObject: [arg])) ?? Data("[\"\"]".utf8), encoding: .utf8) ?? "[\"\"]"
            webView.evaluateJavaScript("window.__unhookedHold && window.__unhookedHold.act('\(kind)', \(quoted)[0])")
        }
        switch pick {
        case .react(let emoji): act("react", emoji)
        case .choose: act("choose")
        case .reply: act("reply")
        case .menu(let words): act("menu", words)
        case .showMenu: act("menu", "")
        case .copy:
            webView.evaluateJavaScript("window.__unhookedHold ? window.__unhookedHold.text() : ''") { result, _ in
                if let text = result as? String, !text.isEmpty { UIPasteboard.general.string = text }
            }
        }
    }

    private func closed() {
        liftedOnPage = false
        overlay?.removeFromSuperview()
        overlay = nil
        phase = .idle
        info = nil
        picture = nil
        webView?.evaluateJavaScript("window.__unhookedHold && window.__unhookedHold.end()")
    }

    @objc private func emojiLearned() {
        overlay?.replaceEmoji(Self.emoji)
    }

    /// The menu under the reactions, like Instagram's app. Only what the website can do is offered:
    /// its "See more options" menu holds Forward, Copy, Translate, Pin and Report (Unsend for your own).
    static func items(for info: Info) -> [Item] {
        var items: [Item] = []
        if info.reply { items.append(Item(title: "Reply", symbol: "arrowshape.turn.up.left", pick: .reply)) }
        if info.more { items.append(Item(title: "Forward", symbol: "paperplane", pick: .menu("Forward"))) }
        if info.text { items.append(Item(title: "Copy", symbol: "doc.on.doc", pick: .copy)) }
        if info.more {
            if !info.own && info.text { items.append(Item(title: "Translate", symbol: "translate", pick: .menu("Translate"))) }
            items.append(Item(title: "Pin", symbol: "pin", pick: .menu("Pin")))
            if info.own {
                items.append(Item(title: "Unsend", symbol: "arrow.uturn.backward.circle", red: true, pick: .menu("Unsend")))
            } else {
                items.append(Item(title: "Report", symbol: "exclamationmark.bubble", red: true, pick: .menu("Report")))
            }
            items.append(Item(title: "More", symbol: "ellipsis", chevron: true, pick: .showMenu))
        }
        return items
    }

    #if DEBUG
    /// Tests: opens the menu for the message at `point` (in the web view) without a finger.
    func debugOpen(at point: CGPoint, hover: Int?) {
        begin(at: point)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, let overlay = self.overlay, let hover else { return }
            overlay.debugHover(emoji: hover)
        }
    }
    #endif
}

extension Notification.Name {
    /// The page read the person's own quick reactions from Instagram (see `HoldMenu.emoji`).
    static let holdMenuEmoji = Notification.Name("holdMenuEmoji")
}

// MARK: - What is drawn

/// The blurred chat, the lifted bubble, the reaction bar and the menu, with Instagram's sizes and timing.
/// Everything below was measured frame by frame (60 fps) from W's recordings of Instagram's app and his
/// screenshots, 19 and 20 Dec 2026, on a 428 point wide iPhone.
///
/// Opening, from the moment the menu commits:
///   0 to 0.11 s   the blur comes in (slow start), the veil over the chat keeps deepening until 0.27 s;
///                 the bubble stays where it is, sharp, and sinks in to 95 % in 0.08 s
///   0.08 s        the bubble moves to its place on a stiff spring (90 % of the way in 0.13 s, about a
///                 point of overshoot) and grows back to full size on the way; menu and bar travel with it
///   0.17 s        the menu grows out of the bubble's corner
///   0.23 s        the reaction bar opens out of its own corner (0.1 s, no overshoot) and the emoji pop in
///                 16 ms apart, each to 1.33 times its size in 0.09 s and back to 1 in another 0.2 s
/// Sliding: only the emoji under the finger changes, to 1.9 times its size with its bottom 4 points up,
///   in about 0.12 s and without bounce. Its neighbours stay as they are.
/// Closing (0.17 s): the veil halves at once and fades, the blur clears last, the menu is gone in 0.07 s,
///   the bubble glides straight home. A picked emoji stays big while the whole bar shrinks into it.
final class HoldOverlay: UIView {
    var onPick: ((HoldMenu.Pick) -> Void)?
    var onClosed: (() -> Void)?

    private enum Size {
        static let margin: CGFloat = 14
        static let gap: CGFloat = 13
        static let barHeight: CGFloat = 66
        static let barPad: CGFloat = 17
        /// Draws the emoji 32 points wide, as Instagram's (33 drew them 30.5 wide).
        static let emojiFont: CGFloat = 34.6
        static let cardWidth: CGFloat = 182
        static let rowHeight: CGFloat = 55.7
        /// Above the first row: the time, or a little room when there is none.
        static let header: CGFloat = 34
        static let noHeader: CGFloat = 5
        static let cardBottom: CGFloat = 5
        static let cardRadius: CGFloat = 15
        /// The lit box behind a row under the finger: inset 8 points, 47 tall, round corners.
        static let lightInset: CGFloat = 8
        static let lightHeight: CGFloat = 47
        static let lightRadius: CGFloat = 14
    }

    private enum Hover: Equatable { case none, emoji(Int), row(Int) }

    private let info: HoldMenu.Info
    /// Where the bubble stands in the chat.
    private let place: CGRect
    private let safe: UIEdgeInsets
    private var lifted = CGRect.zero
    private var liftScale: CGFloat = 1
    private let dark: Bool
    private let reduceMotion = UIAccessibility.isReduceMotionEnabled
    private let plainColors = UIAccessibility.isReduceTransparencyEnabled

    private let blur = UIVisualEffectView(effect: nil)
    /// A faint dark veil over the blur. Side by side on W's phone (20 Dec 2026, the same chat behind) the
    /// chat under Instagram's menu averaged 53 of 255 and its black parts 36; iOS's dark material alone
    /// gives about 59 and 35, so it only needs a touch darker. (A light grey veil had made ours 77.)
    private let veil = UIView()
    /// The dot under your own current reaction in the bar.
    private let dot = UIView()
    /// Bubble, menu and bar, which travel together while the bubble moves into place.
    private let group = UIView()
    private let lift = UIView()
    private let picture = UIImageView()
    private let barGroup = UIView()
    private let pill = UIView()
    private var emojiViews: [UILabel] = []
    private let plus = UIImageView()
    private var emoji: [String]
    private let cardShadow = UIView()
    private let card = UIView()
    private var rows: [UIView] = []
    private var lights: [UIView] = []
    private let items: [HoldMenu.Item]
    private var barRect = CGRect.zero
    private var cardRect = CGRect.zero
    private var headerHeight: CGFloat = 0

    private var hover: Hover = .none
    private var firstPoint: CGPoint?
    private var fingerMoved = false
    private var tapStart: CGPoint?
    private var closing = false
    private let tick = UISelectionFeedbackGenerator()

    init(frame: CGRect, info: HoldMenu.Info, place: CGRect, picture image: UIImage?, emoji: [String],
         items: [HoldMenu.Item], safe: UIEdgeInsets) {
        self.info = info
        self.place = place
        self.dark = info.dark
        self.emoji = emoji
        self.items = items
        self.safe = safe
        super.init(frame: frame)
        accessibilityViewIsModal = true

        blur.frame = bounds
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(blur)
        veil.frame = bounds
        veil.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        veil.backgroundColor = dark ? UIColor(white: 0, alpha: 0.07) : .clear
        veil.alpha = 0
        addSubview(veil)
        group.frame = bounds
        addSubview(group)

        // The lifted bubble and its reaction: one picture, cut to the bubble's own corners and the
        // reaction's round ends.
        lift.bounds = CGRect(origin: .zero, size: place.size)
        picture.frame = lift.bounds
        picture.image = image
        lift.addSubview(picture)
        let shot = info.shot
        let scale = place.width / max(1, shot.width)
        func inside(_ rect: CGRect) -> CGRect {
            CGRect(x: (rect.minX - shot.minX) * scale, y: (rect.minY - shot.minY) * scale, width: rect.width * scale, height: rect.height * scale)
        }
        let outline = Self.roundedPath(inside(info.bubble), info.radii.map { $0 * scale })
        if let reaction = info.reaction {
            let box = inside(reaction)
            outline.append(UIBezierPath(roundedRect: box, cornerRadius: min(box.width, box.height) / 2))
        }
        let mask = CAShapeLayer()
        mask.fillRule = .nonZero
        mask.path = outline.cgPath
        lift.layer.mask = mask
        group.addSubview(lift)

        headerHeight = HoldMenu.heading(info.when, time: info.time) == nil ? Size.noHeader : Size.header
        buildCard()
        buildBar()
        layoutParts()
        tick.prepare()

        let finger = UILongPressGestureRecognizer(target: self, action: #selector(finger(_:)))
        finger.minimumPressDuration = 0
        finger.allowableMovement = .greatestFiniteMagnitude
        addGestureRecognizer(finger)
    }

    required init?(coder: NSCoder) { fatalError() }

    func setPicture(_ image: UIImage) {
        picture.image = image
    }

    // MARK: Building

    private var ink: UIColor { dark ? .white : .black }
    private var red: UIColor { UIColor(red: 237 / 255, green: 73 / 255, blue: 86 / 255, alpha: 1) }

    private func buildBar() {
        pill.backgroundColor = dark ? UIColor(red: 24 / 255, green: 25 / 255, blue: 29 / 255, alpha: 1) : .white
        pill.layer.cornerRadius = Size.barHeight / 2
        pill.layer.cornerCurve = .continuous
        pill.layer.shadowColor = UIColor.black.cgColor
        pill.layer.shadowOpacity = dark ? 0.25 : 0.12
        pill.layer.shadowRadius = 14
        pill.layer.shadowOffset = CGSize(width: 0, height: 4)
        barGroup.addSubview(pill)
        for symbol in emoji {
            let label = UILabel()
            label.text = symbol
            label.font = .systemFont(ofSize: Size.emojiFont)
            label.textAlignment = .center
            label.isAccessibilityElement = true
            label.accessibilityLabel = "React with \(symbol)"
            label.accessibilityTraits = .button
            emojiViews.append(label)
            barGroup.addSubview(label)
        }
        plus.image = UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .light))
        plus.tintColor = dark ? UIColor(white: 1, alpha: 0.55) : UIColor(white: 0, alpha: 0.45)
        plus.contentMode = .center
        plus.isAccessibilityElement = true
        plus.accessibilityLabel = "More reactions"
        plus.accessibilityTraits = .button
        barGroup.addSubview(plus)
        // Instagram's mark for the reaction you already gave: a 4 point dot under it (pressing it again takes
        // the reaction back).
        dot.backgroundColor = dark ? UIColor(red: 162 / 255, green: 169 / 255, blue: 180 / 255, alpha: 1) : UIColor(white: 0, alpha: 0.35)
        dot.bounds = CGRect(x: 0, y: 0, width: 4, height: 4)
        dot.layer.cornerRadius = 2
        dot.isHidden = true
        barGroup.addSubview(dot)
        group.addSubview(barGroup)
    }

    private func placeDot() {
        let mine = info.mine.map { $0.replacingOccurrences(of: "\u{FE0F}", with: "") }
        let index = mine.flatMap { mine in emoji.firstIndex { $0.replacingOccurrences(of: "\u{FE0F}", with: "") == mine } }
        guard let index, emojiViews.indices.contains(index) else { dot.isHidden = true; return }
        dot.isHidden = false
        dot.center = CGPoint(x: emojiViews[index].center.x, y: Size.barHeight - 8.7)
        emojiViews[index].accessibilityValue = "Your reaction"
    }

    private func buildCard() {
        cardShadow.layer.shadowColor = UIColor.black.cgColor
        cardShadow.layer.shadowOpacity = dark ? 0.22 : 0.14
        cardShadow.layer.shadowRadius = 20
        cardShadow.layer.shadowOffset = CGSize(width: 0, height: 6)
        group.addSubview(cardShadow)
        card.layer.cornerRadius = Size.cardRadius
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        // The glass rim along the edge.
        card.layer.borderWidth = 0.5
        card.layer.borderColor = (dark ? UIColor(white: 1, alpha: 0.12) : UIColor(white: 0, alpha: 0.06)).cgColor
        if !plainColors {
            let glass = UIVisualEffectView(effect: UIBlurEffect(style: dark ? .systemThickMaterialDark : .systemThickMaterialLight))
            glass.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            card.addSubview(glass)
        }
        let tint = UIView()
        tint.backgroundColor = dark ? UIColor(red: 48 / 255, green: 51 / 255, blue: 55 / 255, alpha: plainColors ? 1 : 0.72)
                                    : UIColor(white: 1, alpha: plainColors ? 1 : 0.82)
        tint.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        card.addSubview(tint)
        cardShadow.addSubview(card)
        if let time = HoldMenu.heading(info.when, time: info.time) {
            let label = UILabel()
            label.text = time
            label.font = .systemFont(ofSize: 12)
            label.textColor = dark ? UIColor(red: 150 / 255, green: 155 / 255, blue: 166 / 255, alpha: 1) : UIColor(white: 0, alpha: 0.45)
            label.tag = 9
            label.isAccessibilityElement = false
            card.addSubview(label)
        }
        for item in items {
            let row = UIView()
            let light = UIView()
            light.backgroundColor = dark ? UIColor(white: 1, alpha: 0.07) : UIColor(white: 0, alpha: 0.06)
            light.layer.cornerRadius = Size.lightRadius
            light.layer.cornerCurve = .continuous
            light.alpha = 0
            row.addSubview(light)
            let color = item.red ? red : ink
            let icon = UIImageView(image: UIImage(systemName: item.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)))
            icon.tintColor = color
            icon.contentMode = .center
            icon.tag = 1
            row.addSubview(icon)
            let title = UILabel()
            title.text = item.title
            title.font = .systemFont(ofSize: 17)
            title.textColor = color
            title.adjustsFontSizeToFitWidth = true
            title.minimumScaleFactor = 0.8
            title.tag = 2
            row.addSubview(title)
            if item.chevron {
                let chevron = UIImageView(image: UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)))
                chevron.tintColor = color
                chevron.contentMode = .center
                chevron.tag = 3
                row.addSubview(chevron)
            }
            row.isAccessibilityElement = true
            row.accessibilityLabel = item.title
            row.accessibilityTraits = .button
            rows.append(row)
            lights.append(light)
            card.addSubview(row)
        }
    }

    /// Where everything goes once open: the bubble stays where it is if the bar fits above it and the menu
    /// below, and otherwise moves just far enough; a bubble too tall for both is shown smaller.
    private func layoutParts() {
        let area = bounds.inset(by: safe).insetBy(dx: 0, dy: 8)
        let cardHeight = headerHeight + CGFloat(items.count) * Size.rowHeight + Size.cardBottom
        let menuRoom = items.isEmpty ? 0 : Size.gap + cardHeight
        let barRoom = info.react ? Size.barHeight + Size.gap : 0
        let room = area.height - menuRoom - barRoom
        liftScale = min(1, max(0.3, room / place.height))
        let size = CGSize(width: place.width * liftScale, height: place.height * liftScale)
        let x: CGFloat
        if size.width > bounds.width - Size.margin * 2 {
            x = (bounds.width - size.width) / 2
        } else {
            x = info.own ? bounds.width - Size.margin - size.width : Size.margin
        }
        var y = place.minY
        y = min(y, area.maxY - menuRoom - size.height)
        y = max(y, area.minY + barRoom)
        lifted = CGRect(x: x, y: y, width: size.width, height: size.height)
        lift.center = CGPoint(x: lifted.midX, y: lifted.midY)

        let barWidth = min(bounds.width - Size.margin * 2, CGFloat(emoji.count + 1) * 52.3 + Size.barPad * 2)
        let barX = info.own ? bounds.width - Size.margin - barWidth : Size.margin
        barRect = CGRect(x: barX, y: lifted.minY - Size.gap - Size.barHeight, width: barWidth, height: Size.barHeight)
        barGroup.frame = barRect
        pill.frame = barGroup.bounds
        let slot = (barWidth - Size.barPad * 2) / CGFloat(emoji.count + 1)
        for (index, label) in emojiViews.enumerated() {
            label.bounds = CGRect(x: 0, y: 0, width: slot, height: Size.barHeight)
            label.center = CGPoint(x: Size.barPad + slot * (CGFloat(index) + 0.5), y: Size.barHeight / 2)
        }
        plus.bounds = CGRect(x: 0, y: 0, width: slot, height: Size.barHeight)
        plus.center = CGPoint(x: Size.barPad + slot * (CGFloat(emoji.count) + 0.5), y: Size.barHeight / 2)
        placeDot()
        barGroup.isHidden = !info.react

        let cardX = info.own ? bounds.width - Size.margin - Size.cardWidth : Size.margin
        cardRect = CGRect(x: cardX, y: lifted.maxY + Size.gap, width: Size.cardWidth, height: cardHeight)
        cardShadow.frame = cardRect
        card.frame = cardShadow.bounds
        card.subviews.forEach { if $0 is UIVisualEffectView || $0.tag == 0 && !rows.contains($0) { $0.frame = card.bounds } }
        cardShadow.isHidden = items.isEmpty
        if let time = card.viewWithTag(9) {
            time.frame = CGRect(x: 20, y: 9, width: Size.cardWidth - 40, height: 20)
        }
        for (index, row) in rows.enumerated() {
            row.frame = CGRect(x: 0, y: headerHeight + CGFloat(index) * Size.rowHeight, width: Size.cardWidth, height: Size.rowHeight)
            lights[index].frame = CGRect(x: Size.lightInset, y: (Size.rowHeight - Size.lightHeight) / 2,
                                         width: Size.cardWidth - Size.lightInset * 2, height: Size.lightHeight)
            // Icon centred 32 points in, words from 57 (Instagram's).
            row.viewWithTag(1)?.frame = CGRect(x: 18, y: 0, width: 28, height: Size.rowHeight)
            row.viewWithTag(2)?.frame = CGRect(x: 57, y: 0, width: Size.cardWidth - 57 - 30, height: Size.rowHeight)
            row.viewWithTag(3)?.frame = CGRect(x: Size.cardWidth - 32, y: 0, width: 20, height: Size.rowHeight)
        }
    }

    /// Moves a view's anchor point without moving it on screen (its transform must be the identity).
    private static func anchor(_ view: UIView, at point: CGPoint) {
        let size = view.bounds.size
        let old = view.layer.anchorPoint
        view.layer.anchorPoint = point
        view.center = CGPoint(x: view.center.x + (point.x - old.x) * size.width, y: view.center.y + (point.y - old.y) * size.height)
    }

    static func roundedPath(_ rect: CGRect, _ radii: [CGFloat]) -> UIBezierPath {
        let r = (0..<4).map { min(radii.indices.contains($0) ? radii[$0] : 0, min(rect.width, rect.height) / 2) }
        let path = UIBezierPath()
        path.move(to: CGPoint(x: rect.minX + r[0], y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r[1], y: rect.minY))
        path.addArc(withCenter: CGPoint(x: rect.maxX - r[1], y: rect.minY + r[1]), radius: r[1], startAngle: -.pi / 2, endAngle: 0, clockwise: true)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r[2]))
        path.addArc(withCenter: CGPoint(x: rect.maxX - r[2], y: rect.maxY - r[2]), radius: r[2], startAngle: 0, endAngle: .pi / 2, clockwise: true)
        path.addLine(to: CGPoint(x: rect.minX + r[3], y: rect.maxY))
        path.addArc(withCenter: CGPoint(x: rect.minX + r[3], y: rect.maxY - r[3]), radius: r[3], startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r[0]))
        path.addArc(withCenter: CGPoint(x: rect.minX + r[0], y: rect.minY + r[0]), radius: r[0], startAngle: .pi, endAngle: .pi * 1.5, clockwise: true)
        path.close()
        return path
    }

    // MARK: Opening and closing

    /// Where the bar grows from: a point just inside its first emoji, at its bottom (mirrored for your own).
    private var barSeed: CGPoint { CGPoint(x: info.own ? 0.903 : 0.097, y: 1) }

    func open() {
        let leading: CGFloat = info.own ? 1 : 0
        Self.anchor(cardShadow, at: CGPoint(x: leading, y: 0))
        Self.anchor(barGroup, at: barSeed)
        // Start: everything as if the bubble had not moved yet.
        group.transform = CGAffineTransform(translationX: place.midX - lifted.midX, y: place.midY - lifted.midY)
        lift.transform = .identity
        cardShadow.alpha = 0
        barGroup.alpha = 0
        (emojiViews as [UIView] + [plus]).forEach { $0.alpha = 0 }
        dot.alpha = 0
        if !reduceMotion {
            cardShadow.transform = CGAffineTransform(scaleX: 0.2, y: 0.2)
            barGroup.transform = CGAffineTransform(scaleX: 0.2, y: 0.75)
            (emojiViews as [UIView] + [plus]).forEach { $0.transform = CGAffineTransform(scaleX: 0.4, y: 0.4) }
        }

        // The blur, then the veil keeps deepening.
        if plainColors {
            blur.backgroundColor = dark ? UIColor(red: 56 / 255, green: 58 / 255, blue: 62 / 255, alpha: 1) : UIColor(white: 0.93, alpha: 1)
            blur.alpha = 0
            UIView.animate(withDuration: 0.15) { self.blur.alpha = 0.97 }
        } else {
            UIViewPropertyAnimator(duration: 0.11, curve: .easeIn) {
                self.blur.effect = UIBlurEffect(style: self.dark ? .systemMaterialDark : .systemMaterialLight)
            }.startAnimation()
            UIView.animate(withDuration: 0.27, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) { self.veil.alpha = 1 }
        }

        if reduceMotion {
            UIView.animate(withDuration: 0.2) {
                self.group.transform = .identity
                self.lift.transform = CGAffineTransform(scaleX: self.liftScale, y: self.liftScale)
                self.cardShadow.alpha = 1
                self.barGroup.alpha = 1
                self.dot.alpha = 1
                (self.emojiViews as [UIView] + [self.plus]).forEach { $0.alpha = 1 }
            }
            return
        }
        // The bubble sinks in where it is, then everything moves into place together.
        UIView.animate(withDuration: 0.08, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.lift.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }
        let spring = UISpringTimingParameters(mass: 1, stiffness: 692, damping: 47.3, initialVelocity: .zero)
        let mover = UIViewPropertyAnimator(duration: 0.3, timingParameters: spring)
        mover.isUserInteractionEnabled = true
        mover.addAnimations {
            self.group.transform = .identity
            self.lift.transform = CGAffineTransform(scaleX: self.liftScale, y: self.liftScale)
        }
        mover.startAnimation(afterDelay: 0.08)

        UIView.animate(withDuration: 0.34, delay: 0.17, usingSpringWithDamping: 0.78, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
            self.cardShadow.transform = .identity
        }
        UIView.animate(withDuration: 0.06, delay: 0.17, options: [.allowUserInteraction]) { self.cardShadow.alpha = 1 }

        UIView.animate(withDuration: 0.1, delay: 0.23, options: [.curveEaseOut, .allowUserInteraction]) {
            self.barGroup.transform = .identity
        }
        UIView.animate(withDuration: 0.04, delay: 0.23, options: [.allowUserInteraction]) { self.barGroup.alpha = 1 }
        UIView.animate(withDuration: 0.1, delay: 0.3, options: [.allowUserInteraction]) { self.dot.alpha = 1 }
        for (index, view) in (emojiViews as [UIView] + [plus]).enumerated() {
            let delay = 0.233 + Double(index) * 0.016
            UIView.animateKeyframes(withDuration: 0.29, delay: delay, options: [.calculationModeCubic, .allowUserInteraction]) {
                UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.31) {
                    view.transform = CGAffineTransform(scaleX: 1.33, y: 1.33)
                    view.alpha = 1
                }
                UIView.addKeyframe(withRelativeStartTime: 0.31, relativeDuration: 0.69) {
                    view.transform = .identity
                }
            }
        }
    }

    /// Everything goes back into the bubble and the bubble goes home, in about 0.17 s.
    func close(picked: Int? = nil) {
        guard !closing else { return }
        closing = true
        isUserInteractionEnabled = false
        let home = CGAffineTransform(translationX: place.midX - lifted.midX, y: place.midY - lifted.midY)
        if plainColors {
            UIView.animate(withDuration: 0.17) { self.blur.alpha = 0 }
        } else {
            veil.layer.removeAllAnimations()
            veil.alpha = 0.5
            UIView.animate(withDuration: 0.15, delay: 0, options: [.curveLinear]) { self.veil.alpha = 0 }
            UIViewPropertyAnimator(duration: 0.17, curve: .easeIn) { self.blur.effect = nil }.startAnimation()
        }
        UIView.animate(withDuration: 0.07, delay: 0, options: [.curveEaseIn, .beginFromCurrentState]) {
            self.cardShadow.alpha = 0
            if !self.reduceMotion { self.cardShadow.transform = CGAffineTransform(scaleX: 0.6, y: 0.6) }
        }
        // The bar shrinks into the picked emoji, which stays big; without a pick, back into its corner.
        if let picked, emojiViews.indices.contains(picked), barGroup.transform.isIdentity {
            let center = emojiViews[picked].center
            Self.anchor(barGroup, at: CGPoint(x: center.x / max(1, barGroup.bounds.width), y: center.y / max(1, barGroup.bounds.height)))
        }
        UIView.animate(withDuration: picked == nil ? 0.1 : 0.15, delay: 0, options: [.curveEaseIn, .beginFromCurrentState]) {
            self.barGroup.alpha = 0
            if !self.reduceMotion { self.barGroup.transform = CGAffineTransform(scaleX: 0.25, y: 0.25) }
        }
        UIView.animate(withDuration: reduceMotion ? 0.15 : 0.17, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) {
            self.group.transform = self.reduceMotion ? .identity : home
            self.lift.transform = .identity
            if self.reduceMotion { self.group.alpha = 0 }
        } completion: { _ in
            self.onClosed?()
        }
    }

    func replaceEmoji(_ list: [String]) {
        guard !closing, hover == .none, list != emoji, list.count == emoji.count else { return }
        emoji = list
        for (label, symbol) in zip(emojiViews, list) {
            UIView.transition(with: label, duration: 0.15, options: .transitionCrossDissolve) { label.text = symbol }
            label.accessibilityLabel = "React with \(symbol)"
            label.accessibilityValue = nil
        }
        placeDot()
    }

    override func accessibilityPerformEscape() -> Bool {
        close()
        return true
    }

    // MARK: The finger

    /// The finger that opened the menu is still down (firstFinger), or a new one touched the menu.
    func track(_ point: CGPoint, firstFinger: Bool) {
        guard !closing else { return }
        if firstFinger {
            if let first = firstPoint {
                if hypot(point.x - first.x, point.y - first.y) > 8 { fingerMoved = true }
            } else {
                firstPoint = point
            }
        }
        setHover(hoverAt(point))
    }

    func release(_ point: CGPoint, firstFinger: Bool) {
        guard !closing else { return }
        let at = hoverAt(point)
        // The finger that opened the menu picks only if it slid there; lifted in place, the menu stays.
        if firstFinger && !fingerMoved {
            setHover(.none)
            return
        }
        pick(at)
    }

    func lostFinger() {
        setHover(.none)
    }

    private func pick(_ at: Hover) {
        switch at {
        case .emoji(let index):
            if index < emoji.count {
                if RuleStore.shared.haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                onPick?(.react(emoji[index]))
                close(picked: index)
            } else {
                onPick?(.choose)
                close()
            }
        case .row(let index):
            setHover(.row(index))
            onPick?(items[index].pick)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self.close() }
        case .none:
            setHover(.none)
        }
    }

    private func hoverAt(_ point: CGPoint) -> Hover {
        if info.react {
            // Generous above and below: a finger coming up from the bubble reaches the bar early.
            let band = barRect.insetBy(dx: -8, dy: -26)
            if band.contains(point) {
                let slot = (barRect.width - Size.barPad * 2) / CGFloat(emoji.count + 1)
                let index = Int(((point.x - barRect.minX - Size.barPad) / slot).rounded(.down))
                return .emoji(max(0, min(emoji.count, index)))
            }
        }
        if !items.isEmpty, cardRect.insetBy(dx: -6, dy: 0).contains(point) {
            let index = Int(((point.y - cardRect.minY - headerHeight) / Size.rowHeight).rounded(.down))
            if index < 0 { return .none }
            return .row(min(items.count - 1, index))
        }
        return .none
    }

    private func setHover(_ new: Hover) {
        guard new != hover else { return }
        let old = hover
        hover = new
        if new != .none && RuleStore.shared.haptics {
            tick.selectionChanged()
            tick.prepare()
        }
        // Rows light up at once, as iOS's own menus do.
        for (index, light) in lights.enumerated() {
            light.alpha = new == .row(index) ? 1 : 0
        }
        var touched = false
        if case .emoji = old { touched = true }
        if case .emoji = new { touched = true }
        guard touched else { return }
        var focus: Int?
        if case .emoji(let index) = new { focus = index }
        UIView.animate(withDuration: 0.12, delay: 0, options: [.beginFromCurrentState, .curveEaseOut, .allowUserInteraction]) {
            for (index, view) in (self.emojiViews as [UIView] + [self.plus]).enumerated() {
                if let focus, index == focus, !self.reduceMotion {
                    // 1.9 times, bottom 4 points up: the glyph is 32 tall, so its centre rises 0.45 * 32 + 4.
                    view.transform = CGAffineTransform(translationX: 0, y: -18.4).scaledBy(x: 1.9, y: 1.9)
                } else {
                    view.transform = .identity
                }
            }
        }
    }

    /// Touches after the menu opened: slide and let go to pick, or tap outside to close.
    @objc private func finger(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: self)
        switch gesture.state {
        case .began:
            tapStart = point
            track(point, firstFinger: false)
        case .changed:
            track(point, firstFinger: false)
        case .ended:
            let at = hoverAt(point)
            if at == .none {
                if let start = tapStart, hypot(point.x - start.x, point.y - start.y) < 12 { close() } else { setHover(.none) }
            } else {
                pick(at)
            }
            tapStart = nil
        case .cancelled, .failed:
            setHover(.none)
            tapStart = nil
        default:
            break
        }
    }

    #if DEBUG
    func debugHover(emoji index: Int) {
        setHover(.emoji(index))
    }
    #endif
}
