import SwiftUI

/// The thin line at the top: time in Unhooked today and the posts seen in the feed today.
/// Past the time chosen in Settings > Time limits it turns red and pulses, as a nudge to stop.
struct UsageBar: View {
    let flashAfter: Int
    /// The colour behind the line (the page's top edge). The text is light on a dark page, dark on a light one.
    let background: UIColor
    let open: () -> Void
    /// Grow with the iPhone's text size. At the standard size they are exactly 14 and 30.
    @ScaledMetric(relativeTo: .subheadline) private var textSize: CGFloat = 14
    @ScaledMetric(relativeTo: .subheadline) private var lineHeight: CGFloat = 30

    private var darkBackground: Bool {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard background.getRed(&r, green: &g, blue: &b, alpha: &a) else { return false }
        return 0.299 * r + 0.587 * g + 0.114 * b < 0.5
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let usage = UsageTracker.shared
            let posts = usage.postsToday
            let over = flashAfter > 0 && usage.todaySeconds >= Double(flashAfter * 60)
            // After "5 more minutes": what is left of the extra time, counting down.
            let store = RuleStore.shared
            let extra = store.dailyLimit > 0 ? store.extraMinutesToday : 0
            let left = Double((store.dailyLimit + extra) * 60) - usage.todaySeconds
            let showsExtra = extra > 0 && left > 0
            Button(action: open) {
                HStack(spacing: 6) {
                    Image(systemName: over ? "exclamationmark.circle" : "timer")
                    Text(usage.todayClock)
                        .monospacedDigit()
                        .contentTransition(.identity)
                        .fixedSize()
                    Text("·")
                    Text(posts == 1 ? "1 post" : "\(posts) posts")
                        .monospacedDigit()
                        .contentTransition(.identity)
                        .fixedSize()
                    if showsExtra {
                        Text("\(UsageBar.clock(left)) left")
                            .monospacedDigit()
                            .contentTransition(.identity)
                            .fixedSize()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 1)
                            .background(Color.orange, in: Capsule())
                            .padding(.leading, 2)
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.3, anchor: .leading).combined(with: .opacity),
                                removal: .opacity))
                    }
                }
                .font(.system(size: textSize, weight: .semibold))
                .foregroundStyle(over ? Color.white : (darkBackground ? Color.white : Color.black).opacity(0.72))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background {
                    if over { PulsingRed() }
                }
                // Whatever is inside stays inside the line while it grows: the orange part is
                // uncovered by the red as it widens, never drawn past its edge.
                .clipShape(Capsule())
                // The line, red included, widens and the orange part grows in with it, in one
                // movement. The numbers themselves change in place, without fading into each other.
                .animation(.spring(response: 0.45, dampingFraction: 0.82), value: showsExtra)
                .frame(maxWidth: .infinity)
                .frame(height: lineHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityLabel("Today: \(usage.todayText), \(posts) posts seen\(extra > 0 && left > 0 ? ", \(UsageBar.clock(left)) of extra time left" : ""). Opens settings.")
        }
    }
}

extension UsageBar {
    /// "4:12" for a number of seconds.
    static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.up)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// The red behind the line when today's time is past the chosen mark. Only its brightness is
/// animated, so it grows and shrinks with the line exactly, and anything inside stays inside it.
private struct PulsingRed: View {
    @State private var dim = false

    var body: some View {
        Capsule()
            .fill(Color.red)
            .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { content in
                content.opacity(dim ? 0.55 : 1)
            }
            .onAppear { dim = true }
    }
}

/// The switches for the line at the top. Used in Settings > Time limits and in the intro.
struct UsageBarSettings: View {
    @ObservedObject var model: WebModel
    var header: String? = nil
    private let store = RuleStore.shared

    var body: some View {
        Section {
            Toggle("Show time and posts at the top", isOn: Binding(
                get: { store.showUsageBar },
                set: { newValue in
                    store.showUsageBar = newValue
                    model.objectWillChange.send()
                }
            ))
        } header: {
            if let header { Text(header) }
        } footer: {
            Text("A small line with your time in Unhooked today and the posts you've scrolled past. Both reset at midnight.")
        }
        if store.showUsageBar {
          Section {
            MinutesField(title: "Flash red after", offLabel: "Never", presets: [10, 15, 20, 30, 45, 60, 90],
                         label: { "\(MinutesField.text($0)) today" },
                         minutes: Binding(
                            get: { store.usageFlashAfter },
                            set: { newValue in
                                store.usageFlashAfter = newValue
                                model.objectWillChange.send()
                            }
                         ))
          } footer: {
              Text("The line turns red and pulses once you've spent this long in Unhooked today.")
          }
        }
    }
}

