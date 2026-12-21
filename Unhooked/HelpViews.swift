import SwiftUI

/// Help: login problems, why Instagram opens inside Unhooked, and what Unhooked can and can't see.
/// Opens from the login page, from Settings and from the intro.
struct HelpSheet: View {
    /// Closes Help and opens Settings. Help is the only way into the app's own pages before logging in.
    var openSettings: (() -> Void)? = nil
    /// Closes Help and shows the intro again.
    var showIntro: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var path: [String] = {
        #if DEBUG
        // Testing aid: "-helpPage login|why|safety|support|about" opens Help on that page;
        // "support,notes" goes one step further, to the saved thank-you notes.
        if let page = UserDefaults.standard.string(forKey: "helpPage") { return page.components(separatedBy: ",") }
        #endif
        return []
    }()

    var body: some View {
        NavigationStack(path: $path) {
            HelpList(openSettings: openSettings, showIntro: showIntro)
                .navigationDestination(for: String.self) { page in
                    switch page {
                    case "login": LoginHelpView()
                    case "why": WhyHereView()
                    case "autofill": AutoFillGuideView()
                    case "support": SupportView()
                    case "about": AboutView()
                    case "notes": TipNotesView()
                    default: DataSafetyView()
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}

struct HelpList: View {
    /// Set when Help is opened from outside Settings (the login page): adds a way into Settings.
    var openSettings: (() -> Void)? = nil
    var showIntro: (() -> Void)? = nil

    var body: some View {
        List {
            Section {
                row("Log in faster", "Fill in your saved password with AutoFill.", "key.fill", .orange) {
                    AutoFillGuideView()
                }
                row("Login issues", "Trouble signing in? Start here.", "person.crop.circle.badge.questionmark", .blue) {
                    LoginHelpView()
                }
                row("Why Instagram opens here", "What Unhooked does, and why this way.", "questionmark.circle.fill", .indigo) {
                    WhyHereView()
                }
                row("How your data stays safe", "What we can and can't see.", "lock.shield.fill", .green) {
                    DataSafetyView()
                }
            } footer: {
                Text("Something else? Email \(AppInfo.feedbackEmail).")
            }

            // Reachable here too, since before logging in there is no bottom bar with the gear.
            if openSettings != nil {
                Section {
                    NavigationLink { AboutView() } label: {
                        HStack(spacing: 14) {
                            SettingsIcon(symbol: "info", color: .gray)
                            Text("About Unhooked")
                        }
                    }
                    if let openSettings {
                        Button(action: openSettings) {
                            HStack(spacing: 14) {
                                SettingsIcon(symbol: "gearshape.fill", color: .gray)
                                Text("Settings")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .accessibilityHidden(true)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if let showIntro {
                        Button(action: showIntro) {
                            HStack(spacing: 14) {
                                SettingsIcon(symbol: "sparkles", color: .indigo)
                                Text("Show the intro again")
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    Text("After you log in, all of this is under the gear in the middle of the bottom bar.")
                }
                Section {
                    NavigationLink { SupportView() } label: {
                        HStack(spacing: 14) {
                            SettingsIcon(symbol: "heart.fill", color: .pink)
                            Text("Support Unhooked")
                                .fontWeight(.semibold)
                                .foregroundStyle(.pink)
                        }
                    }
                    .listRowBackground(Color.pink.opacity(0.13))
                }
            }
        }
        .navigationTitle("Help")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row<D: View>(_ title: String, _ subtitle: String, _ symbol: String, _ color: Color,
                              @ViewBuilder destination: @escaping () -> D) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 14) {
                SettingsIcon(symbol: symbol, color: color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold))
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

// MARK: - Login issues

struct LoginHelpView: View {
    private struct Problem: Identifiable {
        let id = UUID()
        let title: String
        let why: String
        let steps: [String]
    }

    private let problems: [Problem] = [
        Problem(title: "Instagram says my password is wrong, but it isn't",
                why: "Instagram is probably checking a sign-in from a new place. Your password is fine.",
                steps: ["Open the Instagram app and approve any \u{201C}Was this you?\u{201D} message.",
                        "Wait a few minutes, then try again here.",
                        "Still stuck? Resetting your password on Instagram usually clears it."]),
        Problem(title: "It asks me to confirm it's me",
                why: "That's Instagram's own security step for a new sign-in.",
                steps: ["Approve it in the Instagram app, or use the code Instagram emailed or texted you.",
                        "Give it a minute, then pull down here to reload."]),
        Problem(title: "My two-factor code isn't coming",
                why: "The code is sent by Instagram, not by Unhooked.",
                steps: ["On the code page, look for \u{201C}Try another way\u{201D} to get it by text, email or WhatsApp.",
                        "Using an authenticator app? The code is in that app.",
                        "Backup codes work too. You'll find them in the Instagram app's two-factor settings."]),
        Problem(title: "It signed me into the wrong account",
                why: "Instagram picked an account that was saved before.",
                steps: ["Open Settings in Unhooked (the gear) and tap Log out of Instagram.",
                        "Type the right username and password yourself instead of picking a saved one."]),
        Problem(title: "I signed in and nothing loads",
                why: "Usually a short hiccup on the way back from Instagram's sign-in.",
                steps: ["Pull down on the page to reload.",
                        "Still blank? Close Unhooked fully and open it again.",
                        "If it stays blank, email us with a screen recording."]),
    ]

    @State private var open: UUID?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("First, the important part")
                        .font(.headline)
                    Text("You sign in on Instagram's own page. Unhooked never sees, sends or stores your password. So when signing in fails, it's almost always Instagram's security checking a new sign-in.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                NavigationLink {
                    AutoFillGuideView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "key.fill").foregroundStyle(.orange).accessibilityHidden(true)
                        Text("Log in faster with AutoFill").font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)

                Text("TAP WHAT YOU'RE SEEING")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)

                ForEach(problems) { problem in
                    card(problem)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Still can't log in?")
                        .font(.headline)
                    Text("Send us a note. A screen recording of what happens helps most.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let mail = URL(string: "mailto:\(AppInfo.feedbackEmail)?subject=Login%20help") {
                        Link(destination: mail) {
                            Label("Email us", systemImage: "envelope.fill")
                                .font(.body.weight(.semibold))
                        }
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.top, 8)
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Login help")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func card(_ problem: Problem) -> some View {
        let isOpen = open == problem.id
        return VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { open = isOpen ? nil : problem.id }
            } label: {
                HStack(alignment: .top) {
                    Text(problem.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 12)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                        .padding(.top, 4)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            if isOpen {
                Text(problem.why)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ForEach(Array(problem.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.blue)
                            .frame(width: 14)
                        Text(step)
                            .font(.subheadline)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - Why Instagram opens here

struct WhyHereView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "questionmark")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.blue)
                    .frame(width: 64, height: 64)
                    .background(Color.blue.opacity(0.15), in: Circle())
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Text("Apple and Instagram don't let other apps change the Instagram app.")
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                Text("So Unhooked opens Instagram's own website, the same one you'd get in Safari, and leaves out Reels and whatever else you switched off.")
                    .foregroundStyle(.secondary)
                Text("Your account, friends and messages are exactly the same. Anything you post or send here shows up in the Instagram app too.")
                    .foregroundStyle(.secondary)
                Text("Unhooked is not affiliated with, endorsed by or sponsored by Instagram or Meta.")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 8)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Why Instagram opens here")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Data safety

struct DataSafetyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(.green)
                    .frame(width: 64, height: 64)
                    .background(Color.green.opacity(0.15), in: Circle())
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Text("We never see your password or what you do.")
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                Text("You sign in on instagram.com itself. The login that keeps you signed in stays on your phone and only ever goes to Instagram. Unhooked has no servers and no accounts, so there is nowhere for your data to go.")
                    .foregroundStyle(.secondary)

                PrivacyLabelCard()

                VStack(alignment: .leading, spacing: 10) {
                    Text("Kept on your phone only")
                        .font(.headline)
                    fact("switch.2", "Your settings.")
                    fact("timer", "Today's time and posts-seen count. Cleared each day.")
                    fact("person.crop.circle", "Your profile picture for the bottom bar.")
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                if let url = URL(string: AppInfo.privacyPolicy) {
                    Link(destination: url) {
                        Label("Privacy policy", systemImage: "arrow.up.right")
                            .labelStyle(TrailingIcon())
                            .font(.body.weight(.semibold))
                    }
                }
                if let source = URL(string: AppInfo.sourceCode), !AppInfo.sourceCode.isEmpty {
                    Link(destination: source) {
                        Label("Check for yourself: the code is open", systemImage: "arrow.up.right")
                            .labelStyle(TrailingIcon())
                            .font(.subheadline)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Data safety")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func fact(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(.green)
                .frame(width: 22)
            Text(text).font(.subheadline)
        }
    }
}

/// Unhooked's App Store privacy label, drawn the way the App Store shows it.
struct PrivacyLabelCard: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.blue)
            Text("Data Not Collected")
                .font(.headline)
                .foregroundStyle(.black)
            Text("The developer does not collect any data from this app.")
                .font(.subheadline)
                .foregroundStyle(.gray)
                .multilineTextAlignment(.center)
            Text("Unhooked's privacy label on the App Store")
                .font(.caption2)
                .foregroundStyle(.gray.opacity(0.8))
                .padding(.top, 2)
        }
        .padding(.vertical, 22)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.title
            configuration.icon.font(.footnote.weight(.bold))
        }
    }
}
