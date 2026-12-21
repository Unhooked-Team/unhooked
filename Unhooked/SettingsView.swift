import SwiftUI

/// The switches, one per block in rules.json. Shared by Settings and the intro.
struct BlockToggles: View {
    @ObservedObject var model: WebModel
    private let store = RuleStore.shared

    /// The sections, in the order they are shown. A switch names its section in rules.json ("group").
    private static let groups: [(id: String, title: String)] = [
        ("always", "Always hidden"),
        ("feed", "Hide in your feed"),
        ("around", "Hide around Instagram"),
    ]

    /// Which sections to show. nil: all of them (the intro). Screens of their own for one section keep
    /// the heading too ("Hide in your feed"): it says that a switch that is on hides (W, 10 Dec 2026).
    var only: [String]? = nil
    var headings = true

    /// The switches of one section.
    static func blocks(in group: String) -> [Block] {
        RuleStore.shared.file.blocks.filter { ($0.group ?? "around") == group }
    }

    /// How many of a section's switches are on, in words, for the row that leads to it.
    static func summary(of group: String) -> String {
        let on = blocks(in: group).filter { RuleStore.shared.isOn($0) }.count
        return on == 0 ? "Nothing hidden" : "\(on) hidden"
    }

    var body: some View {
        ForEach(BlockToggles.groups.filter { only == nil || only!.contains($0.id) }, id: \.id) { group in
            let blocks = BlockToggles.blocks(in: group.id)
            if !blocks.isEmpty {
                Section {
                    ForEach(blocks) { block in
                        Toggle(isOn: binding(for: block)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(block.title)
                                if let detail = block.detail {
                                    Text(block.locked == true ? detail + " Always hidden." : detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(block.locked == true)
                    }
                } header: {
                    if headings { Text(group.title) }
                }
            }
        }
    }

    private func binding(for block: Block) -> Binding<Bool> {
        Binding(
            get: { store.isOn(block) },
            set: { newValue in
                store.setOn(newValue, for: block)
                model.settingsEdits += 1
            }
        )
    }
}

/// Settings with more than two positions, such as what to do with Reels sent in messages.
struct ChoicePickers: View {
    @ObservedObject var model: WebModel
    private let store = RuleStore.shared

    var body: some View {
        ForEach(store.file.choices) { choice in
            Section {
                Picker(choice.title, selection: binding(for: choice)) {
                    ForEach(choice.options) { option in
                        Text(option.title).tag(option.value)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text(choice.title)
            }
        }
    }

    private func binding(for choice: Choice) -> Binding<String> {
        Binding(
            get: { store.value(of: choice) },
            set: { newValue in
                store.setValue(newValue, for: choice)
                model.settingsEdits += 1
            }
        )
    }
}

/// A small coloured square with a symbol in it, as in the iPhone's own Settings.
struct SettingsIcon: View {
    let symbol: String
    let color: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 29, height: 29)
            .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A row of the first Settings screen that leads to a screen of its own:
/// the square, the name, and on the right what is set there now.
struct SettingsLink<Destination: View>: View {
    let title: String
    let symbol: String
    let color: Color
    var value: String = ""
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 12) {
                SettingsIcon(symbol: symbol, color: color)
                Text(title)
                Spacer(minLength: 8)
                Text(value)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

/// Settings. The first screen is short: one row per subject, each leading to a screen of its own,
/// with the one switch people flip most (Messages only) kept at hand.
struct SettingsView: View {
    @ObservedObject var model: WebModel
    @ObservedObject private var tips = TipJar.shared
    @Environment(\.dismiss) private var dismiss
    private let store = RuleStore.shared
    @State private var askReset = false
    @State private var askLogOut = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            Form {
                Section {
                    SettingsLink(title: "Feed", symbol: "rectangle.stack.fill", color: .blue,
                                 value: BlockToggles.summary(of: "feed")) {
                        HideSettings(model: model, group: "feed", title: "Feed",
                                     note: "A switch that is on hides that part. Changes apply when you close Settings.")
                    }
                    SettingsLink(title: "Reels", symbol: "play.rectangle.fill", color: .pink, value: reelsSummary) {
                        ReelsSettings(model: model)
                    }
                    SettingsLink(title: "Around Instagram", symbol: "square.grid.2x2.fill", color: .purple,
                                 value: BlockToggles.summary(of: "around")) {
                        HideSettings(model: model, group: "around", title: "Around Instagram",
                                     note: "Search, profiles and the banners Instagram puts on its pages. A switch that is on hides that part.")
                    }
                } header: {
                    Text("What Instagram shows")
                }

                Section {
                    // On also when the limit screen turned it on until midnight. Off switches both off.
                    Toggle(isOn: Binding(
                        get: { store.messagesOnly || store.messagesOnlyToday },
                        set: { newValue in
                            store.messagesOnly = newValue
                            if !newValue { store.messagesOnlyToday = false }
                            model.settingsEdits += 1
                        }
                    )) {
                        HStack(spacing: 12) {
                            SettingsIcon(symbol: "paperplane.fill", color: .green)
                            Text("Messages only")
                        }
                    }
                    if store.messagesOnlyToday, !store.messagesOnly {
                        Text("Turned on until midnight, when today's limit was reached.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    SettingsLink(title: "Time limits", symbol: "hourglass", color: .orange, value: limitsSummary) {
                        LimitSettings(model: model)
                    }
                } header: {
                    Text("Focus")
                } footer: {
                    Text("Messages only opens Unhooked on your messages and closes the feed and search.")
                }

                Section {
                    SettingsLink(title: "Look and feel", symbol: "paintbrush.fill", color: .indigo, value: lookSummary) {
                        LookSettings(model: model)
                    }
                    SettingsLink(title: "Lab", symbol: "flask.fill", color: .teal,
                                 value: store.callsBeta ? "Calls on" : "") {
                        LabView(model: model)
                    }
                } header: {
                    Text("App")
                }

                Section {
                    SettingsLink(title: "Help", symbol: "questionmark", color: .blue, value: "") {
                        HelpList()
                    }
                    SettingsLink(title: "How your data stays safe", symbol: "lock.shield.fill", color: .green, value: "") {
                        DataSafetyView()
                    }
                    SettingsLink(title: "About Unhooked", symbol: "info", color: .gray, value: AppInfo.version) {
                        AboutView()
                    }
                }

                // On its own, lightly tinted, so it is easy to spot.
                Section {
                    NavigationLink {
                        SupportView()
                    } label: {
                        HStack(spacing: 12) {
                            SettingsIcon(symbol: "heart.fill", color: .pink)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Support Unhooked")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.pink)
                                if tips.isSupporter {
                                    Text("Thank you for supporting!")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .listRowBackground(Color.pink.opacity(0.13))
                }
                .id("support")

                Section {
                    Button("Show the intro again") {
                        // When the intro ends, Settings comes back (and from there, Help if
                        // Settings was opened from Help).
                        model.afterIntro = .settings
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                            model.showIntro = true
                        }
                    }
                    Button("Reset all settings") { askReset = true }
                    Button("Log out of Instagram", role: .destructive) { askLogOut = true }
                } footer: {
                    Text("Unhooked is not affiliated with, endorsed by or sponsored by Instagram or Meta.")
                }
            }
            .alert("Reset all settings?", isPresented: $askReset) {
                Button("Reset", role: .destructive) {
                    store.resetAll()
                    model.calls.settingsChanged()
                    model.settingsEdits += 1
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Every switch goes back to how it was on first launch. You stay logged in.")
            }
            .alert("Log out of Instagram?", isPresented: $askLogOut) {
                Button("Log out", role: .destructive) {
                    dismiss()
                    model.logOut()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the Instagram login and everything Instagram saved in Unhooked. Your settings stay.")
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            #if DEBUG
            .onAppear {
                // Screenshot probes: -settingsScroll support
                if UserDefaults.standard.string(forKey: "settingsScroll") == "support" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        proxy.scrollTo("support", anchor: .center)
                    }
                }
            }
            #endif
            }
        }
    }

    // What is set now, in a word or two, for the right-hand side of each row.

    private var reelsSummary: String {
        guard let choice = store.file.choices.first(where: { $0.id == "dmReels" }) else { return "Hidden" }
        switch store.value(of: choice) {
        case "none": return "Hidden, none in messages"
        case "free": return "Hidden, free in messages"
        default: return "Hidden"
        }
    }

    /// Everything that is on, in short: "Timer · 30 min a day · Break 20 min".
    private var limitsSummary: String {
        var parts: [String] = []
        if store.showUsageBar { parts.append("Timer") }
        if store.dailyLimit > 0 { parts.append("\(MinutesField.text(store.dailyLimit)) a day") }
        if store.breakEvery > 0 { parts.append("Break \(MinutesField.text(store.breakEvery))") }
        if store.postReminderEvery > 0 { parts.append(store.postReminderEvery == 1 ? "Every post" : "\(store.postReminderEvery) posts") }
        return parts.isEmpty ? "Off" : parts.joined(separator: " \u{00B7} ")
    }

    private var lookSummary: String {
        store.greyscale ? "Greyscale" : ""
    }
}

/// Settings > Feed, and Settings > Around Instagram: the switches of one section.
struct HideSettings: View {
    @ObservedObject var model: WebModel
    let group: String
    let title: String
    let note: String

    var body: some View {
        Form {
            BlockToggles(model: model, only: [group])
            Section {
            } footer: {
                Text(note)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Settings > Reels: the one thing that cannot be switched back on, and what happens to Reels friends send.
struct ReelsSettings: View {
    @ObservedObject var model: WebModel

    var body: some View {
        Form {
            BlockToggles(model: model, only: ["always"])
            ChoicePickers(model: model)
        }
        .navigationTitle("Reels")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Settings > Time limits.
struct LimitSettings: View {
    @ObservedObject var model: WebModel
    private let store = RuleStore.shared

    var body: some View {
        Form {
            Section {
                LabeledContent("Today so far", value: UsageTracker.shared.todayText)
                LabeledContent("Posts seen today", value: "\(UsageTracker.shared.postsToday)")
            }
            UsageBarSettings(model: model, header: "At the top of the screen")
            Section {
                MinutesField(title: "Daily limit", presets: [15, 30, 45, 60, 90, 120], minutes: Binding(
                    get: { store.dailyLimit },
                    set: { newValue in
                        store.dailyLimit = newValue
                        model.objectWillChange.send()
                    }
                ))
            } footer: {
                Text("When the time is up, you choose between messages only for the rest of the day and five more minutes. Calls and messages-only time are never cut off.")
            }
            Section {
                MinutesField(title: "Break reminder", presets: [10, 15, 20, 30],
                             label: { "Every \(MinutesField.text($0))" },
                             minutes: Binding(
                                get: { store.breakEvery },
                                set: { newValue in
                                    store.breakEvery = newValue
                                    model.objectWillChange.send()
                                }
                             ))
            } footer: {
                Text("A line at the top of the screen after that long in one go.")
            }
            Section {
                PostsField(title: "Scroll reminder", presets: [25, 50, 75, 100, 150, 200], posts: Binding(
                    get: { store.postReminderEvery },
                    set: { newValue in
                        store.postReminderEvery = newValue
                        model.objectWillChange.send()
                    }
                ))
            } footer: {
                Text("Each time you pass that many posts in your feed today, Unhooked asks if you're done for now. You can always keep scrolling.")
            }
        }
        .navigationTitle("Time limits")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Settings > Look and feel.
struct LookSettings: View {
    @ObservedObject var model: WebModel
    private let store = RuleStore.shared

    var body: some View {
        Form {
            Section {
                Toggle("Greyscale", isOn: Binding(
                    get: { store.greyscale },
                    set: { newValue in
                        store.greyscale = newValue
                        model.settingsEdits += 1
                    }
                ))
            } footer: {
                Text("Turns everything grey, which makes scrolling less tempting.")
            }
            Section {
                Toggle("Haptics", isOn: Binding(
                    get: { store.haptics },
                    set: { newValue in
                        store.haptics = newValue
                        model.objectWillChange.send()
                        Haptics.play(.select)
                    }
                ))
            } footer: {
                Text("The small taps in the hand when you like, save or send, and on the bottom bar.")
            }
        }
        .navigationTitle("Look and feel")
        .navigationBarTitleDisplayMode(.inline)
    }
}
