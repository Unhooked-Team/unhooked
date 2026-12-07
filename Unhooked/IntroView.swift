import SwiftUI

/// Shown once, on first launch: what the app does, what to block, and the privacy promise.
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

    var body: some View {
        TabView(selection: $page) {
            welcome.tag(0)
            choose.tag(1)
            privacy.tag(2)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .background(Color(.systemGroupedBackground))
        .interactiveDismissDisabled()
    }

    private var welcome: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "play.slash.fill")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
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

    private var choose: some View {
        VStack(spacing: 0) {
            Text("Choose what to hide")
                .font(.title2.bold())
                .padding(.top, 32)
            Text("You can change all of this later.")
                .foregroundStyle(.secondary)
                .padding(.top, 4)
            List {
                BlockToggles(model: model)
                ChoicePickers(model: model)
            }
            .listStyle(.insetGrouped)
            nextButton("Next") { page = 2 }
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
            Text("Unhooked is not affiliated with, endorsed by or sponsored by Instagram or Meta.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
            nextButton("Continue to Instagram") { model.finishIntro() }
        }
        .padding(32)
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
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
