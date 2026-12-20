import StoreKit
import SwiftUI

/// Apple in-app tips (Settings > Support Unhooked). Four one-off tips, each a consumable product, so
/// anyone can tip more than once. Tips unlock nothing: Unhooked stays the same for everyone.
/// The product ids must match the tips in App Store Connect; Unhooked.storekit has the same four for
/// testing in Xcode without real money.
@MainActor
final class TipJar: ObservableObject {
    static let shared = TipJar()

    /// Smallest first. Prices come from Apple, in each person's own currency.
    static let productIDs = [
        "com.unhookedteam.unhooked.tip.small",   // €0.99
        "com.unhookedteam.unhooked.tip.medium",  // €2.99
        "com.unhookedteam.unhooked.tip.large",   // €4.99
        "com.unhookedteam.unhooked.tip.huge",    // €9.99
    ]

    enum Status: Equatable {
        case idle, buying(String), thanks, pending, failed(String)
    }

    /// Empty until Apple answers, and stays empty if it can't: then the tip buttons stay hidden,
    /// because App Review rejects buttons that do nothing.
    @Published private(set) var products: [Product] = []
    @Published var status: Status = .idle

    private var updates: Task<Void, Never>?
    private var loading = false

    private init() {}

    /// Call once at launch. Finishes tips that complete later (Ask to Buy, a bank check),
    /// and any left unfinished if the app closed mid-purchase.
    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                await self?.handle(result, fromBuy: false)
            }
        }
        Task {
            for await result in StoreKit.Transaction.unfinished {
                await handle(result, fromBuy: false)
            }
        }
    }

    func load() async {
        guard products.isEmpty, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let found = try await Product.products(for: Self.productIDs)
            products = found.sorted { $0.price < $1.price }
        } catch {
            products = []
        }
    }

    func buy(_ product: Product) async {
        status = .buying(product.id)
        do {
            switch try await product.purchase() {
            case .success(let result):
                await handle(result, fromBuy: true)
            case .pending:
                status = .pending
            case .userCancelled:
                status = .idle
            @unknown default:
                status = .idle
            }
        } catch {
            status = .failed("The tip didn't go through. Nothing was charged. Please try again later.")
        }
    }

    private func handle(_ result: VerificationResult<StoreKit.Transaction>, fromBuy: Bool) async {
        switch result {
        case .verified(let transaction):
            // A tip gives nothing to unlock, so the only job is to tell Apple it's done.
            await transaction.finish()
            if transaction.revocationDate == nil, Self.productIDs.contains(transaction.productID) {
                status = .thanks
            }
        case .unverified:
            if fromBuy {
                status = .failed("Apple couldn't confirm the tip. If you were charged, Apple will refund it.")
            }
        }
    }

    /// "Small tip" and so on, in case Apple's display name is missing.
    static func fallbackName(_ id: String) -> String {
        switch id {
        case productIDs[0]: return "Small tip"
        case productIDs[1]: return "Kind tip"
        case productIDs[2]: return "Big tip"
        default: return "Huge tip"
        }
    }
}
