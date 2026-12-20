import SwiftUI

/// Settings > Support Unhooked. Why it is free, what it costs to keep going, and ways to help.
/// The paid ways to help appear only once they work: the website button when AppInfo.supportURL is
/// filled in, the in-app tips once Apple returns the tip products (TipJar). App Review rejects buttons that do nothing.
struct SupportView: View {
    @State private var comingSoon = false
    @ObservedObject private var tips = TipJar.shared
    private var inAppTipsReady: Bool { !tips.products.isEmpty }
    private var websiteReady: Bool { !AppInfo.supportURL.isEmpty }
    private var anyPaidWay: Bool { websiteReady || inAppTipsReady }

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
                Text(anyPaidWay
                     ? "I never expect anyone to pay. Just using Unhooked is already enough for me. For anyone who'd like to do more, there are ways to support it below, free ones included."
                     : "I never expect anyone to pay. Just using Unhooked is already enough for me. For anyone who'd like to do more, there are free ways to help below.")
                    .foregroundStyle(.secondary)
                if anyPaidWay {
                    Text("Keeping it on the App Store does cost money, so if you ever want to chip in, it helps me add new features and keep Unhooked working as Instagram changes. It's truly appreciated.")
                        .foregroundStyle(.secondary)
                }

                costs

                if anyPaidWay {
                VStack(spacing: 10) {
                    if websiteReady {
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
                    }
                    if inAppTipsReady {
                        tipButtons
                    }
                    if websiteReady && inAppTipsReady {
                    Text("Completely optional. Apple keeps 15% of tips made in the app, so the website gets more of it to Unhooked.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    }
                }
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
        .task { await tips.load() }
        .alert(tipAlertTitle, isPresented: tipAlertShown) {
            Button("OK", role: .cancel) { tips.status = .idle }
        } message: {
            Text(tipAlertMessage)
        }
        .alert("Coming soon", isPresented: $comingSoon) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Tips open once Unhooked is on the App Store. Thank you for wanting to help.")
        }
    }

    /// One button per tip, smallest first, with Apple's price in the person's own currency.
    private var tipButtons: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Leave a tip")
                .font(.headline)
            Text("A one-off tip through Apple. It unlocks nothing: Unhooked is the same for everyone.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ForEach(Array(tips.products.enumerated()), id: \.element.id) { index, product in
                Button {
                    Task { await tips.buy(product) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: Self.tipSymbols[min(index, Self.tipSymbols.count - 1)])
                            .frame(width: 22)
                            .accessibilityHidden(true)
                        Text(product.displayName.isEmpty ? TipJar.fallbackName(product.id) : product.displayName)
                        Spacer()
                        if tips.status == .buying(product.id) {
                            ProgressView()
                        } else {
                            Text(product.displayPrice)
                                .fontWeight(.semibold)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .tint(.pink)
                .disabled(isBuying)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private static let tipSymbols = ["cup.and.saucer.fill", "takeoutbag.and.cup.and.straw.fill", "fork.knife", "gift.fill"]

    private var isBuying: Bool {
        if case .buying = tips.status { return true }
        return false
    }

    private var tipAlertShown: Binding<Bool> {
        Binding(
            get: {
                switch tips.status {
                case .thanks, .pending, .failed: return true
                default: return false
                }
            },
            set: { if !$0 { tips.status = .idle } }
        )
    }

    private var tipAlertTitle: String {
        switch tips.status {
        case .thanks: return "Thank you!"
        case .pending: return "Waiting for approval"
        case .failed: return "Tip not sent"
        default: return ""
        }
    }

    private var tipAlertMessage: String {
        switch tips.status {
        case .thanks: return "Your tip means a lot. It helps keep Unhooked free and working as Instagram changes."
        case .pending: return "The tip needs approval first (for example Ask to Buy). It goes through once approved."
        case .failed(let message): return message
        default: return ""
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
