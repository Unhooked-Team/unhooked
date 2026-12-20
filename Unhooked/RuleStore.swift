import Foundation

// MARK: - What rules.json contains

/// The whole rules file. Each block is one thing the user can switch on or off.
struct RuleFile: Codable {
    var version: Int
    /// Where to send the user when a blocked address is refused.
    var home: String
    /// Sites that may load inside the app. Everything else opens in Safari.
    var allowedHosts: [String]
    /// Where the Settings gear goes inside Instagram's bottom bar (the old Reels slot).
    var settingsButton: SettingsButton?
    var blocks: [Block]
    var choices: [Choice]
}

struct SettingsButton: Codable {
    /// CSS selector for the link that becomes the gear (the old Reels link).
    var link: String
    /// CSS selector for another link in the same bar, used to tell the bottom bar's Reels link from any other.
    var sibling: String
}

/// One switch in Settings, with everything it hides or refuses.
struct Block: Codable, Identifiable {
    var id: String
    var title: String
    var detail: String?
    var `default`: Bool
    /// Locked blocks are always on and cannot be switched off.
    var locked: Bool?
    /// CSS selectors to hide. Link targets, roles and labels only, never class names.
    var hide: [String]?
    /// Rules or notes that apply on one kind of page only.
    var pages: [PageRule]?
    /// Floating banners to hide, found by the exact text of a button inside them.
    var hideFixedWithText: [String]?
    /// Feed posts to hide, found by an exact label inside them.
    var hideArticlesWithText: [String]?
    /// Regular expressions for address paths that are refused.
    var blockPaths: [String]?
    /// Kinds of feed item to take out of Instagram's feed data before it is drawn: "suggested", "ad", "video".
    var dropFeedItems: [String]?
    /// Shown under the feed once it has been cut short because only unwanted items were left.
    var feedEndNote: String?
    /// Groups of suggested accounts to hide, found by the exact heading above them.
    var hideGroupsWithHeading: [String]?
    /// CSS selectors for things that look like a floating banner. They are hidden the moment they
    /// appear, and shown again if they turn out not to carry one of the hideFixedWithText labels.
    var hideCandidates: [String]?
    /// Which section of Settings the switch sits in: "always", "feed" or "around".
    var group: String?
}

struct PageRule: Codable {
    /// Short name for the page, one word.
    var page: String
    /// Regular expression for the address paths this applies to.
    var path: String
    /// CSS selectors to hide while on that page.
    var selectors: [String]
    /// Optional short message to show on that page, and the element it is placed at the end of.
    var note: String?
    var noteAfter: String?
}

/// A setting with more than two positions.
struct Choice: Codable, Identifiable {
    var id: String
    var title: String
    var `default`: String
    var options: [ChoiceOption]
}

struct ChoiceOption: Codable, Identifiable {
    var value: String
    var title: String
    var id: String { value }
}

// MARK: - What is switched on right now

/// The rules after the user's settings are applied. This is what the page script receives.
struct ActiveRules: Codable {
    var home: String
    var hide: [String]
    var pages: [PageRule]
    var hideFixedWithText: [String]
    var hideArticlesWithText: [String]
    var blockPaths: [String]
    var dropFeedItems: [String]
    var feedEndNote: String?
    var hideGroupsWithHeading: [String]
    var hideCandidates: [String]
    /// "free", "one" or "block".
    var dmReels: String
    var settingsButton: SettingsButton?
    var greyscale: Bool
    /// Testing aid: the page script reports what the feed is doing (Settings, Lab, "Scroll readout").
    var debug: Bool
    /// The app draws the bottom bar itself and Instagram's is hidden.
    var ownBar: Bool
    /// A call button is added to the top of a chat.
    var callButton: Bool
    /// In a chat the messages and the message box ride with the keyboard (see `keyboardMoves`).
    var liveKeyboard: Bool
    /// The Liquid Glass bottom bar floats over the page (Lab, iOS 26 and later): the page keeps room
    /// at its end so nothing stays hidden under it.
    var glassBar = false
    /// Lab, press and hold a message: the words of messages cannot be selected (no loupe while holding).
    var holdMenu = false
    /// Messages only: the app opens on the messages list, and the feed and search are closed.
    var messagesOnly: Bool
    /// Your own profile's address and picture as last seen, so the bottom bar has them on pages
    /// where Instagram shows no bar of its own to read them from.
    var profilePath: String
    var avatar: String
}

final class RuleStore {
    static let shared = RuleStore()

