import SwiftUI

/// Settings > Lab. Experiments and betas live here, away from the everyday switches.
struct LabView: View {
    @ObservedObject var model: WebModel
    private let store = RuleStore.shared
    /// A switch that is on by default because it works better, waiting for "Turn off" to be confirmed.
    @State private var offWarning: OffWarning?

    private struct OffWarning {
        let name: String
        let keyPath: ReferenceWritableKeyPath<RuleStore, Bool>
        let why: String
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(.yellow)
                        .accessibilityHidden(true)
                    Text("Experimental")
                        .font(.headline)
                    Text("Everything in the Lab is still being tried out. It may be slow, buggy or change without warning. If something breaks, switch it off again.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.yellow.opacity(0.14))
                .accessibilityElement(children: .combine)
            }

            Section {
                Toggle("Calls", isOn: Binding(
                    get: { store.callsBeta },
                    set: { newValue in
                        store.callsBeta = newValue
                        model.calls.settingsChanged()
                        model.settingsEdits += 1
                    }
                ))
                if store.callsBeta {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Last call event")
                        Text(model.calls.lastEvent)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            } header: {
                Text("Beta")
            } footer: {
                Text("Adds a phone button at the top of a chat and rings when someone calls while Unhooked is open.\n\nWhy a beta: Instagram's site for phones has no calls at all. Its site for computers has them. So Unhooked keeps a second copy of Instagram open that says it is a computer. You never see it. It presses Instagram's own call buttons for you. That is slow to start, uses more battery, and can break whenever Instagram changes its site.")
            }

            Section {
                Toggle("Smooth swipe back", isOn: recommended(\.smoothSwipe, "Smooth swipe back",
                    why: "It's on by default because it works better: without it, the page you just left flashes for a moment when you swipe back. Only turn it off if swiping back feels wrong."))
                if !store.smoothSwipe {
                    offNote("Off: the page you just left can flash for a moment when you swipe back.")
                }
            } header: {
                Text("Experiments")
            } footer: {
                Text("When you swipe back, Unhooked shows its own picture of the previous page and holds it until Instagram has finished drawing, so the old page never flashes. If swiping back ever feels wrong, switch this off to get the standard iPhone gesture.")
            }
            Section {
                Toggle("Unhooked's own bottom bar", isOn: recommended(\.ownBar, "Unhooked's own bottom bar",
                    why: "It's on by default because it works better: it answers a tap at once, stays in the messages list and holds the Liquid Glass bar. Without it you get Instagram's own bar back."))
                if !store.ownBar {
                    offNote("Off: Instagram's own bar is back. It reacts more slowly and is missing in the messages list.")
                }
            } footer: {
                Text("Answers a tap at once and is also there in the messages list. Switch it off to get Instagram's bar back, with the gear in the old Reels slot.")
            }
            // Liquid Glass only exists from iOS 26 on: older iPhones never see this switch.
            if RuleStore.glassAvailable {
                Section {
                    Toggle("Liquid Glass bottom bar", isOn: toggle(\.glassBar))
                        .disabled(!store.ownBar)
                } footer: {
                    Text("The bottom bar floats over the page as a capsule of Apple's Liquid Glass, like in Instagram's newest app, and posts scroll on underneath it. Needs Unhooked's own bottom bar. Follows Reduce Transparency in the iPhone's settings.")
                }
            }

            Section {
                Toggle("Hold a message for its menu", isOn: toggle(\.holdMenu))
            } footer: {
                Text("In a chat, press and hold a message: the chat blurs, the message lifts, your reactions sit above it and its options below, as in Instagram's app. Keep your finger down and slide to a reaction or an option, then let go to pick it. Let go without sliding and the menu stays open for a tap.")
            }

            Section {
                Toggle("Live messages", isOn: recommended(\.liveKeyboard, "Live messages",
                    why: "It's on by default because it works better: the messages and the message box move together with the keyboard. Without it the chat jumps when the keyboard opens or closes."))
                if !store.liveKeyboard {
                    offNote("Off: the chat jumps when the keyboard opens or closes.")
                }
            } header: {
                Text("Keyboard")
            } footer: {
                Text("In a chat, the messages and the message box move together with the keyboard. If a chat ever looks wrong when the keyboard opens or closes, switch this off: Unhooked then slides a picture of the chat instead.")
            }

            Section {
                NavigationLink("Troubleshooting") { TroubleshootingView(model: model) }
            } footer: {
                Text("Tools for finding out where a problem comes from. Not needed day to day.")
            }
        }
        .navigationTitle("Lab")
        .navigationBarTitleDisplayMode(.inline)
        .alert(offWarning.map { "Turn off \($0.name)?" } ?? "",
               isPresented: Binding(get: { offWarning != nil }, set: { if !$0 { offWarning = nil } }),
               presenting: offWarning) { warning in
            Button("Turn off", role: .destructive) {
                store[keyPath: warning.keyPath] = false
                model.settingsEdits += 1
                offWarning = nil
            }
            Button("Keep it on", role: .cancel) { offWarning = nil }
        } message: { warning in
            Text(warning.why)
        }
    }