/// "Need help logging in?" on Instagram's login pages. It sits in its own strip above the page,
/// so it never covers any of Instagram's buttons, and it stays until you are logged in.
struct LoginHelpBar: View {
    /// The page's colour behind it. The bar is drawn dark on a dark page and light on a light one.
    let background: UIColor
    let open: () -> Void
    /// Grow with the iPhone's text size. At the standard size they are exactly 14 and 12.5.
    @ScaledMetric(relativeTo: .subheadline) private var titleSize: CGFloat = 14
    @ScaledMetric(relativeTo: .caption) private var lineSize: CGFloat = 12.5

    private var dark: Bool {
        var white: CGFloat = 0
        background.getWhite(&white, alpha: nil)
        return white < 0.5
    }

    var body: some View {
        // One bar for both questions: the promise is readable without tapping, and a tap opens
        // Help, which has login help, why Instagram opens here and data safety.
        Button(action: open) {
            HStack(spacing: 12) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.green)
                    .frame(width: 34, height: 34)
                    .background(Color.green.opacity(0.18), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text("Unhooked never sees your password")
                        .font(.system(size: titleSize, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text("Why log in here? \u{00B7} Need help logging in?")
                        .font(.system(size: lineSize))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.leading, 8)
            .padding(.trailing, 16)
            .padding(.vertical, 7)
            .background(.regularMaterial, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .environment(\.colorScheme, dark ? .dark : .light)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel("Unhooked never sees your password. Why log in here, and help with logging in.")
    }
}

// MARK: - Picking a time

/// A row for any time setting: a few ready-made choices, plus Custom for any number of hours and minutes.
/// 0 means off.
struct MinutesField: View {
    let title: String
    var offLabel = "Off"
    let presets: [Int]
    /// How one choice reads in the list, e.g. "Every 20 min".
    var label: (Int) -> String = { MinutesField.text($0) }
    @Binding var minutes: Int
    @State private var custom = false

    var body: some View {
        LabeledContent(title) {
            Menu {
                Picker(title, selection: $minutes) {
                    Text(offLabel).tag(0)
                    ForEach(presets, id: \.self) { Text(label($0)).tag($0) }
                }
                Divider()
                Button("Custom\u{2026}") { custom = true }
            } label: {
                HStack(spacing: 4) {
                    Text(minutes == 0 ? offLabel : label(minutes))
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true)
                }
                .foregroundStyle(Color.accentColor)
            }
        }
        .sheet(isPresented: $custom) {
            CustomMinutesSheet(title: title, minutes: $minutes)
                .presentationDetents([.height(340)])
        }
    }

    /// "45 min", "1 h", "1 h 15 min".
    static func text(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let rest = minutes % 60
        return rest == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(rest) min"
    }
}

/// A choice of a number of posts: Off, one of a few counts, or any count from 1 to 500.
struct PostsField: View {
    let title: String
    let presets: [Int]
    @Binding var posts: Int
    @State private var custom = false

    var body: some View {
        LabeledContent(title) {
            Menu {
                Picker(title, selection: $posts) {
                    Text("Off").tag(0)
                    ForEach(presets, id: \.self) { Text("Every \($0) posts").tag($0) }
                }
                Divider()
                Button("Custom\u{2026}") { custom = true }
            } label: {
                HStack(spacing: 4) {
                    Text(posts == 0 ? "Off" : posts == 1 ? "Every post" : "Every \(posts) posts")
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true)
                }
                .foregroundStyle(Color.accentColor)
            }
        }
        .sheet(isPresented: $custom) {
            CustomPostsSheet(title: title, posts: $posts)
                .presentationDetents([.height(340)])
        }
    }
}

private struct CustomPostsSheet: View {
    let title: String
    @Binding var posts: Int
    @Environment(\.dismiss) private var dismiss
    @State private var count = 30

    var body: some View {
        NavigationStack {
            Picker("Posts", selection: $count) {
                ForEach(1...500, id: \.self) { Text("Every \($0) \($0 == 1 ? "post" : "posts")").tag($0) }
            }
            .pickerStyle(.wheel)
            .padding(.horizontal)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set") {
                        posts = count
                        dismiss()
                    }
                }
            }
        }
        .onAppear { if posts > 0 { count = min(500, posts) } }
    }
}

private struct CustomMinutesSheet: View {
    let title: String
    @Binding var minutes: Int
    @Environment(\.dismiss) private var dismiss
    @State private var hours = 0
    @State private var mins = 30

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                Picker("Hours", selection: $hours) {
                    ForEach(0...12, id: \.self) { Text("\($0) h").tag($0) }
                }
                .pickerStyle(.wheel)
                Picker("Minutes", selection: $mins) {
                    ForEach(0...59, id: \.self) { Text("\($0) min").tag($0) }
                }
                .pickerStyle(.wheel)
            }
            .padding(.horizontal)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set") {
                        minutes = max(1, hours * 60 + mins)
                        dismiss()
                    }
                    .disabled(hours == 0 && mins == 0)
                }
            }
        }
        .onAppear {
            if minutes > 0 {
                hours = min(12, minutes / 60)
                mins = minutes % 60
            }
        }
    }
}