    let file: RuleFile
    private(set) var active: ActiveRules
    private var blockPatterns: [NSRegularExpression]
    private let defaults = UserDefaults.standard

    private init() {
        let loaded = RuleStore.load()
        file = loaded
        active = RuleStore.resolve(loaded, defaults: .standard)
        blockPatterns = active.blockPaths.compactMap { try? NSRegularExpression(pattern: $0) }
    }

    /// Call after any setting changes.
    func refresh() {
        active = RuleStore.resolve(file, defaults: defaults)
        blockPatterns = active.blockPaths.compactMap { try? NSRegularExpression(pattern: $0) }
    }

    // MARK: Settings

    func isOn(_ block: Block) -> Bool {
        RuleStore.isOn(block, defaults: defaults)
    }

    func setOn(_ on: Bool, for block: Block) {
        guard block.locked != true else { return }
        defaults.set(on, forKey: "block." + block.id)
    }

    func value(of choice: Choice) -> String {
        RuleStore.value(of: choice, defaults: defaults)
    }

    func setValue(_ value: String, for choice: Choice) {
        defaults.set(value, forKey: "choice." + choice.id)
    }

    var greyscale: Bool {
        get { defaults.bool(forKey: "extra.greyscale") }
        set { defaults.set(newValue, forKey: "extra.greyscale") }
    }

    /// The app runs the swipe-back gesture itself instead of the system. On unless switched off.
    var smoothSwipe: Bool {
        get { Self.onUnlessOff("extra.smoothSwipe", defaults) }
        set { defaults.set(newValue, forKey: "extra.smoothSwipe") }
    }

    /// Liquid Glass exists from iOS 26 on.
    static var glassAvailable: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    /// Lab: the bottom bar as a floating Liquid Glass capsule, as in Instagram's newest app. Only on
    /// iOS 26 and later, and only with Unhooked's own bar. Off unless switched on.
    var glassBar: Bool {
        get { defaults.bool(forKey: "extra.glassBar") }
        set { defaults.set(newValue, forKey: "extra.glassBar") }
    }

    /// Lab: press and hold a message in a chat for Instagram's message menu, drawn by the app as in
    /// Instagram's own app (see HoldMenu). Off unless switched on.
    var holdMenu: Bool {
        get { defaults.bool(forKey: "extra.holdMenu") }
        set { defaults.set(newValue, forKey: "extra.holdMenu") }
    }

    /// Live messages: in a chat the messages themselves move with the keyboard. Off: a picture of
    /// the chat slides instead. On unless switched off.
    var liveKeyboard: Bool {
        get { Self.onUnlessOff("extra.liveKeyboard", defaults) }
        set { defaults.set(newValue, forKey: "extra.liveKeyboard") }
    }

    /// The app draws the bottom bar itself, so it answers a tap at once and is there in the messages list too.
    /// On unless switched off.
    var ownBar: Bool {
        get { Self.onUnlessOff("extra.ownBar", defaults) }
        set { defaults.set(newValue, forKey: "extra.ownBar") }
    }

    /// Calls (beta, in the Lab). One switch for all of it: the phone button in a chat, the unseen second
    /// copy of Instagram that makes the call, and ringing for incoming calls (see CallDesk). Off unless switched on.
    var callsBeta: Bool {
        get { defaults.bool(forKey: "extra.callsBeta") }
        set { defaults.set(newValue, forKey: "extra.callsBeta") }
    }
    var callButton: Bool { callsBeta }
    var incomingCalls: Bool { callsBeta }

    /// Messages only: Unhooked opens on your messages, and the feed and search are closed.
    var messagesOnly: Bool {
        get { defaults.bool(forKey: "extra.messagesOnly") }
        set { defaults.set(newValue, forKey: "extra.messagesOnly") }
    }

    /// Messages only until midnight, chosen on the "that's your time for today" screen.
    var messagesOnlyToday: Bool {
        get { defaults.string(forKey: "limit.messagesOnlyDay") == UsageTracker.today }
        set { newValue ? defaults.set(UsageTracker.today, forKey: "limit.messagesOnlyDay") : defaults.removeObject(forKey: "limit.messagesOnlyDay") }
    }

    /// Minutes of Unhooked per day before the "that's your time" screen. 0 means no limit.
    var dailyLimit: Int {
        get { defaults.integer(forKey: "extra.dailyLimit") }
        set { defaults.set(newValue, forKey: "extra.dailyLimit") }
    }

