import XCTest

/// Real finger gestures in the simulator: pulls, edge swipes, scrolling.
/// A script inside the page cannot do these, and they are where most of Unhooked's bugs have been.
///
/// The tests do not judge anything themselves. They perform the gestures, the app writes what it saw
/// to a log file (its "-eventLog" testing aid), and pictures are saved next to it in /tmp/unhooked-ui.
/// Run them with tests/ui/run.sh, which prints the logs afterwards.
///
/// Most tests use small pages of our own (tests/ui/pages) shown under an Instagram address, so the
/// layout is known and nothing in the account is touched. Only the feed tests open the real feed.
final class GestureTests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.panagisxydis.unhooked")
    private let out = "/tmp/unhooked-ui"
    private var pages: String { ProcessInfo.processInfo.environment["UNHOOKED_PAGES"] ?? "/tmp/unhooked-ui-pages" }

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
    }

    // MARK: Helpers

    private func launch(_ name: String, page: String? = nil, path: String = "/", extra: [String] = [], wait: UInt32 = 3) {
        let log = "\(out)/\(name).log"
        try? FileManager.default.removeItem(atPath: log)
        var arguments = ["-skipIntro", "YES", "-eventLog", log] + extra
        if let page { arguments += ["-testPage", "\(pages)/\(page)", "-testPath", path] }
        app.launchArguments = arguments
        app.launch()
        sleep(wait)
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    /// Saves a picture of the screen. With `barOnly`, just the bottom strip with the bar is kept,
    /// for screens whose content is nobody's business (the messages list).
    private func shot(_ name: String, barOnly: Bool = false) {
        var image = XCUIScreen.main.screenshot().image
        if barOnly, let cg = image.cgImage {
            let strip = CGRect(x: 0, y: Int(Double(cg.height) * 0.88), width: cg.width, height: Int(Double(cg.height) * 0.12))
            if let cut = cg.cropping(to: strip) { image = UIImage(cgImage: cut) }
        }
        try? image.pngData()?.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
    }

    /// Finger down at `from`, drag to `to`, keep it there for `hold` seconds, lift.
    /// With `picture`, a screenshot is taken while the finger is still down.
    private func drag(from: (CGFloat, CGFloat), to: (CGFloat, CGFloat), hold: TimeInterval = 0.1, picture: String? = nil) {
        if let picture {
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.0) { self.shot(picture) }
        }
        point(from.0, from.1).press(forDuration: 0.05, thenDragTo: point(to.0, to.1),
                                    withVelocity: 600, thenHoldForDuration: picture == nil ? hold : max(hold, 1.6))
        usleep(600_000)
    }

    // MARK: Pull down to reload, on known layouts

    func testPullPlainPage() {
        launch("pull-plain", page: "plain.html", path: "/someone/")
        drag(from: (0.5, 0.25), to: (0.5, 0.45))                               // small tug: nothing
        drag(from: (0.5, 0.25), to: (0.5, 0.9), picture: "pull-plain-held")    // long pull: reload
        shot("pull-plain-after")
    }

    func testPullBareMode() {
        // Bare mode has no page script, so nothing says where a pull is allowed. It must still reload.
        launch("pull-bare", page: "plain.html", path: "/someone/", extra: ["-extra.bareMode", "YES"])
        drag(from: (0.5, 0.25), to: (0.5, 0.9))
    }

    func testPullUnderPhoto() {
        launch("pull-photo", page: "overlay.html", path: "/someone/")
        drag(from: (0.5, 0.3), to: (0.5, 0.9), picture: "pull-photo-held")     // must NOT reload
    }

    func testPullInChat() {
        launch("pull-chat", page: "plain.html", path: "/direct/t/1/")
        drag(from: (0.5, 0.3), to: (0.5, 0.9))                                 // must NOT reload
    }

    func testPullOnSheet() {
        launch("pull-sheet", page: "sheet.html", path: "/")
        drag(from: (0.5, 0.6), to: (0.5, 0.95))                                // on the sheet: must NOT reload
        sleep(2)
        drag(from: (0.5, 0.15), to: (0.5, 0.8))                                // on the page above it: reload
    }

    func testPullMessagesList() {
        launch("pull-inbox", page: "inbox.html", path: "/direct/inbox/")
        drag(from: (0.5, 0.3), to: (0.5, 0.42))                                // small tug: nothing
        drag(from: (0.5, 0.25), to: (0.5, 0.8), picture: "pull-inbox-held")    // long pull: reload
        sleep(2)
        drag(from: (0.5, 0.7), to: (0.5, 0.3))                                 // scroll the list up a bit
        drag(from: (0.5, 0.3), to: (0.5, 0.6))                                 // and back down: just scrolling, no reload
        shot("pull-inbox-after")
    }

    // MARK: Scrolling a list inside a page that cannot slide (the layout of a chat)

    func testChatScroll() {
        launch("chat", page: "chat.html", path: "/direct/t/1/")
        // The list starts at its bottom. Scroll back through it, then forward again.
        for _ in 1...3 { drag(from: (0.5, 0.35), to: (0.5, 0.7)) }
        for _ in 1...3 { drag(from: (0.5, 0.7), to: (0.5, 0.35)) }
        // Push against the end three times (nothing more to show), then go back the other way.
        // This is the classic way to make a list inside a web page stop answering.
        for _ in 1...3 { point(0.5, 0.7).press(forDuration: 0.03, thenDragTo: point(0.5, 0.3), withVelocity: 2500, thenHoldForDuration: 0) }
        drag(from: (0.5, 0.35), to: (0.5, 0.7))
        drag(from: (0.5, 0.35), to: (0.5, 0.7))
        // Drag on the title bar, which does not scroll, then on the list straight after.
        point(0.5, 0.1).press(forDuration: 0.03, thenDragTo: point(0.5, 0.5), withVelocity: 2500, thenHoldForDuration: 0)
        drag(from: (0.5, 0.7), to: (0.5, 0.35))
        // Keyboard up, scroll, keyboard still up.
        point(0.5, 0.93).tap()
        sleep(2)
        shot("chat-keyboard")
        drag(from: (0.5, 0.2), to: (0.5, 0.4))
        drag(from: (0.5, 0.4), to: (0.5, 0.2))
        shot("chat-end")
    }

    /// The bug from the phone (7 Dec): in a chat, the whole page takes the finger and bounces,
    /// and the list of messages does not move. The page here fits the screen exactly, like a chat.
    func testChatScrollCapture() {
        launch("chat2", page: "chat2.html", path: "/direct/t/2/")
        func flick(_ fromY: CGFloat, _ toY: CGFloat) {
            point(0.5, fromY).press(forDuration: 0.02, thenDragTo: point(0.5, toY), withVelocity: 2500, thenHoldForDuration: 0)
        }
        // The list is at its end. Push against the end, then at once try to go back up, several times.
        for _ in 1...3 { flick(0.7, 0.35) }
        for _ in 1...4 { flick(0.35, 0.7) }
        // Drag on the title bar (not part of the list), then at once on the list.
        flick(0.08, 0.4)
        for _ in 1...3 { flick(0.7, 0.4) }
        sleep(2)
        drag(from: (0.5, 0.4), to: (0.5, 0.7))
    }

    // MARK: The real feed

    func testFeedScrollAndPull() {
        launch("feed", wait: 8)
        shot("feed-0-start")
        // One pull at the top (one reload, no more: this is the real site).
        drag(from: (0.5, 0.3), to: (0.5, 0.9), picture: "feed-1-pull-held")
        sleep(6)
        shot("feed-2-after-pull")
        for index in 1...8 {
            drag(from: (0.5, 0.7), to: (0.5, 0.3))
            if index % 4 == 0 { shot("feed-3-down\(index)") }
        }
        for _ in 1...3 { drag(from: (0.5, 0.3), to: (0.5, 0.7)) }
        shot("feed-4-up")
    }

    /// Hard, fast flings up and down the real feed, with the page script's own detector switched on.
    /// It writes a "feed: jump/shake/blank ..." line to the log whenever a post moves by itself.
    func testFeedHardFlings() {
        launch("flings", extra: ["-extra.scrollReadout", "YES"], wait: 8)
        func flick(_ fromY: CGFloat, _ toY: CGFloat) {
            point(0.5, fromY).press(forDuration: 0.01, thenDragTo: point(0.5, toY), withVelocity: 6000, thenHoldForDuration: 0)
        }
        for _ in 1...10 { flick(0.8, 0.2) }
        shot("flings-1-down")
        for _ in 1...4 { flick(0.3, 0.7) }
        // Small nudges upwards, the other way the vibrating was reported.
        for _ in 1...6 { drag(from: (0.5, 0.45), to: (0.5, 0.55), hold: 0) }
        shot("flings-2-nudged")
        for _ in 1...6 { flick(0.8, 0.2); flick(0.3, 0.6) }
        shot("flings-3-end")
    }

    /// The same with every optional switch on, as on W's phone on 7 Dec (ads, feed videos, stories, counts).
    /// That combination made posts jump by one post's height, over and over.
    func testFeedAllSwitchesOn() {
        launch("allon", extra: ["-extra.scrollReadout", "YES", "-block.ads", "YES", "-block.feedVideos", "YES",
                                "-block.stories", "YES", "-block.counts", "YES"], wait: 8)
        for _ in 1...10 { drag(from: (0.5, 0.7), to: (0.5, 0.3), hold: 0) }
        shot("allon-1-down")
        for _ in 1...5 { drag(from: (0.5, 0.35), to: (0.5, 0.65), hold: 0) }
        for _ in 1...6 { drag(from: (0.5, 0.7), to: (0.5, 0.3), hold: 0) }
        shot("allon-2-end")
    }

    /// Unhooked's own bottom bar: every button, including out of the messages list, where Instagram has no bar.
    /// The messages list is only passed through. No chat is opened and only the bar strip is pictured there.
    func testOwnBottomBar() {
        launch("bar", wait: 8)
        shot("bar-0-feed")
        app.buttons["Search"].tap()
        usleep(120_000)
        shot("bar-1-search-at-once", barOnly: true)
        sleep(3)
        shot("bar-2-search")
        app.buttons["Messages"].tap()
        sleep(4)
        shot("bar-3-messages", barOnly: true)
        app.buttons["Home"].tap()
        sleep(4)
        shot("bar-4-home-from-messages")
        app.buttons["Profile"].tap()
        sleep(4)
        shot("bar-5-profile")
        app.buttons["Unhooked settings"].tap()
        sleep(2)
        shot("bar-6-settings")
    }

    /// The bar between pages: it must not blink on the way out of the messages list, and the right
    /// button must be filled in after a swipe back. Only the bar strip is pictured.
    func testBarTransitions() {
        launch("bar2", wait: 8)
        app.buttons["Messages"].tap()
        sleep(4)
        DebugMark.write("swipe out of the messages list")
        drag(from: (0.0, 0.5), to: (0.7, 0.5))
        sleep(2)
        shot("bar2-1-after-swipe", barOnly: true)
        app.buttons["Messages"].tap()
        sleep(4)
        DebugMark.write("tap Home in the messages list")
        app.buttons["Home"].tap()
        usleep(200_000)
        shot("bar2-2-home-at-once", barOnly: true)
        sleep(3)
        app.buttons["Messages"].tap()
        sleep(4)
        DebugMark.write("tap Search in the messages list")
        app.buttons["Search"].tap()
        sleep(3)
        shot("bar2-3-search")
    }

    func testSwipeBack() {
        launch("swipe", wait: 8)
        app.buttons["Search"].tap()
        sleep(3)
        shot("swipe-0-search")
        drag(from: (0.0, 0.5), to: (0.6, 0.5), picture: "swipe-1-held")
        usleep(150_000)
        shot("swipe-2-just-after")
        sleep(1)
        shot("swipe-3-settled")
        // Straight after a swipe back, does the feed scroll?
        drag(from: (0.5, 0.7), to: (0.5, 0.3))
        shot("swipe-4-scrolled")
    }

    // MARK: Haptics and settings

    /// The taps in the hand. A stand-in post: its heart is tapped twice (like, unlike), then the photo is
    /// double tapped (like). The app logs each tap it was asked to give.
    func testHaptics() {
        launch("haptics", page: "like.html", path: "/", wait: 3)
        point(0.2, 0.52).tap()
        sleep(1)
        point(0.2, 0.52).tap()
        sleep(1)
        point(0.5, 0.22).doubleTap()
        sleep(2)
        shot("haptics-1-after")
    }

    /// Swipe to reply, on a stand-in chat. A message from someone else is slid right and held (picture),
    /// then let go: the reply starts. A short slide does nothing. One of your own is slid left.
    /// Up and down still scrolls the list.
    func testSwipeReply() {
        DebugMark.path = "\(out)/reply.log"
        launch("reply", page: "reply.html", path: "/direct/t/123/", wait: 3)
        DebugMark.write("slide a received message right, hold, let go")
        drag(from: (0.30, 0.185), to: (0.62, 0.185), picture: "reply-1-held")
        sleep(1)
        shot("reply-2-replying")
        DebugMark.write("short slide")
        drag(from: (0.30, 0.368), to: (0.36, 0.368))
        DebugMark.write("slide one of your own left")
        drag(from: (0.80, 0.277), to: (0.45, 0.277))
        sleep(1)
        shot("reply-3-own")
        DebugMark.write("scroll the list")
        drag(from: (0.5, 0.60), to: (0.5, 0.30))
        shot("reply-4-scrolled")
    }

    /// The keyboard in a chat, on a stand-in for the messages list and a chat (tests/ui/pages/dm.html):
    /// the bar leaves in step with the list, the page ends at the keyboard, dragging the messages down
    /// into the keyboard or flicking the message box down puts it away, and it leaves with a swipe back.
    func testKeyboard() {
        DebugMark.path = "\(out)/keyboard.log"
        launch("keyboard", page: "dm.html", path: "/direct/inbox/", extra: ["-testHistory", "YES", "-softKeyboard", "YES"], wait: 4)
        shot("kb-0-list")
        DebugMark.write("tap a chat in the list")
        point(0.5, 0.30).tap()
        usleep(120_000)
        shot("kb-1-just-tapped")
        sleep(1)
        shot("kb-2-chat")
        DebugMark.write("tap the message box")
        point(0.4, 0.925).tap()
        sleep(2)
        shot("kb-3-keyboard-up")
        DebugMark.write("drag the messages down into the keyboard")
        drag(from: (0.5, 0.35), to: (0.5, 0.80), picture: "kb-4-dragging")
        sleep(1)
        shot("kb-5-after-drag")
        DebugMark.write("tap the message box again")
        point(0.4, 0.925).tap()
        sleep(2)
        shot("kb-6-keyboard-again")
        DebugMark.write("flick the message box down")
        drag(from: (0.4, 0.555), to: (0.4, 0.68))
        sleep(1)
        shot("kb-7-after-flick")
        DebugMark.write("tap the message box, then start a swipe back and call it off")
        point(0.4, 0.925).tap()
        sleep(2)
        drag(from: (0.0, 0.3), to: (0.25, 0.3), picture: "kb-8a-short-swipe-held")
        sleep(1)
        shot("kb-8b-called-off")
        DebugMark.write("swipe back out of the chat")
        drag(from: (0.0, 0.3), to: (0.6, 0.3), picture: "kb-8-swipe-held")
        usleep(150_000)
        shot("kb-9-just-after")
        sleep(1)
        shot("kb-10-list-again")
        DebugMark.write("tap the search box in the list, where the bar is showing")
        point(0.75, 0.095).tap()
        sleep(2)
        shot("kb-11-search-keyboard")
        DebugMark.write("drag the list down into the keyboard")
        drag(from: (0.5, 0.30), to: (0.5, 0.85))
        sleep(1)
        shot("kb-12-search-after")
    }

    /// Settings: the Lab and About are screens of their own, and calls are a switch in the Lab.
    func testSettingsScreens() {
        launch("settings", page: "plain.html", path: "/", extra: ["-openSettings", "YES"], wait: 3)
        shot("settings-0-main")
        func open(_ name: String, picture: String) {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.tap()
            sleep(1)
            shot(picture)
        }
        func back() {
            app.navigationBars.buttons.firstMatch.tap()
            sleep(1)
        }
        open("Feed", picture: "settings-1-feed")
        back()
        open("Reels", picture: "settings-2-reels")
        back()
        open("Time limits", picture: "settings-3-limits")
        back()
        open("Look and feel", picture: "settings-4-look")
        back()
        open("Lab", picture: "settings-5-lab")
        back()
        open("About Unhooked", picture: "settings-6-about")
        app.swipeUp()
        sleep(1)
        shot("settings-7-about-lower")
    }

    // MARK: Focus

    /// Daily limit and break reminder, on a stand-in page with pretend usage.
    /// 1000 seconds used against a 15 minute limit: the limit screen shows. "5 more minutes" lifts it.
    /// Then 700 seconds in one go with a reminder every 10 minutes: the break line shows.
    func testFocus() {
        DebugMark.path = "\(out)/focus.log"
        launch("focus", page: "plain.html", path: "/", extra: ["-extra.dailyLimit", "15", "-debugUsage", "1000", "-limit.extraDay", "none"], wait: 2)
        let more = app.buttons["5 more minutes"].firstMatch
        DebugMark.write("limit screen shown=\(more.waitForExistence(timeout: 25))")
        shot("focus-1-limit")
        more.tap()
        sleep(1)
        DebugMark.write("limit screen gone after 5 more minutes=\(!more.exists)")
        launch("focus-break", page: "plain.html", path: "/", extra: ["-extra.breakEvery", "10", "-debugSitting", "700"], wait: 2)
        let notice = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Break reminder'")).firstMatch
        DebugMark.path = "\(out)/focus-break.log"
        DebugMark.write("break line shown=\(notice.waitForExistence(timeout: 25))")
        shot("focus-2-break")
    }

    /// Messages only, on the real site: the app opens on the messages list, the bar has no Home and no Search,
    /// and the feed's address leads back to the messages. Only the bar strip is pictured.
    func testMessagesOnly() {
        DebugMark.path = "\(out)/messages-only.log"
        launch("messages-only", extra: ["-extra.messagesOnly", "YES"], wait: 10)
        shot("messages-only-1-bar", barOnly: true)
        DebugMark.write("home button=\(app.buttons["Home"].exists) search button=\(app.buttons["Search"].exists) messages button=\(app.buttons["Messages"].exists)")
        if app.buttons["Profile"].exists {
            app.buttons["Profile"].tap()
            sleep(5)
            shot("messages-only-2-profile", barOnly: true)
            app.buttons["Messages"].tap()
            sleep(4)
        }
    }

    // MARK: Calls

    /// Calling out of a chat. Both pages are our own stand-ins: nobody is rung and no chat is opened.
    /// Call button in the chat -> "Audio call" -> the unseen copy presses the call button -> call window shows.
    func testCallOut() {
        DebugMark.path = "\(out)/call-out.log"
        launch("call-out", page: "chat.html", path: "/direct/t/123/", extra: ["-deskPage", "\(pages)/desk.html", "-extra.callsBeta", "YES"], wait: 4)
        let call = app.webViews.buttons["Call"].firstMatch
        DebugMark.write("call button found=\(call.waitForExistence(timeout: 5))")
        call.tap()
        sleep(1)
        shot("call-out-1-menu")
        app.buttons["Audio call"].firstMatch.tap()
        usleep(700_000)
        shot("call-out-2-starting")
        // Unhooked's own call screen: its End button shows once the stand-in call is "on".
        let end = app.buttons["End"].firstMatch
        DebugMark.write("own call screen shown=\(end.waitForExistence(timeout: 10))")
        shot("call-out-3-own-screen")
        app.buttons["Mute"].firstMatch.tap()
        sleep(1)
        shot("call-out-4-muted")
        DebugMark.write("mute shows as muted=\(app.buttons["Unmute"].firstMatch.exists)")
        app.buttons["Instagram call page"].firstMatch.tap()
        sleep(1)
        shot("call-out-5-instagram-page")
        app.buttons["Unhooked call screen"].firstMatch.tap()
        sleep(1)
        end.tap()
        sleep(2)
        shot("call-out-6-closed")
        DebugMark.write("call screen gone=\(!end.exists)")
    }

    /// An incoming call, again with our own stand-in page. The ring shows Unhooked's own screen.
    /// First it is declined, then (the stand-in rings again after a restart) joined.
    func testCallIn() {
        DebugMark.path = "\(out)/call-in.log"
        launch("call-in", page: "plain.html", path: "/", extra: ["-deskPage", "\(pages)/desk.html", "-extra.callsBeta", "YES", "-deskRing", "YES"], wait: 2)
        let decline = app.buttons["Decline"].firstMatch
        DebugMark.write("ring screen shown=\(decline.waitForExistence(timeout: 15))")
        shot("call-in-1-ringing")
        decline.tap()
        sleep(2)
        shot("call-in-2-declined")
        DebugMark.path = "\(out)/call-in-join.log"
        launch("call-in-join", page: "plain.html", path: "/", extra: ["-deskPage", "\(pages)/desk.html", "-extra.callsBeta", "YES", "-deskRing", "YES"], wait: 2)
        let join = app.buttons["Join"].firstMatch
        DebugMark.write("ring screen shown=\(join.waitForExistence(timeout: 15))")
        join.tap()
        let end = app.buttons["End"].firstMatch
        DebugMark.write("own call screen shown=\(end.waitForExistence(timeout: 10))")
        shot("call-in-3-own-screen")
        end.tap()
        sleep(2)
        DebugMark.write("call screen gone=\(!end.exists)")
    }

    /// The real thing, as far as it can be checked without a call: the unseen copy opens Instagram's
    /// computer site, stays logged in, and Instagram has calling switched on for it. Only the bar is pictured.
    func testCallCopyReal() {
        launch("call-real", extra: ["-extra.callsBeta", "YES"], wait: 24)
        shot("call-real-bar", barOnly: true)
    }
}

/// Writes a line into the app's event log from the test's side, so the log reads as a story.
enum DebugMark {
    static var path = "/tmp/unhooked-ui/bar2.log"
    static func write(_ text: String) {
        guard let data = ("        -- " + text + "\n").data(using: .utf8) else { return }
        if let handle = FileHandle(forWritingAtPath: path) {
            handle.seekToEndOfFile(); handle.write(data); try? handle.close()
        }
    }
}