    /// Under a switch that is on by default, while it is off: what is missing now. Stays until it is on again.
    private func offNote(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.footnote)
            .foregroundStyle(.orange)
    }

    /// A switch that is on by default because it works better. Turning it on happens at once; turning
    /// it off asks first, and says why it is on. The switch stays on until "Turn off" is tapped.
    private func recommended(_ keyPath: ReferenceWritableKeyPath<RuleStore, Bool>, _ name: String,
                             why: String) -> Binding<Bool> {
        Binding(
            get: { store[keyPath: keyPath] },
            set: { newValue in
                if newValue {
                    store[keyPath: keyPath] = true
                    model.settingsEdits += 1
                } else {
                    offWarning = OffWarning(name: name, keyPath: keyPath, why: why)
                }
            }
        )
    }

    /// A switch for one of the store's on/off settings. The page is rebuilt when Settings closes.
    private func toggle(_ keyPath: ReferenceWritableKeyPath<RuleStore, Bool>) -> Binding<Bool> {
        Binding(
            get: { store[keyPath: keyPath] },
            set: { newValue in
                store[keyPath: keyPath] = newValue
                model.settingsEdits += 1
            }
        )
    }
}

/// Settings > Lab > Troubleshooting: switches that only help to find out where a problem comes from.
struct TroubleshootingView: View {
    @ObservedObject var model: WebModel
    private let store = RuleStore.shared

    var body: some View {
        Form {
            Section {
                Toggle("Bare mode", isOn: toggle(\.bareMode))
            } footer: {
                Text("Loads Instagram with none of Unhooked's changes, Reels included. Only for checking whether a glitch comes from Unhooked or from Instagram's site. A gear floats bottom right to get back here.")
            }
            Section {
                Toggle("Scroll readout", isOn: toggle(\.scrollReadout))
            } footer: {
                Text("A few lines of small text in the top left corner that show what the scrolling is doing. If the page ever refuses to scroll, take a screenshot while it is stuck.")
            }
        }
        .navigationTitle("Troubleshooting")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toggle(_ keyPath: ReferenceWritableKeyPath<RuleStore, Bool>) -> Binding<Bool> {
        Binding(
            get: { store[keyPath: keyPath] },
            set: { newValue in
                store[keyPath: keyPath] = newValue
                model.settingsEdits += 1
            }
        )
    }
}

/// One line of the About screen: a symbol, what it is about, and a sentence under it.
private struct AboutRow: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 20))
                .foregroundStyle(.tint)
                .frame(width: 28)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Settings > About. What the app is, what changed, and how to reach its maker.
/// The contact rows come from AppInfo and stay hidden until they are filled in there.
struct AboutView: View {
    @ObservedObject private var tips = TipJar.shared

