import SwiftUI

/// The thin line at the top: time in Unhooked today and the posts seen in the feed today.
/// Past the time chosen in Settings > Time limits it turns red and pulses, as a nudge to stop.
struct UsageBar: View {
    let flashAfter: Int
    /// The colour behind the line (the page's top edge). The text is light on a dark page, dark on a light one.
    let background: UIColor
    let open: () -> Void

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
                // The line widens and the orange part grows in with it, in one movement.
                // The numbers themselves change in place, without fading into each other.
                .animation(.spring(response: 0.45, dampingFraction: 0.82), value: showsExtra)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(over ? Color.white : (darkBackground ? Color.white : Color.black).opacity(0.72))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background {
                    if over { Capsule().fill(Color.red).modifier(Pulse(on: true)) }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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

/// A slow fade in and out, only while switched on.
private struct Pulse: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on {
            content.phaseAnimator([1.0, 0.55]) { view, phase in
                view.opacity(phase)
            } animation: { _ in .easeInOut(duration: 0.8) }
        } else {
            content
        }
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

/// "Need help logging in?" over Instagram's login page. The minus button shrinks it to a small "?".
struct LoginHelpBar: View {
    @AppStorage("loginHelp.collapsed") private var collapsed = false
    let open: () -> Void

    var body: some View {
        Group {
            if collapsed {
                HStack {
                    Spacer()
                    Button(action: open) {
                        Image(systemName: "questionmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.blue)
                            .frame(width: 40, height: 40)
                            .background(.regularMaterial, in: Circle())
                    }
                    .accessibilityLabel("Help with logging in")
                }
                .padding(.trailing, 16)
            } else {
                HStack(spacing: 12) {
                    Button(action: open) {
                        HStack(spacing: 12) {
                            Image(systemName: "questionmark")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(.blue)
                                .frame(width: 38, height: 38)
                                .background(Color.blue.opacity(0.18), in: Circle())
                            Text("Need help logging in?")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.primary)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { collapsed = true }
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 34, height: 34)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }
                    .accessibilityLabel("Make smaller")
                }
                .padding(.leading, 8)
                .padding(.trailing, 10)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule())
                .padding(.horizontal, 16)
            }
        }
        .padding(.top, 8)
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
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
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
