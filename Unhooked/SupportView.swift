import SwiftUI

/// Settings > Support Unhooked. Why it is free, what it costs to keep going, and ways to help.
/// The tip buttons are a mock-up until AppInfo.supportURL is filled in and in-app tips exist.
struct SupportView: View {
    @State private var comingSoon = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(.pink)
                    .frame(width: 64, height: 64)
                    .background(Color.pink.opacity(0.15), in: Circle())
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Text("Free for everyone, always")
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                Text("Unhooked is a free, open-source project made by me, an engineering student. All of its code is public, so anyone can check exactly what it does.")
                    .foregroundStyle(.secondary)
                Text("It will stay free for everyone. No paywall, no premium version, no ads. That part will never change.")
                    .foregroundStyle(.secondary)
                Text("I never expect anyone to pay. Just using Unhooked is already enough for me. For anyone who'd like to do more, there are ways to support it below, free ones included.")
                    .foregroundStyle(.secondary)
                Text("Keeping it on the App Store does cost money, so if you ever want to chip in, it helps me add new features and keep Unhooked working as Instagram changes. It's truly appreciated.")
                    .foregroundStyle(.secondary)

                costs

                VStack(spacing: 10) {
                    Button {
                        open(AppInfo.supportURL)
                    } label: {
                        Label("Support on our website", systemImage: "heart.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.pink)
                    Button {
                        comingSoon = true
                    } label: {
                        Label("Leave a tip in the app", systemImage: "cup.and.saucer.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    Text("Completely optional. Apple keeps 15% of tips made in the app, so the website gets more of it to Unhooked.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }

                freeWays

                Text("Thank you for using Unhooked.")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
            }
            .padding(24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Support Unhooked")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Coming soon", isPresented: $comingSoon) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Tips open once Unhooked is on the App Store. Thank you for wanting to help.")
        }
    }

    private var costs: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What it costs to keep going")
                .font(.headline)
            cost("apple.logo", "Apple developer fee", "€99 a year")
            cost("server.rack", "Servers", "€0, there are none")
            cost("lock.fill", "Your data", "Never collected")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func cost(_ symbol: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(title).font(.subheadline)
            Spacer()
            Text(value).font(.subheadline.weight(.semibold))
        }
    }

    private var freeWays: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Free ways to help")
                .font(.headline)
            Text("Worth just as much to me.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let url = URL(string: AppInfo.website), !AppInfo.website.isEmpty {
                ShareLink(item: url) { Label("Tell a friend about Unhooked", systemImage: "square.and.arrow.up") }
            }
            if let code = URL(string: AppInfo.sourceCode), !AppInfo.sourceCode.isEmpty {
                Link(destination: code) { Label("Star it on GitHub", systemImage: "star") }
            }
            if !AppInfo.appStoreID.isEmpty,
               let url = URL(string: "https://apps.apple.com/app/id\(AppInfo.appStoreID)?action=write-review") {
                Link(destination: url) { Label("Rate it on the App Store", systemImage: "hand.thumbsup") }
            }
            if let mail = URL(string: "mailto:\(AppInfo.feedbackEmail)?subject=Idea%20for%20Unhooked") {
                Link(destination: mail) { Label("Send an idea or a bug", systemImage: "envelope") }
            }
        }
        .font(.subheadline)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func open(_ address: String) {
        if let url = URL(string: address), !address.isEmpty {
            UIApplication.shared.open(url)
        } else {
            comingSoon = true
        }
    }
}
