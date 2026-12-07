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

    var body: some View {
        ForEach(BlockToggles.groups, id: \.id) { group in
            let blocks = store.file.blocks.filter { ($0.group ?? "around") == group.id }
            if !blocks.isEmpty {
                Section {
                    ForEach(blocks) { block in
                        Toggle(isOn: binding(for: block)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(block.title)
                                if let detail = block.detail {
                                    Text(block.locked == true ? detail + " Always on." : detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(block.locked == true)
                    }
                } header: {
                    Text(group.title)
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

struct SettingsView: View {
    @ObservedObject var model: WebModel
    @Environment(\.dismiss) private var dismiss
    private let store = RuleStore.shared
    @State private var askReset = false
    @State private var askLogOut = false

    var body: some View {
        NavigationStack {
            Form {
                BlockToggles(model: model)
                ChoicePickers(model: model)

                Section {
                    Toggle("Messages only", isOn: Binding(
                        get: { store.messagesOnly },
                        set: { newValue in
                            store.messagesOnly = newValue
                            model.settingsEdits += 1
                        }
                    ))
                    if store.messagesOnlyToday, !store.messagesOnly {
                        Button("Messages only until midnight. Undo") {
                            store.messagesOnlyToday = false
                            model.settingsEdits += 1
                        }
                    }
                    Picker("Daily limit", selection: Binding(
                        get: { store.dailyLimit },
                        set: { newValue in
                            store.dailyLimit = newValue
                            model.objectWillChange.send()
                        }
                    )) {
                        Text("Off").tag(0)
                        ForEach([15, 30, 45, 60, 90, 120], id: \.self) { Text("\($0) min").tag($0) }
                    }
                    Picker("Break reminder", selection: Binding(
                        get: { store.breakEvery },
                        set: { newValue in
                            store.breakEvery = newValue
                            model.objectWillChange.send()
                        }
                    )) {
                        Text("Off").tag(0)
                        ForEach([10, 15, 20, 30], id: \.self) { Text("Every \($0) min").tag($0) }
                    }
                    LabeledContent("Time today", value: UsageTracker.shared.todayText)
                } header: {
                    Text("Focus")
                } footer: {
                    Text("Messages only: Unhooked opens on your messages, and the feed and search are closed. What friends send you still opens.\n\nDaily limit: when the time is up, you choose between messages only for the rest of the day and five more minutes. Calls and messages-only time are never cut off.\n\nBreak reminder: a line at the top of the screen after that long in one go.")
                }

                Section {
                    Toggle("Greyscale", isOn: Binding(
                        get: { store.greyscale },
                        set: { newValue in
                            store.greyscale = newValue
                            model.settingsEdits += 1
                        }
                    ))
                    Toggle("Haptics", isOn: Binding(
                        get: { store.haptics },
                        set: { newValue in
                            store.haptics = newValue
                            model.objectWillChange.send()
                            Haptics.play(.select)
                        }
                    ))
                } header: {
                    Text("Look and feel")
                } footer: {
                    Text("Greyscale turns everything grey, which makes scrolling less tempting. Haptics are the small taps in the hand when you like, save or send, and on the bottom bar.")
                }

                Section {
                    NavigationLink {
                        LabView(model: model)
                    } label: {
                        Label("Lab", systemImage: "flask")
                    }
                    NavigationLink {
                        AboutView()
                    } label: {
                        Label("About Unhooked", systemImage: "info.circle")
                    }
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                            model.showIntro = true
                        }
                    } label: {
                        Label("Show the intro again", systemImage: "sparkles")
                    }
                } header: {
                    Text("More")
                } footer: {
                    Text("The Lab holds experiments and betas, such as calls.")
                }

                Section {
                    Button("Reset all settings") { askReset = true }
                    Button("Log out of Instagram", role: .destructive) { askLogOut = true }
                } header: {
                    Text("Data")
                } footer: {
                    Text("Unhooked \(AppInfo.version). Changes apply when you close this screen.\nUnhooked is not affiliated with, endorsed by or sponsored by Instagram or Meta.")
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
        }
    }

}
