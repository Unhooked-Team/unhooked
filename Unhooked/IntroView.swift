import SwiftUI

/// Shown once, on first launch: what the app does, what to hide, the time line, and the privacy promise.
/// Every page but the last has Skip, which keeps the default choices.
struct IntroView: View {
    @ObservedObject var model: WebModel
    @State private var page: Int = {
        #if DEBUG
        // Testing aid: "-introPage 1" opens the intro on a later page.
        return UserDefaults.standard.integer(forKey: "introPage")
        #else
        return 0
        #endif
    }()
    @State private var showDataSafety = false
    /// Settings opened from the gear on the last page. It opens over the intro, so closing it comes
    /// back to the same page.
    @State private var showSettings = false
    private let lastPage = 5

    var body: some View {
        TabView(selection: $page) {
            welcome.tag(0)
            features.tag(1)
            choose.tag(2)
            time.tag(3)
            privacy.tag(4)
            gearPage.tag(5)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .background(Color(.systemGroupedBackground))
        .overlay(alignment: .topTrailing) {
            if page < lastPage {
                Button("Skip") { model.finishIntro() }
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .accessibilityHint("Keeps the default choices. You can change them in Settings.")
            }
        }
        .animation(.easeInOut(duration: 0.2), value: page)
        .interactiveDismissDisabled()
        .sheet(isPresented: $showSettings) {
            SettingsView(model: model)
        }
        .sheet(isPresented: $showDataSafety) {
            NavigationStack {
                DataSafetyView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showDataSafety = false }
                        }
                    }
            }
        }
    }

    // MARK: Pages

    private var welcome: some View {
        VStack(spacing: 20) {
            Spacer()
            Image("AboutIcon")
                .resizable()
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
            Text("Unhooked")
                .font(.largeTitle.bold())
            Text("Instagram, minus the part that eats your evening.")
                .font(.title3)
                .multilineTextAlignment(.center)
            Text("Your feed, stories and messages stay. Reels are gone.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
            nextButton("Next") { page = 1 }
        }
        .padding(32)
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()
            Text("What you get")
                .font(.title.bold())
            feature("play.slash.fill", .pink, "No Reels", "No Reels tab, and no Reels in your feed or on profiles.")
            feature("person.2.fill", .blue, "Just the people you follow", "Suggested posts and ads can go too.")
            feature("paperplane.fill", .green, "Messages stay", "Chats, stories, and calls as a beta in the Lab.")
            feature("timer", .orange, "See your time", "Time today and posts seen, in a line at the top.")
            feature("hourglass", .purple, "Limits if you want them", "A daily limit, break reminders, or messages only.")
            Spacer()
            nextButton("Next") { page = 2 }
        }
        .padding(32)
    }

    private var choose: some View {
        VStack(spacing: 0) {
            Text("Choose what to hide")
                .font(.title2.bold())
                .padding(.top, 52)
            Text("You can change all of this later.")
                .foregroundStyle(.secondary)
                .padding(.top, 4)
            List {
                BlockToggles(model: model)
                ChoicePickers(model: model)
            }
            .listStyle(.insetGrouped)
            nextButton("Next") { page = 3 }
                .padding(.horizontal, 32)
                .padding(.bottom, 56)
        }
    }

    private var time: some View {
        VStack(spacing: 0) {
            Image(systemName: "timer")
                .font(.system(size: 40))
                .foregroundStyle(.orange)
                .padding(.top, 60)
                .accessibilityHidden(true)
            Text("Keep an eye on your time")
                .font(.title2.bold())
                .padding(.top, 12)
            Text("A small line at the top shows today's time and the posts you've scrolled past.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .padding(.top, 6)
            List {
                UsageBarSettings(model: model)
                Section {
                    MinutesField(title: "Daily limit", presets: [15, 30, 45, 60, 90, 120], minutes: Binding(
                        get: { RuleStore.shared.dailyLimit },
                        set: { newValue in
                            RuleStore.shared.dailyLimit = newValue
                            model.objectWillChange.send()
                        }
                    ))
                } footer: {
                    Text("When it's up, you choose messages only or five more minutes. More in Settings > Time limits.")
                }
            }
            .listStyle(.insetGrouped)
            nextButton("Next") { page = 4 }
                .padding(.horizontal, 32)
                .padding(.bottom, 56)
        }
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            Text("Private by design")
                .font(.title2.bold())
            point("lock.fill", "You log in on Instagram's own page. Unhooked never sees your password.")
            point("iphone", "Nothing leaves your phone. No tracking, no account, no ads of our own.")
            point("gearshape", "Change your choices any time with the gear in the bottom bar.")
            Button {
                showDataSafety = true
            } label: {
                Label("How your data stays safe", systemImage: "lock.shield.fill")
                    .font(.body.weight(.semibold))
            }
            Text("Unhooked is not affiliated with, endorsed by or sponsored by Instagram or Meta.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
            nextButton("Next") { page = 5 }
        }
        .padding(32)
    }

    /// Last page: everything about the app is behind the gear in the middle of the bottom bar.
    private var gearPage: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "gearshape.fill")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Everything's under the gear")
                .font(.title2.bold())
            Text("Settings, help, privacy, time limits and everything about Unhooked: tap the gear in the middle of the bottom bar.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
            nextButton("Continue to Instagram") { model.finishIntro() }
                .padding(.bottom, -16)
            GearPointer { showSettings = true }
            .padding(.bottom, 44)
        }
        .padding(.horizontal, 32)
    }

    // MARK: Pieces

    private func feature(_ symbol: String, _ color: Color, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(color, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(text)
        }
    }

    private func nextButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation { action() }
        } label: {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .padding(.bottom, 40)
    }
}

/// A copy of the bottom bar with an arrow bouncing above the gear in the middle.
private struct GearPointer: View {
    /// Tapping the gear here does what it does in the real bar: closes the intro and opens Settings.
    let open: () -> Void
    @State private var bounce = false

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "arrow.down")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.tint)
                .offset(y: bounce ? 6 : -4)
                .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: bounce)
                .accessibilityHidden(true)
            HStack(spacing: 0) {
                icon("house")
                icon("magnifyingglass")
                Button(action: open) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                        .background(Color.accentColor, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open Settings")
                .frame(maxWidth: .infinity)
                icon("paperplane")
                icon("person.crop.circle")
            }
            .frame(height: 56)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .padding(.horizontal, -16)
        .onAppear { bounce = true }
        .accessibilityElement(children: .contain)
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 21))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}
