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
    private let app = XCUIApplication(bundleIdentifier: ProcessInfo.processInfo.environment["UNHOOKED_APP_ID"] ?? "com.panagisxydis.unhooked")
    private let out = ProcessInfo.processInfo.environment["UNHOOKED_UI_OUT"] ?? "/tmp/unhooked-ui"
    private var pages: String { ProcessInfo.processInfo.environment["UNHOOKED_PAGES"] ?? "/tmp/unhooked-ui-pages" }

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
    }

    // MARK: Helpers

    private func launch(_ name: String, page: String? = nil, path: String = "/", extra: [String] = [], wait: UInt32 = 3) {
        let log = "\(out)/\(name).log"
        try? Data().write(to: URL(fileURLWithPath: log))
        var arguments = ["-skipIntro", "YES", "-eventLog", log] + extra
        // Which swipe back is in use is said outright, so that a test does not depend on what an
        // earlier one left in the app's settings. "-storedSwipe" leaves it to the settings.
        if let index = arguments.firstIndex(of: "-storedSwipe") {
            arguments.remove(at: index)
        } else if !arguments.contains("-extra.systemSwipe") {
            arguments += ["-extra.systemSwipe", "NO"]
        }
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
    private func drag(from: (CGFloat, CGFloat), to: (CGFloat, CGFloat), hold: TimeInterval = 0.1,
                      picture: String? = nil, velocity: XCUIGestureVelocity = 600) {
        if let picture {
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.0) { self.shot(picture) }
        }
        point(from.0, from.1).press(forDuration: 0.05, thenDragTo: point(to.0, to.1),
                                    withVelocity: velocity, thenHoldForDuration: picture == nil ? hold : max(hold, 1.6))
        usleep(600_000)
    }

    /// A swipe back almost across the screen, finger still moving when it lifts. The system's swipe
    /// (Settings > Lab, "iPhone's own swipe back") decides for itself when a swipe counts, and in
    /// the simulator it calls shorter ones off about every other time, with the keyboard up.
    private func flickBack(y: CGFloat = 0.3) {
        point(0.0, y).press(forDuration: 0.05, thenDragTo: point(0.9, y), withVelocity: 600, thenHoldForDuration: 0)
    }

    /// A few pictures in a row, as fast as they can be taken: to catch a flash of the wrong thing.
    private func burst(_ name: String, count: Int = 4) {
        for index in 1...count { shot("\(name)-\(index)") }
    }

    private let systemSwipe = ["-extra.systemSwipe", "YES"]

    private var fixtureInboxRow: XCUIElement {
        app.webViews.firstMatch.descendants(matching: .any)["Chat 3"].firstMatch
    }

    /// Wait for the local inbox and its replacement chat to finish drawing before sending gestures.
    private func openFixtureChat() -> XCUIElement? {
        let row = fixtureInboxRow
        guard row.waitForExistence(timeout: 20) else {
            XCTFail("The local inbox did not load")
            return nil
        }
        row.tap()
        let lastMessage = app.webViews.firstMatch.descendants(matching: .any)["Message 40"].firstMatch
        guard lastMessage.waitForExistence(timeout: 8) else {
            XCTFail("The fixture did not open its chat")
            return nil
        }
        return lastMessage
    }

    func testLiveListGeometry() throws {
        launch("live-list", page: "live-list.html", path: "/direct/t/123/", wait: 4)
        shot("live-list-oldest")
        app.staticTexts["Live list"].firstMatch.tap()
        sleep(1)
        shot("live-list-short")
        app.staticTexts["Live list"].firstMatch.tap()
        sleep(1)
        shot("live-list-full")
        let log = try String(contentsOfFile: "\(out)/live-list.log", encoding: .utf8)
        XCTAssertTrue(log.contains("oldest without spacer=-328"))
        XCTAssertTrue(log.contains("oldest with spacer=0"))
        XCTAssertTrue(log.contains("row movement=328 offset=240"))
    }

    func testPageScanAudit() throws {
        launch("scan-audit", page: "scan-audit.html", path: "/direct/inbox/",
               extra: ["-extra.ownBar", "YES", "-testHistory", "YES"], wait: 15)
        let log = try String(contentsOfFile: "\(out)/scan-audit.log", encoding: .utf8)
        XCTAssertTrue(log.contains("audit finished"))
        XCTAssertTrue(log.contains("bar hidden before paint=true"))
        XCTAssertTrue(log.contains("late banner hidden=true"))
        shot("scan-audit")
    }

    func testPageWatchdog() {
        let log = URL(fileURLWithPath: "\(out)/page-watchdog.log")
        launch("page-watchdog", page: "page-watchdog.html", path: "/watchdog/", extra: ["-watchPageTrace", "YES"], wait: 0)
        guard logContains("PAGE PROBE OK: 0 chars, 1 media", in: log, within: 35) else {
            XCTFail("The watchdog did not report the painted fixture")
            return
        }
        shot("page-watchdog-1-painted")
        point(0.5, 0.54).tap()
        XCTAssertTrue(logContains("PAGE DID NOT ANSWER in 4 s", in: log, within: 24))
        XCTAssertTrue(logContains("PAGE PROBE ANSWERED LATE: 0 chars, 0 media", in: log, within: 12))
        XCTAssertTrue(logContains("PAGE LOOKS EMPTY: 0 chars, 0 media", in: log, within: 3))
        shot("page-watchdog-2-blank")
    }

    private func logContains(_ line: String, in log: URL, within seconds: TimeInterval) -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + seconds
        repeat {
            if let text = try? String(contentsOf: log, encoding: .utf8), text.contains(line) { return true }
            usleep(100_000)
        } while ProcessInfo.processInfo.systemUptime < deadline
        return false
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
    /// The Liquid Glass bar (Lab, iOS 26+) on the local messages list, so every phone size can be pictured
    /// without logging in. Only the picture and the bar's buttons are checked.
    func testGlassBarFixture() {
        launch("glass-fixture", page: "dm.html", path: "/direct/inbox/",
               extra: ["-extra.ownBar", "YES", "-extra.glassBar", "YES", "-testHistory", "YES"], wait: 4)
        XCTAssertTrue(app.buttons["Messages"].waitForExistence(timeout: 25))
        XCTAssertTrue(app.buttons["Home"].exists)
        shot("glass-fixture")
    }

    /// Glass bar, out of a chat by a swipe: the bar must already be in the messages list that slides in,
    /// not fade in after. Pictures: half way through the swipe, and right after it.
    func testGlassBarSwipeBack() {
        launch("glass-swipe", page: "dm.html", path: "/direct/inbox/",
               extra: ["-extra.ownBar", "YES", "-extra.glassBar", "YES", "-testHistory", "YES"], wait: 4)
        XCTAssertTrue(app.buttons["Messages"].waitForExistence(timeout: 25))
        shot("glass-swipe-0-list")
        guard openFixtureChat() != nil else { return }
        usleep(800_000)
        shot("glass-swipe-1-chat")
        let bar = app.buttons["Messages"]
        XCTAssertFalse(bar.exists && bar.isHittable, "The bar is still in front of the chat")
        drag(from: (0.0, 0.5), to: (0.5, 0.5), picture: "glass-swipe-2-half")
        flickBack(y: 0.5)
        shot("glass-swipe-3-back")
        XCTAssertTrue(fixtureInboxRow.waitForExistence(timeout: 5))
        sleep(1)
        shot("glass-swipe-4-settled")
    }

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

    /// A tap on Messages and a swipe straight back to the feed: Home must be the button filled in, at
    /// once and for good. (The page's word about the feed arrived within the moment after the tap in
    /// which it is not shown, and was dropped. Messages stayed filled in.) Only the bar strip is pictured.
    func testBarQuickBack() { barQuickBackRun("barq", system: false) }
    func testBarQuickBackSystem() { barQuickBackRun("barqs", system: true) }

    private func barQuickBackRun(_ p: String, system: Bool) {
        DebugMark.path = "\(out)/\(p).log"
        launch(p, extra: system ? systemSwipe : [], wait: 8)
        for round in 1...2 {
            DebugMark.write("tap Messages, and as soon as the list is there swipe back")
            app.buttons["Messages"].tap()
            usleep(round == 1 ? 900_000 : 1_500_000)
            flickBack(y: 0.5)
            for index in 1...3 { shot("\(p)-\(round)-after-\(index)", barOnly: true) }
            sleep(3)
            shot("\(p)-\(round)-settled", barOnly: true)
        }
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

    func testSwipeBack() { swipeBackRun("swipe", system: false) }

    /// The same with the system's swipe (Settings > Lab, "iPhone's own swipe back").
    func testSwipeBackSystem() { swipeBackRun("swipes", system: true) }

    func testFixtureSwipeBackApp() { fixtureSwipeBack("fixture-swipe-app", system: false) }
    func testFixtureSwipeBackSystem() { fixtureSwipeBack("fixture-swipe-system", system: true) }

    func testDelayedInboxBack() {
        let name = "delayed-inbox"
        launch(name, page: "dm.html", path: "/direct/inbox/?delayed=1", extra: ["-testHistory", "YES"])
        for trial in 1...10 {
            guard let message = openFixtureChat() else { return }
            if trial <= 5 {
                drag(from: (0, 0.3), to: (0.20, 0.3))
                XCTAssertTrue(message.exists)
            }
            flickBack()
            if trial == 1 { burst(name, count: 5) }
            XCTAssertTrue(fixtureInboxRow.waitForExistence(timeout: 5))
        }
        shot("\(name)-final")
        let log = try? String(contentsOfFile: "\(out)/\(name).log", encoding: .utf8)
        let returns = (log ?? "").components(separatedBy: "page: address went back").dropFirst()
        XCTAssertEqual(returns.count, 10)
        for entry in returns {
            let events = entry.components(separatedBy: "back picture fading")
            XCTAssertEqual(events.count, 2)
            XCTAssertTrue(events[0].contains("page: list drawn"), "Revealed the blank inbox")
        }
    }

    private func fixtureSwipeBack(_ name: String, system: Bool) {
        launch(name, page: "dm.html", path: "/direct/inbox/", extra: ["-testHistory", "YES"] + (system ? systemSwipe : []))
        guard let message = openFixtureChat() else { return }

        drag(from: (0.0, 0.3), to: (0.20, 0.3), picture: "\(name)-1-held")
        if message.exists {
            shot("\(name)-2-short-cancelled")
        } else {
            // The system can complete a short swipe. Reopen the chat to measure the flick separately.
            XCTAssertTrue(system, "The app's own swipe should cancel a short drag")
            XCTAssertTrue(fixtureInboxRow.waitForExistence(timeout: 5))
            shot("\(name)-2-short-completed")
            guard openFixtureChat() != nil else { return }
        }

        flickBack()
        burst("\(name)-3-after-flick", count: 3)
        XCTAssertTrue(fixtureInboxRow.waitForExistence(timeout: 5))
        shot("\(name)-4-settled")
    }

    private func swipeBackRun(_ p: String, system: Bool) {
        DebugMark.path = "\(out)/\(p).log"
        launch(p, extra: system ? systemSwipe : [], wait: 8)
        app.buttons["Search"].tap()
        sleep(3)
        shot("\(p)-0-search")
        drag(from: (0.0, 0.5), to: (0.6, 0.5), picture: "\(p)-1-held")
        usleep(150_000)
        shot("\(p)-2-just-after")
        sleep(1)
        shot("\(p)-3-settled")
        if system {
            DebugMark.write("quick swipe back, finger still moving when it lifts")
            flickBack(y: 0.5)
            burst("\(p)-3a-quick-after")
            sleep(1)
            shot("\(p)-3b-quick-settled")
        }
        // Straight after a swipe back, does the feed scroll?
        drag(from: (0.5, 0.7), to: (0.5, 0.3))
        shot("\(p)-4-scrolled")
        if system {
            DebugMark.write("to Search and back a second time")
            app.buttons["Search"].tap()
            sleep(3)
            flickBack(y: 0.5)
            burst("\(p)-5-second-after")
            sleep(1)
            shot("\(p)-6-second-settled")
        }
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
    func testKeyboard() { keyboardRun("kb", log: "keyboard", system: false) }

    /// The same with the system's swipe (Settings > Lab, "iPhone's own swipe back"). The keyboard goes
    /// down the moment a swipe back begins, as with the app's own swipe.
    func testKeyboardSystem() { keyboardRun("kbs", log: "keyboard-system", system: true) }

    func testKeyboardSwipeDown() {
        launch("keyboard-swipe-down", page: "dm.html", path: "/direct/inbox/", extra: ["-testHistory", "YES", "-softKeyboard", "YES"])
        guard openFixtureChat() != nil else { return }
        let keyboard = app.keyboards.firstMatch

        func focus() {
            point(0.4, 0.925).tap()
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
            usleep(500_000)
        }

        focus()
        shot("keyboard-swipe-down-1-before-scroll")
        drag(from: (0.50, 0.43), to: (0.50, 0.49), picture: "keyboard-swipe-down-2-held-scroll", velocity: 150)
        XCTAssertTrue(keyboard.exists)
        shot("keyboard-swipe-down-3-after-scroll")

        drag(from: (0.50, 0.50), to: (0.50, 0.61), hold: 0, velocity: 1_000)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        shot("keyboard-swipe-down-4-fast-close")

        focus()
        drag(from: (0.50, 0.31), to: (0.50, 0.61), hold: 0, velocity: 150)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        shot("keyboard-swipe-down-5-slow-close")
    }

    func testChatScrollThroughKeyboardDismissal() {
        chatScrollThroughKeyboardDismissal("chat-scroll-dismiss", live: false)
    }

    func testKeyboardGesturesScrolling() {
        let name = "gestures-scroll"
        launch(name, page: "dm.html", path: "/direct/inbox/?reverse=1&replies=1",
               extra: ["-testHistory", "YES", "-softKeyboard", "YES"])
        guard openFixtureChat() != nil else { return }
        let keyboard = app.keyboards.firstMatch
        func focus() -> Bool {
            point(0.4, 0.925).tap()
            guard keyboard.waitForExistence(timeout: 5) else { XCTFail("Composer did not focus"); return false }
            usleep(500_000)
            return true
        }
        for trial in 1...5 {
            guard focus() else { return }
            drag(from: (0.50, 0.488), to: (0.50, 0.516), velocity: 150)
            XCTAssertTrue(keyboard.exists)
            drag(from: (0.25, 0.32), to: (0.62, 0.32))
            XCTAssertTrue(keyboard.exists)
            let log = try? String(contentsOfFile: "\(out)/\(name).log", encoding: .utf8)
            XCTAssertEqual(log?.components(separatedBy: "page: fixture reply").count, trial + 1)
            if trial == 1 { shot("\(name)-after-reply") }
            drag(from: (0.50, 0.50), to: (0.50, 0.61), hold: 0, velocity: 1_000)
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
            guard focus() else { return }
            drag(from: (0.50, 0.31), to: (0.50, 0.61), hold: 0, velocity: 150)
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        }
        shot("\(name)-closed")
    }

    func testLiveKeyboardDismissal() {
        chatScrollThroughKeyboardDismissal("live-dismiss", live: true)
    }

    /// The same with a box around the list: the list's top is cut off by that box, and the animation
    /// is movement only.
    func testLiveKeyboardMoved() {
        chatScrollThroughKeyboardDismissal("live-moved", live: true, wrapped: true)
    }

    /// The message box built like Instagram's: filled, no outline, lifted clear of the home bar while
    /// the keyboard is down, just above the keyboard while it is up. The pictures show it.
    func testComposerLift() {
        let name = "composer-lift"
        launch(name, page: "dm.html", path: "/direct/inbox/?reverse=1&wrap=1&pill=1",
               extra: ["-testHistory", "YES", "-softKeyboard", "YES"])
        guard openFixtureChat() != nil else { return }
        let log = URL(fileURLWithPath: "\(out)/\(name).log")
        usleep(600_000)
        shot("\(name)-1-down")
        let keyboard = app.keyboards.firstMatch
        for round in 1...2 {
            point(0.4, 0.925).tap()
            guard keyboard.waitForExistence(timeout: 5) else { XCTFail("The box did not focus"); return }
            usleep(900_000)
            shot("\(name)-2-up-\(round)")
            drag(from: (0.50, 0.40), to: (0.50, 0.66), hold: 0, velocity: 1_000)
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
            usleep(900_000)
            shot("\(name)-3-down-\(round)")
        }
        // Phones with a home bar (812 pt and taller) lift the box clear of it; the others keep the page's own 16.
        let gap = app.windows.firstMatch.frame.height >= 812 ? "42" : "16"
        let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        XCTAssertTrue(text.contains("pill gap=\(gap) fill=rgb(239, 239, 239) edge=rgba(0, 0, 0, 0)"), "Lifted, filled, no outline")
        XCTAssertTrue(text.contains("slid by the app"))
        // Open and swipe away at once, as W did on the phone: the box must come back down every time.
        for round in 1...4 {
            point(0.4, 0.925).tap()
            usleep(UInt32(250_000 + round * 120_000))
            drag(from: (0.50, 0.40), to: (0.50, 0.70), hold: 0, velocity: 1_500)
            usleep(1_400_000)
            let now = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            let last = now.components(separatedBy: "pill gap=").last.map { String($0.prefix(while: { $0.isNumber })) }
            XCTAssertEqual(last, gap, "Quick open and close, round \(round): the box stayed up")
            if last != gap { shot("\(name)-4-stuck-\(round)"); break }
        }
        shot("\(name)-5-after-quick")
    }

    /// After a message is sent (the page empties the box by script), the keyboard should start the
    /// next one with a capital letter again, as it does in any app. The pictures show the shift key.
    func testCapitalAfterSend() {
        let name = "caps-after-send"
        launch(name, page: "dm.html", path: "/direct/inbox/?reverse=1&wrap=1&pill=1",
               extra: ["-testHistory", "YES", "-softKeyboard", "YES"])
        guard openFixtureChat() != nil else { return }
        point(0.4, 0.925).tap()
        let keyboard = app.keyboards.firstMatch
        guard keyboard.waitForExistence(timeout: 5) else { XCTFail("The box did not focus"); return }
        usleep(800_000)
        shot("\(name)-1-new")
        app.typeText("hello")
        usleep(500_000)
        shot("\(name)-2-typed")
        let send = app.webViews.buttons["Send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 3))
        send.tap()
        usleep(900_000)
        shot("\(name)-3-sent")
        app.typeText("x")
        usleep(500_000)
        shot("\(name)-4-next-letter")
        let log = (try? String(contentsOfFile: "\(out)/\(name).log", encoding: .utf8)) ?? ""
        XCTAssertTrue(log.contains("sent 5 letters"))
        XCTAssertTrue(log.contains("box emptied, keyboard told"))
        XCTAssertTrue(log.contains("box holds 1 letters"))
    }

    private func chatScrollThroughKeyboardDismissal(_ name: String, live: Bool, wrapped: Bool = false) {
        launch(name, page: "dm.html", path: "/direct/inbox/?reverse=1" + (wrapped ? "&wrap=1" : ""),
               extra: ["-testHistory", "YES", "-softKeyboard", "YES", "-extra.liveKeyboard", live ? "YES" : "NO"])
        guard openFixtureChat() != nil else { return }
        let log = URL(fileURLWithPath: "\(out)/\(name).log")
        func offset() -> Int? {
            let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            return text.components(separatedBy: "chat offset=").dropFirst().last
                .flatMap { Int($0.prefix(while: { $0.isNumber || $0 == "-" })) }
        }

        point(0.4, 0.925).tap()
        let keyboard = app.keyboards.firstMatch
        guard keyboard.waitForExistence(timeout: 5) else { XCTFail("The local composer did not focus"); return }
        shot("\(name)-0-before-short-drag")
        // A short drag well above the message box (dragging onto the box closes the keyboard, as in Instagram).
        // Measured from the keyboard so it lands in the same place on every phone size; read once it has
        // finished rising (while it rises, its frame still says the bottom of the screen).
        usleep(900_000)
        let height = app.windows.firstMatch.frame.height
        let start = (keyboard.frame.minY - 130) / height
        // No long hold for a picture here: a finger held still on message text for over a second is a
        // long press, which starts a text selection and so ends the typing (WebKit does that on every phone).
        drag(from: (0.50, start), to: (0.50, start + 20 / height), hold: 0.3, velocity: 150)
        usleep(1_000_000)
        shot("\(name)-0-short-drag-after")
        XCTAssertTrue(keyboard.exists, "A short drag on the messages closed the keyboard")
        drag(from: (0.50, 0.30), to: (0.50, 0.43), hold: 0.35, velocity: 150)
        guard let before = offset(), before > 30 else { XCTFail("The local list did not move to older messages"); return }
        shot("\(name)-1-before")

        drag(from: (0.50, 0.30), to: (0.50, 0.59), hold: 0.25, velocity: 150)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        shot("\(name)-2-after")
        if live {
            let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            XCTAssertTrue(text.contains("keyboard live inset=0 " + (wrapped ? "moved" : "clipped")))
            // The keyboard's height differs per phone (260 on an SE, 328 on an iPhone 17), so any open inset counts.
            XCTAssertNotNil(text.range(of: "inset=[1-9][0-9]* " + (wrapped ? "moved" : "clipped") + ", slid by the app", options: .regularExpression))
            XCTAssertTrue(text.contains("live controls aligned=true"))
            XCTAssertFalse(text.contains("keyboard: messages glide"))
        }
        guard let after = offset() else { XCTFail("The fixture did not report its final offset"); return }
        XCTAssertGreaterThan(after, before + 50, "Dismissing should keep the place reached by the drag")

        point(0.4, 0.925).tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        usleep(650_000)
        shot("\(name)-3-reopened")
        XCTAssertLessThan(abs((offset() ?? 0) - after), 20, "Reopening should keep the same place in the chat")
    }

    private func keyboardRun(_ p: String, log: String, system: Bool) {
        DebugMark.path = "\(out)/\(log).log"
        launch(log, page: "dm.html", path: "/direct/inbox/", extra: ["-testHistory", "YES", "-softKeyboard", "YES"] + (system ? systemSwipe : []), wait: 4)
        shot("\(p)-0-list")
        DebugMark.write("tap a chat in the list")
        point(0.5, 0.30).tap()
        usleep(120_000)
        shot("\(p)-1-just-tapped")
        sleep(1)
        shot("\(p)-2-chat")
        DebugMark.write("tap the message box")
        point(0.4, 0.925).tap()
        sleep(2)
        shot("\(p)-3-keyboard-up")
        DebugMark.write("drag the messages down into the keyboard")
        drag(from: (0.5, 0.35), to: (0.5, 0.80), picture: "\(p)-4-dragging")
        sleep(1)
        shot("\(p)-5-after-drag")
        DebugMark.write("tap the message box again")
        point(0.4, 0.925).tap()
        sleep(2)
        shot("\(p)-6-keyboard-again")
        DebugMark.write("flick the message box down")
        drag(from: (0.4, 0.555), to: (0.4, 0.68))
        sleep(1)
        shot("\(p)-7-after-flick")
        DebugMark.write("tap the message box, then a short swipe down over the messages that stops well above the box")
        point(0.4, 0.925).tap()
        sleep(2)
        drag(from: (0.5, 0.25), to: (0.5, 0.40))
        sleep(1)
        shot("\(p)-7a-short-swipe")
        DebugMark.write("a swipe down over the messages that ends on the box")
        drag(from: (0.5, 0.35), to: (0.5, 0.585))
        sleep(1)
        shot("\(p)-7b-swipe-onto-box")
        DebugMark.write("tap the message box, then start a swipe back and call it off")
        point(0.4, 0.925).tap()
        sleep(2)
        drag(from: (0.0, 0.3), to: (0.25, 0.3), picture: "\(p)-8a-short-swipe-held")
        sleep(1)
        shot("\(p)-8b-called-off")
        DebugMark.write("swipe back out of the chat")
        drag(from: (0.0, 0.3), to: (0.6, 0.3), picture: "\(p)-8-swipe-held")
        usleep(150_000)
        shot("\(p)-9-just-after")
        sleep(1)
        shot("\(p)-10-list-again")
        if system {
            DebugMark.write("quick swipe back, finger still moving when it lifts")
            flickBack()
            burst("\(p)-10a-quick-after")
            sleep(1)
            shot("\(p)-10b-quick-settled")
        }
        DebugMark.write("tap the search box in the list, where the bar is showing")
        point(0.75, 0.095).tap()
        sleep(2)
        shot("\(p)-11-search-keyboard")
        DebugMark.write("drag the list down into the keyboard")
        drag(from: (0.5, 0.30), to: (0.5, 0.85))
        sleep(1)
        shot("\(p)-12-search-after")
        if system {
            DebugMark.write("a second time: into a chat, keyboard up, short swipe called off, type, quick swipe out")
            point(0.5, 0.30).tap()
            sleep(2)
            point(0.4, 0.925).tap()
            sleep(2)
            shot("\(p)-13-second-keyboard-up")
            drag(from: (0.0, 0.3), to: (0.25, 0.3))
            sleep(1)
            shot("\(p)-14-second-called-off")
            // A tap where the keyboard's letters are: if the keyboard is still up and the box still has the typing, a letter arrives.
            point(0.5, 0.80).tap()
            sleep(1)
            shot("\(p)-15-second-typed")
            flickBack()
            burst("\(p)-16-second-after")
            sleep(1)
            shot("\(p)-17-second-list")
            DebugMark.write("into a chat once more, no keyboard, swipe out held and quick")
            point(0.5, 0.30).tap()
            sleep(2)
            drag(from: (0.0, 0.3), to: (0.5, 0.3), picture: "\(p)-18-no-keyboard-held")
            sleep(1)
            flickBack()
            sleep(1)
            shot("\(p)-19-list")
        }
    }

    /// For a video of the motion (tests/probes/batch-record.sh): a chat, the keyboard comes up with a
    /// tap on the message box, goes down with a flick on the box, comes up again, and a swipe back.
    func testKeyboardRise() { keyboardRiseRun("rise", system: false) }
    func testKeyboardRiseSystem() { keyboardRiseRun("rises", system: true) }

    private func keyboardRiseRun(_ p: String, system: Bool) {
        DebugMark.path = "\(out)/\(p).log"
        launch(p, page: "dm.html", path: "/direct/inbox/", extra: ["-testHistory", "YES", "-softKeyboard", "YES", "-keyboardTrace", "YES"] + (system ? systemSwipe : []), wait: 4)
        point(0.5, 0.30).tap()
        sleep(2)
        DebugMark.write("tap the message box")
        point(0.4, 0.925).tap()
        sleep(2)
        shot("\(p)-1-up")
        DebugMark.write("flick the message box down")
        drag(from: (0.4, 0.555), to: (0.4, 0.68))
        sleep(2)
        DebugMark.write("tap the message box")
        point(0.4, 0.925).tap()
        sleep(2)
        DebugMark.write("swipe back")
        flickBack()
        sleep(2)
        shot("\(p)-2-list")
    }

    /// The Lab switch "iPhone's own swipe back". Switched on in Settings, the page starts afresh and
    /// the system runs the swipe back. Switched off again, the app's own swipe is back. The log says
    /// which swipe ran each time. The switch is left off at the end.
    func testLabSwitch() {
        DebugMark.path = "\(out)/labswitch.log"
        launch("labswitch", page: "dm.html", path: "/direct/inbox/", extra: ["-testHistory", "YES", "-storedSwipe"], wait: 4)
        func flipSwitch(_ picture: String) {
            app.buttons["Unhooked settings"].tap()
            sleep(2)
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lab")).firstMatch.tap()
            sleep(1)
            app.switches["iPhone's own swipe back"].coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            sleep(1)
            shot(picture)
            app.navigationBars.buttons.firstMatch.tap()
            sleep(1)
            app.buttons["Done"].tap()
            sleep(4)
        }
        func intoChatAndBack(_ picture: String) {
            point(0.5, 0.30).tap()
            sleep(2)
            flickBack()
            sleep(2)
            shot(picture)
        }
        DebugMark.write("as the app starts: into a chat and swipe back")
        intoChatAndBack("labswitch-0-start")
        DebugMark.write("switch flipped in the Lab, Settings closed")
        flipSwitch("labswitch-1-lab-on")
        shot("labswitch-2-page-again")
        DebugMark.write("into a chat and swipe back")
        intoChatAndBack("labswitch-3-after-swipe")
        DebugMark.write("switch flipped back in the Lab, Settings closed")
        flipSwitch("labswitch-4-lab-off")
        DebugMark.write("into a chat and swipe back")
        intoChatAndBack("labswitch-5-after-swipe")
    }

    /// Looking into when the system lets a swipe back out of a chat go through with the keyboard up:
    /// swipes at several speeds and lengths, the log says for each how it ended.
    func testSystemFlicks() {
        DebugMark.path = "\(out)/flicks.log"
        launch("flicks", page: "dm.html", path: "/direct/inbox/", extra: ["-testHistory", "YES", "-softKeyboard", "YES"] + systemSwipe, wait: 4)
        for (speed, far, rest) in [(1200.0, 0.75, 0.0), (2500.0, 0.75, 0.0), (5000.0, 0.9, 0.0), (600.0, 0.9, 0.0), (1200.0, 0.75, 0.0), (600.0, 0.9, 0.5)] {
            // On the list this opens a chat. In a chat it lands on a message and does nothing.
            point(0.5, 0.30).tap()
            sleep(2)
            // In a chat without keyboard this is the message box. With the keyboard up it lands on the keyboard.
            point(0.4, 0.925).tap()
            sleep(2)
            DebugMark.write("swipe back at \(Int(speed)) pt/s to \(far), resting \(rest) s")
            point(0.0, 0.3).press(forDuration: 0.05, thenDragTo: point(far, 0.3), withVelocity: XCUIGestureVelocity(rawValue: speed), thenHoldForDuration: rest)
            sleep(2)
        }
        shot("flicks-end")
    }

    /// Settings: the Lab and About are screens of their own, and calls are a switch in the Lab.
    func testSettingsScreens() {
        launch("settings", page: "plain.html", path: "/", extra: ["-openSettings", "YES"], wait: 3)
        shot("settings-0-main")
        func open(_ name: String, picture: String) {
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            // Rows further down the list (About, under Help) need a scroll first.
            var tries = 0
            while !row.isHittable && tries < 4 { app.swipeUp(); tries += 1 }
            row.tap()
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

    /// "5 more minutes" on the limit screen: the screen goes and the time line grows an orange "left" part.
    func testExtraTime() {
        launch("extra", page: "plain.html", path: "/", extra: ["-extra.dailyLimit", "15", "-debugUsage", "1000", "-resetExtra", "YES", "-extra.usageFlash", "15"], wait: 2)
        let more = app.buttons["5 more minutes"].firstMatch
        _ = more.waitForExistence(timeout: 25)
        sleep(1)
        more.tap()
        sleep(4)
        shot("extra-after")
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

    func testVideoCallInApp() {
        launch("video-call-in-app", page: "chat.html", path: "/direct/t/123/", extra: ["-deskPage", "\(pages)/desk.html", "-extra.callsBeta", "YES"], wait: 0)
        let call = app.webViews.buttons["Call"].firstMatch
        guard call.waitForExistence(timeout: 12) else { XCTFail("Local call button missing"); return }
        call.tap()
        app.buttons["Video call"].firstMatch.tap()
        let header = app.staticTexts["call-video-header"]
        guard header.waitForExistence(timeout: 30) else { XCTFail("Video layout did not open"); return }
        usleep(450_000)
        shot("video-call-in-app-1-connected")
        app.buttons["Fit video"].tap()
        XCTAssertTrue(app.buttons["Fill video"].waitForExistence(timeout: 5))
        shot("video-call-in-app-2-fit")
        app.buttons["Fill video"].tap()
        XCTAssertTrue(app.buttons["Fit video"].waitForExistence(timeout: 5))
        let preview = app.buttons["Move self preview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        let beforeDrag = preview.frame
        preview.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
            forDuration: 0.1, thenDragTo: point(0.22, 0.24), withVelocity: 350, thenHoldForDuration: 0.2
        )
        XCTAssertLessThan(preview.frame.midX, beforeDrag.midX)
        XCTAssertLessThan(preview.frame.midY, beforeDrag.midY)
        shot("video-call-in-app-3-preview-moved")
        app.buttons["Switch camera"].tap()
        XCTAssertTrue(app.staticTexts["No remote video"].waitForExistence(timeout: 4))
        XCTAssertTrue(header.exists)
        shot("video-call-in-app-4-remote-away")
        XCTAssertTrue(app.buttons["Fit video"].waitForExistence(timeout: 8))
        usleep(450_000)
        shot("video-call-in-app-5-remote-back")
        app.buttons["Camera off"].tap()
        app.buttons["Mute"].tap()
        XCTAssertTrue(app.buttons["Camera on"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Unmute"].waitForExistence(timeout: 5))
        XCTAssertTrue(header.exists)
        shot("video-call-in-app-6-camera-off")
        app.buttons["Hide call"].tap()
        XCTAssertTrue(app.buttons["Back to call"].waitForExistence(timeout: 5))
        XCTAssertTrue(call.waitForExistence(timeout: 5))
        point(0.5, 0.3).press(forDuration: 0.05, thenDragTo: point(0.5, 0.73))
        sleep(1)
        shot("video-call-in-app-7-hidden")
        app.buttons["Back to call"].tap()
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        app.buttons["Camera on"].tap()
        XCTAssertTrue(app.buttons["Camera off"].waitForExistence(timeout: 5))
        usleep(450_000)
        shot("video-call-in-app-8-returned")
        app.buttons["End"].tap()
        XCTAssertTrue(header.waitForNonExistence(timeout: 5))
        XCTAssertTrue(call.waitForExistence(timeout: 5))
    }

    func testVideoWithoutSwitch() {
        launch("video-no-switch", page: "chat.html", path: "/direct/t/456/", extra: ["-deskPage", "\(pages)/desk.html", "-extra.callsBeta", "YES"], wait: 0)
        let call = app.webViews.buttons["Call"].firstMatch
        guard call.waitForExistence(timeout: 12) else { XCTFail("Local call button missing"); return }
        call.tap()
        app.buttons["Video call"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Fit video"].waitForExistence(timeout: 30))
        let flip = app.buttons["Switch camera"].firstMatch
        XCTAssertTrue(flip.waitForExistence(timeout: 5))
        let preview = app.buttons["Move self preview"].firstMatch
        let start = preview.frame
        flip.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == 'Switch camera' AND value == 'Rear camera'")).firstMatch.waitForExistence(timeout: 5))
        shot("video-rear-button")
        preview.doubleTap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == 'Switch camera' AND value == 'Front camera'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(preview.frame.midX, start.midX, accuracy: 1)
        XCTAssertEqual(preview.frame.midY, start.midY, accuracy: 1)
        shot("video-front-double-tap")
        // The other person's tile is labelled "microphone off". It must not be taken for the mute button.
        app.buttons["Mute"].tap()
        XCTAssertTrue(app.buttons["Unmute"].waitForExistence(timeout: 4))
        shot("video-local-muted")
        app.buttons["Hide call"].tap()
        let bar = app.buttons["Back to call"]
        XCTAssertTrue(bar.waitForExistence(timeout: 3))
        XCTAssertTrue(bar.waitForNonExistence(timeout: 10))
        let ended = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "Call ended · [0-9]+:[0-5][0-9]")).firstMatch
        XCTAssertTrue(ended.waitForExistence(timeout: 2))
        shot("video-peer-ended")
        XCTAssertTrue(call.waitForExistence(timeout: 5))
    }

    func testCallFallback() {
        launch("call-fallback", page: "chat.html", path: "/direct/t/789/", extra: ["-deskPage", "\(pages)/desk.html", "-extra.callsBeta", "YES"], wait: 0)
        let call = app.webViews.buttons["Call"].firstMatch
        guard call.waitForExistence(timeout: 12) else { XCTFail("Local call button missing"); return }
        call.tap()
        app.buttons["Video call"].firstMatch.tap()
        let fallback = app.staticTexts["Instagram controls"]
        XCTAssertTrue(fallback.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["Move self preview"].exists)
        sleep(1)
        shot("call-fallback")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(fallback.waitForNonExistence(timeout: 5))
    }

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
        // A text match alone can find the website before the native label has changed.
        func capturePhase(_ label: String, _ file: String) {
            let phase = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "call-phase", label)).firstMatch
            XCTAssertTrue(phase.waitForExistence(timeout: 8))
            usleep(650_000)
            shot(file)
        }
        capturePhase("Ringing...", "call-out-3-ringing")
        capturePhase("Connecting...", "call-out-3-connecting")
        XCTAssertTrue(app.buttons["Camera on"].waitForExistence(timeout: 10))
        usleep(450_000)
        shot("call-out-3-own-screen")
        app.buttons["Speaker off"].tap()
        XCTAssertTrue(app.buttons["Speaker on"].waitForExistence(timeout: 4))
        app.buttons["Mute"].firstMatch.tap()
        sleep(1)
        shot("call-out-4-muted")
        DebugMark.write("mute shows as muted=\(app.buttons["Unmute"].firstMatch.exists)")
        app.buttons["Hide call"].firstMatch.tap()
        sleep(1)
        shot("call-out-5-hidden")
        DebugMark.write("bar to come back shown=\(app.buttons["Back to call"].firstMatch.exists), End out of reach=\(!end.isHittable)")
        app.buttons["Back to call"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Unmute"].exists)
        app.buttons["Camera on"].tap()
        XCTAssertTrue(app.buttons["Fit video"].waitForExistence(timeout: 8))
        usleep(450_000)
        shot("call-out-5-upgraded")
        end.tap()
        XCTAssertTrue(end.waitForNonExistence(timeout: 5))
        sleep(1)
        let ended = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "Call ended · [0-9]+:[0-5][0-9]")).firstMatch
        XCTAssertTrue(ended.waitForExistence(timeout: 1))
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
        XCTAssertTrue(decline.isHittable)
        sleep(1)
        shot("call-in-1-ringing")
        decline.tap()
        sleep(2)
        XCTAssertTrue(app.webViews.staticTexts["PLAIN PAGE"].firstMatch.waitForExistence(timeout: 5))
        shot("call-in-2-declined")
        DebugMark.path = "\(out)/call-in-join.log"
        launch("call-in-join", page: "plain.html", path: "/", extra: ["-deskPage", "\(pages)/desk.html", "-extra.callsBeta", "YES", "-deskRing", "YES"], wait: 2)
        let join = app.buttons["Join"].firstMatch
        DebugMark.write("ring screen shown=\(join.waitForExistence(timeout: 15))")
        join.tap()
        let end = app.buttons["End"].firstMatch
        DebugMark.write("own call screen shown=\(end.waitForExistence(timeout: 10))")
        XCTAssertTrue(app.buttons["Camera on"].waitForExistence(timeout: 14))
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
