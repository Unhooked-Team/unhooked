import Foundation

/// Counts how long the app is on screen each day. Stored on the phone only.
final class UsageTracker {
    static let shared = UsageTracker()

    private let defaults = UserDefaults.standard
    private var startedAt: Date?

    private init() {}

    /// When the current sitting began. A sitting ends when the app has been away for two minutes.
    private(set) var sittingStartedAt = Date()
    private var stoppedAt: Date?

    func start() {
        if startedAt == nil {
            startedAt = Date()
            if stoppedAt.map({ Date().timeIntervalSince($0) > 120 }) ?? true { sittingStartedAt = Date() }
        }
    }

    func stop() {
        guard let startedAt else { return }
        self.startedAt = nil
        stoppedAt = Date()
        let key = UsageTracker.key(for: Date())
        defaults.set(defaults.double(forKey: key) + Date().timeIntervalSince(startedAt), forKey: key)
    }

    var todaySeconds: Double {
        let running = startedAt.map { Date().timeIntervalSince($0) } ?? 0
        var total = defaults.double(forKey: UsageTracker.key(for: Date())) + running
        #if DEBUG
        // Testing aid: "-debugUsage <seconds>" pretends that much time was already spent today.
        total += defaults.double(forKey: "debugUsage")
        #endif
        return total
    }

    /// How long the app has been open in one go.
    var sittingSeconds: Double {
        var total = startedAt == nil ? 0 : Date().timeIntervalSince(sittingStartedAt)
        #if DEBUG
        total += defaults.double(forKey: "debugSitting")
        #endif
        return total
    }

    // MARK: Posts seen

    /// The posts counted today, by Instagram's short code for each, so a post seen twice counts once.
    /// Only these codes and the number are kept, on the phone, and only for today.
    private var seenIDs: Set<String> = []
    private var seenDay = ""

    private func loadSeen() {
        let day = UsageTracker.today
        guard seenDay != day else { return }
        seenDay = day
        if let old = defaults.string(forKey: "posts.day"), old != day { defaults.removeObject(forKey: "posts.ids." + old) }
        defaults.set(day, forKey: "posts.day")
        seenIDs = Set(defaults.stringArray(forKey: "posts.ids." + day) ?? [])
    }

    /// A post in the feed was on screen. Counted once per day.
    func notePostSeen(_ id: String) {
        loadSeen()
        guard !id.isEmpty, id.count < 64, seenIDs.insert(id).inserted else { return }
        defaults.set(Array(seenIDs), forKey: "posts.ids." + seenDay)
    }

    var postsToday: Int {
        loadSeen()
        var total = seenIDs.count
        #if DEBUG
        // Testing aid: "-debugPosts <n>" pretends that many posts were already seen today.
        total += defaults.integer(forKey: "debugPosts")
        #endif
        return total
    }

    /// Today's time as a clock: "2:47", or "1:02:47" past an hour.
    var todayClock: String {
        let total = Int(todaySeconds)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// Today, as "2026-12-07". Used to remember choices that last until midnight.
    static var today: String { String(key(for: Date()).dropFirst("usage.".count)) }

    var todayText: String {
        let minutes = Int(todaySeconds / 60)
        if minutes < 1 { return "Less than a minute" }
        if minutes < 60 { return "\(minutes) min" }
        return "\(minutes / 60) h \(minutes % 60) min"
    }

    private static func key(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return "usage." + formatter.string(from: date)
    }
}