    /// Extra minutes taken today with "5 more minutes".
    var extraMinutesToday: Int {
        get { defaults.string(forKey: "limit.extraDay") == UsageTracker.today ? defaults.integer(forKey: "limit.extraMinutes") : 0 }
        set {
            defaults.set(UsageTracker.today, forKey: "limit.extraDay")
            defaults.set(newValue, forKey: "limit.extraMinutes")
        }
    }

    /// The line at the top with today's time and posts seen. On unless switched off.
    var showUsageBar: Bool {
        get { defaults.object(forKey: "extra.usageBar") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "extra.usageBar") }
    }

    /// The line at the top turns red and pulses once today's time passes this many minutes. 0 means never.
    var usageFlashAfter: Int {
        get { defaults.integer(forKey: "extra.usageFlash") }
        set { defaults.set(newValue, forKey: "extra.usageFlash") }
    }

    /// A "done for now?" screen every this many posts seen in the feed today. 0 means none.
    var postReminderEvery: Int {
        get { defaults.integer(forKey: "extra.postReminder") }
        set {
            defaults.set(newValue, forKey: "extra.postReminder")
            // Counted from where today is now: switching it on late in the day asks nothing at once.
            postReminderShownToday = newValue > 0 ? UsageTracker.shared.postsToday / newValue * newValue : 0
        }
    }

    /// The post count the reminder last came up at today.
    var postReminderShownToday: Int {
        get { defaults.string(forKey: "postReminder.day") == UsageTracker.today ? defaults.integer(forKey: "postReminder.shown") : 0 }
        set {
            defaults.set(UsageTracker.today, forKey: "postReminder.day")
            defaults.set(newValue, forKey: "postReminder.shown")
        }
    }

    /// A gentle reminder after this many minutes in one go. 0 means none.
    var breakEvery: Int {
        get { defaults.integer(forKey: "extra.breakEvery") }
        set { defaults.set(newValue, forKey: "extra.breakEvery") }
    }

    /// The bottom bar remembers your profile's address and picture between launches.
    func rememberProfile(path: String, avatar: String) {
        if defaults.string(forKey: "bar.profilePath") != path { defaults.set(path, forKey: "bar.profilePath") }
        if defaults.string(forKey: "bar.avatar") != avatar { defaults.set(avatar, forKey: "bar.avatar") }
    }

    /// The small taps in the hand (a like, a sent message, the bottom bar). On unless switched off.
    var haptics: Bool {
        get { Self.onUnlessOff("extra.haptics", defaults) }
        set { defaults.set(newValue, forKey: "extra.haptics") }
    }

    /// Puts every switch back to how it was on first launch. The Instagram login is not touched.
    func resetAll() {
        for key in defaults.dictionaryRepresentation().keys
        where key.hasPrefix("block.") || key.hasPrefix("choice.") || key.hasPrefix("extra.") || key.hasPrefix("limit.") {
            defaults.removeObject(forKey: key)
        }
        refresh()
    }

    /// Testing aid: a small readout in the corner that shows what the scrolling machinery is doing.
    var scrollReadout: Bool {
        get { defaults.bool(forKey: "extra.scrollReadout") }
        set { defaults.set(newValue, forKey: "extra.scrollReadout") }
    }

    /// Testing aid: load Instagram with none of Unhooked's page changes, to tell our bugs from Instagram's.
    var bareMode: Bool {
        get { defaults.bool(forKey: "extra.bareMode") }
        set { defaults.set(newValue, forKey: "extra.bareMode") }
    }

    /// One line for the scroll readout: which switches are on.
    var readoutText: String {
        let on = file.blocks.filter { isOn($0) }.map { $0.id }.joined(separator: " ")
        let reels = file.choices.first(where: { $0.id == "dmReels" }).map { value(of: $0) } ?? "?"
        return "rules v\(file.version)\(bareMode ? " BARE MODE" : ""): \(on) dm=\(reels)"
    }

    // MARK: Checks used by the navigation code

    var homeURL: URL {
        URL(string: "https://www.instagram.com" + active.home) ?? URL(string: "https://www.instagram.com/")!
    }

    var loginURL: URL {
        URL(string: "https://www.instagram.com/accounts/login/")!
    }

    func isBlocked(path: String) -> Bool {
        let range = NSRange(path.startIndex..., in: path)
        return blockPatterns.contains { $0.firstMatch(in: path, range: range) != nil }
    }

    func isAllowedHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased() else { return false }
        return file.allowedHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    func isInstagramHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased() else { return false }
        return host == "instagram.com" || host.hasSuffix(".instagram.com")
    }

    // MARK: Loading and resolving

    private static func isOn(_ block: Block, defaults: UserDefaults) -> Bool {
        if block.locked == true { return true }
        let key = "block." + block.id
        if defaults.object(forKey: key) == nil { return block.default }
        return defaults.bool(forKey: key)
    }

    private static func value(of choice: Choice, defaults: UserDefaults) -> String {
        if let saved = defaults.string(forKey: "choice." + choice.id),
           choice.options.contains(where: { $0.value == saved }) {
            return saved
        }
        return choice.default
    }

    /// A switch that is on until someone switches it off.
    private static func onUnlessOff(_ key: String, _ defaults: UserDefaults) -> Bool {
        defaults.object(forKey: key) == nil || defaults.bool(forKey: key)
    }

    private static func resolve(_ file: RuleFile, defaults: UserDefaults) -> ActiveRules {
        var rules = ActiveRules(home: file.home,
                                hide: [],
                                pages: [],
                                hideFixedWithText: [],
                                hideArticlesWithText: [],
                                blockPaths: [],
                                dropFeedItems: [],
                                feedEndNote: nil,
                                hideGroupsWithHeading: [],
                                hideCandidates: [],
                                dmReels: "one",
                                settingsButton: file.settingsButton,
                                greyscale: defaults.bool(forKey: "extra.greyscale"),
                                debug: defaults.bool(forKey: "extra.scrollReadout"),
                                ownBar: onUnlessOff("extra.ownBar", defaults),
                                callButton: defaults.bool(forKey: "extra.callsBeta"),
                                liveKeyboard: onUnlessOff("extra.liveKeyboard", defaults),
                                messagesOnly: defaults.bool(forKey: "extra.messagesOnly")
                                    || defaults.string(forKey: "limit.messagesOnlyDay") == UsageTracker.today,
                                profilePath: defaults.string(forKey: "bar.profilePath") ?? "",
                                avatar: defaults.string(forKey: "bar.avatar") ?? "")
        for block in file.blocks where isOn(block, defaults: defaults) {
            rules.hide += block.hide ?? []
            rules.pages += block.pages ?? []
            rules.hideFixedWithText += block.hideFixedWithText ?? []
            rules.hideArticlesWithText += block.hideArticlesWithText ?? []
            rules.blockPaths += block.blockPaths ?? []
            rules.dropFeedItems += block.dropFeedItems ?? []
            rules.hideGroupsWithHeading += block.hideGroupsWithHeading ?? []
            rules.hideCandidates += block.hideCandidates ?? []
            if rules.feedEndNote == nil { rules.feedEndNote = block.feedEndNote }
        }
        if let dmReels = file.choices.first(where: { $0.id == "dmReels" }) {
            rules.dmReels = value(of: dmReels, defaults: defaults)
        }
        rules.glassBar = glassAvailable && rules.ownBar && defaults.bool(forKey: "extra.glassBar")
        rules.holdMenu = defaults.bool(forKey: "extra.holdMenu")
        if rules.messagesOnly {
            // The messages list is home, and the feed and search send you back there.
            rules.home = "/direct/inbox/"
            rules.blockPaths += ["^/$", "^/explore(/|$)"]
        }
        #if DEBUG
        // Local test pages never show the saved account's address or picture.
        if defaults.string(forKey: "testPage") != nil { rules.profilePath = ""; rules.avatar = "" }
        // Testing aid: "-debugDropAll YES" cuts every post, to see what Instagram does with an empty feed.
        if defaults.bool(forKey: "debugDropAll") { rules.dropFeedItems.append("all") }
        #endif
        return rules
    }

    private static func load() -> RuleFile {
        if let url = Bundle.main.url(forResource: "rules", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let file = try? JSONDecoder().decode(RuleFile.self, from: data) {
            return file
        }
        assertionFailure("rules.json is missing or invalid")
        // Safe fallback so a broken file never means "nothing is blocked".
        let reels = Block(id: "reels", title: "Reels", detail: nil, default: true, locked: true,
                          hide: ["a[href$='/reels/']"], pages: nil, hideFixedWithText: nil,
                          hideArticlesWithText: nil, blockPaths: ["^/reels(/|$)"],
                          dropFeedItems: nil, feedEndNote: nil, hideGroupsWithHeading: nil,
                          hideCandidates: nil, group: "always")
        return RuleFile(version: 0, home: "/", allowedHosts: ["instagram.com"],
                        settingsButton: nil, blocks: [reels], choices: [])
    }
}
