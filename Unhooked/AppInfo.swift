import Foundation

/// The few facts about who makes Unhooked and where to reach them.
/// A row in Settings > About appears only for the ones that are filled in, so nothing half-finished shows.
enum AppInfo {
    /// Shown under the app's name and version in Settings > About.
    static let madeBy = "Made by Panagis Xydis, an engineering student"
    /// Opens a new email for suggestions and bug reports.
    static let feedbackEmail = "unhookedteam@gmail.com"
    /// The app's page on GitHub, with its source code.
    static let website = "https://github.com/Unhooked-Team/unhooked"
    /// The privacy policy and support page. The App Store asks for both.
    static let privacyPolicy = "https://github.com/Unhooked-Team/unhooked/blob/main/docs/privacy-and-support.md"

    /// Where to support Unhooked on the web (a donation page). Empty: the button says "Coming soon".
    static let supportURL = ""

    /// The number in the app's App Store address, once it has one. Turns on "Rate Unhooked". Example: "6757661674".
    static let appStoreID = ""

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? short : "\(short) (\(build))"
    }

    /// What changed, newest first. Shown in Settings > About.
    static let changes: [(version: String, lines: [String])] = [
        ("0.1", [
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
