import Foundation

/// The few facts about who makes Unhooked and where to reach them.
/// A row in Settings > About appears only for the ones that are filled in, so nothing half-finished shows.
enum AppInfo {
    /// Shown under the app's name and version in Settings > About.
    static let madeBy = "Made by Panagis Xydis, an engineering student"
    /// Opens a new email for suggestions and bug reports.
    static let feedbackEmail = "unhookedteam@gmail.com"
    /// Unhooked's public website (GitHub Pages, repo Unhooked-Team/Unhooked-Team.github.io).
    static let website = "https://unhooked-team.github.io/"
    /// The privacy policy and the support page. The App Store asks for both.
    static let privacyPolicy = "https://unhooked-team.github.io/privacy/"
    static let support = "https://unhooked-team.github.io/support/"
    /// The source code on GitHub (public since 10 Dec 2026). Empty hides the "code is open" and
    /// "Star it on GitHub" links.
    static let sourceCode = "https://github.com/Unhooked-Team/unhooked"

    /// Where to support Unhooked on the web (a donation page). Empty: the button says "Coming soon".
    static let supportURL = ""

    /// The number in the app's App Store address, once it has one. Turns on "Rate Unhooked". Example: "6757661674".
    static let appStoreID = "6849220212"

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        let plain = build.isEmpty ? short : "\(short) (\(build))"
        #if DEBUG
        // Test builds also say when they were built, so a new install can be told from the last one.
        if let url = Bundle.main.executableURL,
           let built = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date {
            let format = DateFormatter()
            format.dateFormat = "d MMM HH:mm"
            return "\(plain) · test \(format.string(from: built))"
        }
        #endif
        return plain
    }

    /// What changed, newest first. Shown in Settings > About.
    static let changes: [(version: String, lines: [String])] = [
        ("1.1", [
            "Leave a tip in the app, under Settings > Support Unhooked. Completely optional: it unlocks nothing.",
            "Rate Unhooked on the App Store from Settings.",
            "Fixes and polish.",
        ]),
        ("1.0", [
            "Instagram without Reels: no Reels tab, no Reels feed, no Reels on profiles.",
            "Switches for suggested posts, ads, feed videos, stories, like counts, Explore and more.",
            "Reels sent in messages: play only the one sent, or none.",
            "Unhooked's own bottom bar, pull down to reload, smooth swipe back.",
            "A tap in the hand when you like, save or send.",
            "Focus: messages only, a daily limit and a break reminder.",
            "Comments can be hidden. A red dot on Messages when something is new.",
            "Calls are in the Lab as a beta.",
            "Today's time and the posts you've seen, in a line at the top.",
            "Help for signing in, and a page on what Unhooked can and can't see.",
        ]),
    ]
}
