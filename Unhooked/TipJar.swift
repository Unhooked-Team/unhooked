import StoreKit
import SwiftUI

/// Apple in-app tips (Settings > Support Unhooked). Five one-off tips, each a consumable product, so
/// anyone can tip more than once. Tips unlock nothing: Unhooked stays the same for everyone.
/// The product ids must match the tips in App Store Connect; Unhooked.storekit has the same five for
/// testing in Xcode without real money.
/// Each tip is also written to a small history on this iPhone only (UserDefaults), so the thank-you
/// notes can be read again and Settings can say thank you. Nothing about it leaves the phone.
@MainActor
final class TipJar: ObservableObject {
    static let shared = TipJar()

    /// Smallest first. Prices come from Apple, in each person's own currency.
    static let productIDs = [
        "com.unhookedteam.unhooked.tip.small",   // €2 Coffee
        "com.unhookedteam.unhooked.tip.medium",  // €5 Takeaway
        "com.unhookedteam.unhooked.tip.large",   // €10 Dinner
        "com.unhookedteam.unhooked.tip.huge",    // €20 Gift
        "com.unhookedteam.unhooked.tip.legend",  // €50 Legend
    ]

    enum Status: Equatable {
        case idle, buying(String), pending, failed(String)
    }

    /// One tip that went through, kept on this iPhone only.
    struct Record: Codable, Identifiable, Equatable {
        let transactionID: UInt64
        let productID: String
        let date: Date
        let amount: Decimal
        let currencyCode: String
        var id: UInt64 { transactionID }
    }

    /// Empty until Apple answers, and stays empty if it can't: then the tip buttons stay hidden,
    /// because App Review rejects buttons that do nothing.
    @Published private(set) var products: [Product] = []
    @Published var status: Status = .idle
    /// The tip whose thank-you is showing now (set when a tip goes through, or when a saved note is opened).
    @Published var thanks: Record?
    @Published private(set) var history: [Record] = []

    private var updates: Task<Void, Never>?
    private var loading = false
    private static let historyKey = "tips.history"

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.historyKey),
           let saved = try? JSONDecoder().decode([Record].self, from: data) {
            history = saved
        }
        #if DEBUG
        debugPreview()
        #endif
    }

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
                await handle(result, fromBuy: true, product: product)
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

    private func handle(_ result: VerificationResult<StoreKit.Transaction>, fromBuy: Bool, product: Product? = nil) async {
        switch result {
        case .verified(let transaction):
            // A tip gives nothing to unlock, so the job is to tell Apple it's done and say thank you.
            await transaction.finish()
            guard transaction.revocationDate == nil, Self.productIDs.contains(transaction.productID) else {
                if fromBuy { status = .idle }
                return
            }
            let record = Record(
                transactionID: transaction.id,
                productID: transaction.productID,
                date: transaction.purchaseDate,
                amount: transaction.price ?? product?.price ?? 0,
                currencyCode: transaction.currency?.identifier
                    ?? product?.priceFormatStyle.currencyCode ?? "EUR")
            save(record)
            status = .idle
            thanks = record
        case .unverified:
            if fromBuy {
                status = .failed("Apple couldn't confirm the tip. If you were charged, Apple will refund it.")
            }
        }
    }

    private func save(_ record: Record) {
        guard !history.contains(where: { $0.transactionID == record.transactionID }) else { return }
        history.append(record)
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: Self.historyKey)
        }
    }

    // MARK: What the tips add up to

    var isSupporter: Bool { !history.isEmpty }

    /// Everything tipped on this iPhone, in the currency of the latest tip ("€35").
    var totalText: String {
        let code = history.last?.currencyCode ?? "EUR"
        let total = history.filter { $0.currencyCode == code }.reduce(Decimal(0)) { $0 + $1.amount }
        return Self.money(total, code)
    }

    /// Share of a year's €99 Apple fee that the tips roughly pay for, 0 to 1. Roughly 70% of a tip
    /// reaches Unhooked once VAT and Apple's 15% are out (€0.70 of €1 in the Netherlands).
    var yearShare: Double {
        let total = history.reduce(0.0) { $0 + NSDecimalNumber(decimal: $1.amount).doubleValue }
        return min(total * 0.7 / 99, 1)
    }

    /// "about 2 months", "about 2 weeks", "a few days" of Unhooked on the App Store.
    var coverText: String {
        let days = yearShare * 365
        if days >= 45 { return "\(Int((days / 30.4).rounded())) months" }
        if days >= 25 { return "1 month" }
        if days >= 10 { return "\(Int((days / 7).rounded())) weeks" }
        return "\(max(1, Int(days.rounded()))) days"
    }

    nonisolated static func money(_ amount: Decimal, _ code: String) -> String {
        amount.formatted(.currency(code: code).precision(.fractionLength(0...2)))
    }

    /// The tip's own name, in case Apple's display name is missing.
    static func fallbackName(_ id: String) -> String {
        switch id {
        case productIDs[0]: return "Coffee"
        case productIDs[1]: return "Takeaway"
        case productIDs[2]: return "Dinner"
        case productIDs[3]: return "Gift"
        default: return "Legend"
        }
    }

    #if DEBUG
    /// Testing aids for screenshots: "-tipHistory demo" fills in three tips,
    /// "-tipThanks small|medium|large|huge|legend" opens that thank-you.
    private func debugPreview() {
        let defaults = UserDefaults.standard
        if defaults.string(forKey: "tipHistory") == "demo" {
            let now = Date()
            history = [
                Record(transactionID: 1, productID: Self.productIDs[0], date: now.addingTimeInterval(-86400 * 20), amount: 2, currencyCode: "EUR"),
                Record(transactionID: 2, productID: Self.productIDs[1], date: now.addingTimeInterval(-86400 * 6), amount: 5, currencyCode: "EUR"),
                Record(transactionID: 3, productID: Self.productIDs[3], date: now.addingTimeInterval(-3600), amount: 20, currencyCode: "EUR"),
            ]
        } else if defaults.string(forKey: "tipHistory") == "none" {
            history = []
        }
        if let which = defaults.string(forKey: "tipThanks"),
           let id = Self.productIDs.first(where: { $0.hasSuffix("." + which) }) {
            let prices: [String: Decimal] = ["small": 2, "medium": 5, "large": 10, "huge": 20, "legend": 50]
            let record = Record(transactionID: 99, productID: id, date: Date(), amount: prices[which] ?? 0, currencyCode: "EUR")
            if !history.contains(where: { $0.productID == id }) { history.append(record) }
            thanks = record
        }
    }
    #endif
}
