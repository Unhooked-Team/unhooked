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