    var body: some View {
        Form {
            Section {
                VStack(spacing: 4) {
                    Image("AboutIcon")
                        .resizable()
                        .frame(width: 76, height: 76)
                        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                        .padding(.bottom, 8)
                        .accessibilityHidden(true)
                    Text("Unhooked")
                        .font(.title2.weight(.bold))
                    Text("Instagram without Reels")
                        .foregroundStyle(.secondary)
                    Text("Version \(AppInfo.version)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                    if !AppInfo.madeBy.isEmpty {
                        Text(AppInfo.madeBy)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if tips.isSupporter {
                        Text("And now supported by you. Thank you for tipping \(tips.totalText)!")
                            .font(.footnote)
                            .foregroundStyle(.pink)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }

            Section {
                AboutRow(symbol: "lock.fill", title: "Between you and Instagram",
                         text: "Your login, messages and photos never pass through Unhooked.")
                AboutRow(symbol: "eye.slash.fill", title: "Nothing is collected",
                         text: "No server of its own, no ads, no tracking.")
                AboutRow(symbol: "iphone", title: "Kept on this iPhone",
                         text: "Your settings and the time counter stay here.")
                NavigationLink {
                    DataSafetyView()
                } label: {
                    Label("How your data stays safe", systemImage: "lock.shield.fill")
                }
                if let url = URL(string: AppInfo.privacyPolicy), !AppInfo.privacyPolicy.isEmpty {
                    Link(destination: url) { Label("Privacy policy", systemImage: "doc.text") }
                }
            } header: {
                Text("Privacy")
            }

            Section {
                AboutRow(symbol: "arrow.triangle.2.circlepath", title: "Instagram changes its site often",
                         text: "If something hidden shows up again, or a page looks broken, an update of Unhooked is usually all it takes.")
                AboutRow(symbol: "phone.fill", title: "Calls are a beta",
                         text: "Instagram's site for phones has none. Switch them on in the Lab.")
            } header: {
                Text("Good to know")
            }

            if hasContact {
                Section {
                    if let url = feedbackURL {
                        Link(destination: url) { Label("Send a suggestion or report a bug", systemImage: "envelope") }
                    }
                    if let url = URL(string: AppInfo.website), !AppInfo.website.isEmpty {
                        Link(destination: url) { Label("Website", systemImage: "globe") }
                        ShareLink(item: url) { Label("Share Unhooked", systemImage: "square.and.arrow.up") }
                    }
                    if !AppInfo.appStoreID.isEmpty,
                       let url = URL(string: "https://apps.apple.com/app/id\(AppInfo.appStoreID)?action=write-review") {
                        Link(destination: url) { Label("Rate Unhooked", systemImage: "star") }
                    }
                } header: {
                    Text("Contact")
                } footer: {
                    Text("For a bug, screenshots or a screen recording help the most. The more detail the better: what you tapped, what you expected, and what happened instead.")
                }
            }

            Section {
                NavigationLink {
                    SupportView()
                } label: {
                    Label("Support Unhooked", systemImage: "heart.fill")
                        .fontWeight(.semibold)
                        .foregroundStyle(.pink)
                }
                .listRowBackground(Color.pink.opacity(0.13))
            } footer: {
                Text("Unhooked is free for everyone and always will be.")
            }

            Section {
                NavigationLink("What's new") { WhatsNewView() }
            } footer: {
                Text("Unhooked is not affiliated with, endorsed by or sponsored by Instagram or Meta.")
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var hasContact: Bool {
        !(AppInfo.feedbackEmail.isEmpty && AppInfo.website.isEmpty)
    }

    /// A new email with the subject and the app version already filled in.
    private var feedbackURL: URL? {
        guard !AppInfo.feedbackEmail.isEmpty else { return nil }
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = AppInfo.feedbackEmail
        parts.queryItems = [
            URLQueryItem(name: "subject", value: "Unhooked \(AppInfo.version)"),
            URLQueryItem(name: "body", value: "What happened (or your idea):\n\n\nWhat you expected:\n\n\nScreenshots or a screen recording help a lot, add them if you can.\n\nUnhooked \(AppInfo.version), iOS \(UIDevice.current.systemVersion)\n"),
        ]
        return parts.url
    }
}

/// Settings > About > What's new: the list of changes, version by version.
struct WhatsNewView: View {
    var body: some View {
        Form {
            ForEach(AppInfo.changes, id: \.version) { change in
                Section {
                    ForEach(change.lines, id: \.self) { line in
                        Text(line)
                    }
                } header: {
                    Text("Version \(change.version)")
                }
            }
        }
        .navigationTitle("What's new")
        .navigationBarTitleDisplayMode(.inline)
    }
}
