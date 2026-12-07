import SwiftUI

/// Settings > Lab. Experiments and betas live here, away from the everyday switches.
struct LabView: View {
    @ObservedObject var model: WebModel
    private let store = RuleStore.shared

    var body: some View {
        Form {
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
                Toggle("Smooth swipe back", isOn: toggle(\.smoothSwipe))
                Toggle("Unhooked's own bottom bar", isOn: toggle(\.ownBar))
            } header: {
                Text("Experiments")
            } footer: {
                Text("When you swipe back, Unhooked shows its own picture of the previous page and holds it until Instagram has finished drawing, so the old page never flashes. If swiping back ever feels wrong, switch this off to get the standard iPhone gesture.\n\nUnhooked's own bottom bar answers a tap at once and is also there in the messages list. Switch it off to get Instagram's bar back, with the gear in the old Reels slot.")
            }

            Section {
                Toggle("Bare mode", isOn: toggle(\.bareMode))
                Toggle("Scroll readout", isOn: toggle(\.scrollReadout))
            } header: {
                Text("Testing")
            } footer: {
                Text("Bare mode loads Instagram with none of Unhooked's changes, Reels included. It is only for checking whether a glitch comes from Unhooked or from Instagram's site. A gear floats bottom right to get back here.\n\nScroll readout puts a few lines of small text in the top left corner that show what the scrolling is doing. If the page ever refuses to scroll, take a screenshot while it is stuck.")
            }
        }
        .navigationTitle("Lab")
        .navigationBarTitleDisplayMode(.inline)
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

/// Settings > About. What the app is, what changed, and how to reach its maker.
/// The contact rows come from AppInfo and stay hidden until they are filled in there.
struct AboutView: View {
    var body: some View {
        Form {
            Section {
                VStack(spacing: 6) {
                    Text("Unhooked")
                        .font(.title2.weight(.bold))
                    Text("Version \(AppInfo.version)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if !AppInfo.madeBy.isEmpty {
                        Text(AppInfo.madeBy)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Text("Instagram without Reels.")
                        .font(.subheadline)
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }

            if hasContact {
                Section {
                    if let url = feedbackURL {
                        Link(destination: url) { Label("Send a suggestion or report a bug", systemImage: "envelope") }
                    }
                    if let url = URL(string: AppInfo.website), !AppInfo.website.isEmpty {
                        Link(destination: url) { Label("Website and source code", systemImage: "globe") }
                        ShareLink(item: url) { Label("Share Unhooked", systemImage: "square.and.arrow.up") }
                    }
                    if !AppInfo.appStoreID.isEmpty,
                       let url = URL(string: "https://apps.apple.com/app/id\(AppInfo.appStoreID)?action=write-review") {
                        Link(destination: url) { Label("Rate Unhooked", systemImage: "star") }
                    }
                    if let url = URL(string: AppInfo.privacyPolicy), !AppInfo.privacyPolicy.isEmpty {
                        Link(destination: url) { Label("Privacy and support", systemImage: "hand.raised") }
                    }
                } header: {
                    Text("Contact")
                }
            }

            Section {
                Text("Unhooked shows instagram.com and hides parts of it. Your login, messages and photos stay between you and Instagram. Unhooked has no server of its own, shows no ads and collects nothing about you. Your settings and the time counter are kept on this iPhone only.")
            } header: {
                Text("Privacy")
            }

            Section {
                Text("Unhooked changes how Instagram's website looks, and Instagram changes that website often. When something that used to be hidden shows up again, or a page looks broken, an update of Unhooked is usually all it takes.\n\nCalls are the hard case: Instagram's site for phones has none. They are in the Lab as a beta.")
            } header: {
                Text("Good to know")
            }

            ForEach(AppInfo.changes, id: \.version) { change in
                Section {
                    ForEach(change.lines, id: \.self) { line in
                        Label(line, systemImage: "plus.circle.fill")
                            .font(.subheadline)
                    }
                } header: {
                    Text("What's new in \(change.version)")
                }
            }

            Section {
            } footer: {
                Text("Unhooked is not affiliated with, endorsed by or sponsored by Instagram or Meta.")
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var hasContact: Bool {
        !(AppInfo.feedbackEmail.isEmpty && AppInfo.website.isEmpty && AppInfo.privacyPolicy.isEmpty)
    }

    /// A new email with the subject and the app version already filled in.
    private var feedbackURL: URL? {
        guard !AppInfo.feedbackEmail.isEmpty else { return nil }
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = AppInfo.feedbackEmail
        parts.queryItems = [URLQueryItem(name: "subject", value: "Unhooked \(AppInfo.version)")]
        return parts.url
    }
}
