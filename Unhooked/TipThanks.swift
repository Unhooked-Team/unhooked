import SwiftUI

/// The thank-you for each tip, the supporter card on Support Unhooked and the list of saved notes.
/// The €2 and €5 tips get a half sheet; €10, €20 and €50 get a full screen with a signed note and a
/// ring of what the tips paid for. Everything here comes from TipJar's history on this iPhone.
@MainActor
enum TipNote {
    static func symbol(_ id: String) -> String {
        switch suffix(id) {
        case "small": return "cup.and.saucer.fill"
        case "medium": return "takeoutbag.and.cup.and.straw.fill"
        case "large": return "fork.knife"
        case "huge": return "gift.fill"
        default: return "trophy.fill"
        }
    }

    /// €10 and up get the full screen.
    static func isBig(_ id: String) -> Bool { ["large", "huge", "legend"].contains(suffix(id)) }

    /// Which tip this was (1, 2, 3...), for the first, second and third-or-later messages.
    private static func number(_ record: TipJar.Record) -> Int { TipJar.shared.number(of: record) }

    /// Title on the small sheet.
    static func title(_ record: TipJar.Record) -> String {
        let n = number(record)
        if suffix(record.productID) == "medium" {
            return n == 1 ? "That's really kind" : n == 2 ? "Back again?" : "You again!"
        }
        return n == 1 ? "Thank you!" : n == 2 ? "Thank you again!" : "A regular!"
    }

    static func message(_ record: TipJar.Record) -> String {
        let n = number(record)
        switch suffix(record.productID) {
        case "small":
            if n == 2 { return "You came back for another one! Thank you, that really means a lot." }
            if n > 2 { return "That's tip number \(n)! You're a regular now. Thank you for sticking with Unhooked." }
            return "Thank you for being one of the people who keeps this app free."
        case "medium":
            if n == 2 { return "A second tip! I honestly didn't think anyone would tip twice. Thank you so much!" }
            if n > 2 { return "\(n) tips from you now. I really don't take that for granted. Thank you!" }
            let amount = record.currencyCode == "EUR" && record.amount == 5
                ? "Five euros" : TipJar.money(record.amount, record.currencyCode)
            return "\(amount) from someone who didn't have to. That truly means a lot!"
        case "large":
            if n == 2 { return "Your second tip, and this one alone pays for almost a month of Unhooked. Thank you for coming back!" }
            if n > 2 { return "Tip number \(n)! At this point you've basically adopted Unhooked. Thank you so much!" }
            return "That's almost a month of Unhooked on the App Store, paid by you."
        case "huge":
            if n == 2 { return "Two tips now, and this one is nearly two months of Unhooked on its own! Thank you so much for coming back! ❤️" }
            if n > 2 { return "\(n) tips?! You're basically part of Unhooked at this point. Thank you so much, this one's for you! ❤️" }
            return "Wow... you just tipped nearly two months' worth of Unhooked on the App Store! Thank you so much! The next update is dedicated to you! ❤️"
        default:
            if n == 2 { return "You'd already tipped, and now this?! I don't know what to say... thank you, truly. You've done more for Unhooked than I can put into words, and I promise I'll keep it free, open source and getting better. ❤️❤️❤️" }
            if n > 2 { return "\(n) tips, and now a legendary one. You're carrying this app, and I won't forget it. Thank you from the bottom of my heart. ❤️❤️❤️" }
            return "From the bottom of my heart, thank you so much. Your tip truly means the world to me... it's hard to put into words just how grateful I am. For now, I can promise you I'll keep this app free, open source, and available to as many people as possible. ❤️❤️❤️"
        }
    }

    private static func suffix(_ id: String) -> String { id.components(separatedBy: ".").last ?? "" }
}

/// Shows the right thank-you for a record: a half sheet for small tips, a full screen for big ones.
struct TipThanksPresenter: ViewModifier {
    @Binding var record: TipJar.Record?

    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(
                get: { record.flatMap { TipNote.isBig($0.productID) ? nil : $0 } },
                set: { record = $0 })) { TipThanksSheet(record: $0) }
            .fullScreenCover(item: Binding(
                get: { record.flatMap { TipNote.isBig($0.productID) ? $0 : nil } },
                set: { record = $0 })) { TipThanksScreen(record: $0) }
    }
}

extension View {
    func tipThanks(_ record: Binding<TipJar.Record?>) -> some View { modifier(TipThanksPresenter(record: record)) }
}

/// €2 and €5: a half sheet.
struct TipThanksSheet: View {
    let record: TipJar.Record
    @Environment(\.dismiss) private var dismiss
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: TipNote.symbol(record.productID))
                .font(.system(size: 28))
                .foregroundStyle(.pink)
                .frame(width: 64, height: 64)
                .background(Color.pink.opacity(0.15), in: Circle())
                .accessibilityHidden(true)
            Text(TipNote.title(record))
                .font(.title2.weight(.bold))
            Text(TipNote.message(record))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                dismiss()
            } label: {
                Text("You're welcome")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(.pink)
            .padding(.top, 6)
        }
        .padding(28)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: appeared)
        .onAppear { appeared = true }
    }
}

/// €10, €20 and €50: a full screen with a signed note and the ring.
struct TipThanksScreen: View {
    let record: TipJar.Record
    @ObservedObject private var tips = TipJar.shared
    @Environment(\.dismiss) private var dismiss
    @State private var appeared = false

    var body: some View {
        GeometryReader { geo in
        ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 18) {
                    ForEach(0..<3, id: \.self) { _ in
                        Image(systemName: "sparkles")
                    }
                }
                .font(.system(size: 18))
                .foregroundStyle(.pink.opacity(0.8))
                .accessibilityHidden(true)

                Image(systemName: TipNote.symbol(record.productID))
                    .font(.system(size: 34))
                    .foregroundStyle(.pink)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 14) {
                    Text(TipNote.message(record))
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("– Panagis")
                        .font(.system(.title3, design: .serif).italic())
                        .foregroundStyle(.pink)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                TipRing(share: TipJar.share(of: record), text: "+" + TipJar.coverText(of: record),
                        label: "This tip pays for about \(TipJar.coverText(of: record)) of Unhooked on the App Store")
                    .frame(width: 112, height: 112)
                    .padding(.top, 4)
                Text("This tip ≈ \(TipJar.coverText(of: record)) of Unhooked on the App Store")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Button {
                    dismiss()
                } label: {
                    Text("Back to Unhooked")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .tint(.pink)
                .padding(.top, 8)
            }
            .padding(24)
            .frame(maxWidth: .infinity, minHeight: geo.size.height)
        }
        .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color(.systemGroupedBackground))
        .sensoryFeedback(.success, trigger: appeared)
        .onAppear { appeared = true }
    }
}

/// A ring filled to the share of a year's Apple fee the tips pay for, with "2 months" inside.
struct TipRing: View {
    let share: Double
    let text: String
    var label: String? = nil
    var small = false

    var body: some View {
        let parts = text.split(separator: " ", maxSplits: 1).map(String.init)
        ZStack {
            Circle().stroke(Color.pink.opacity(0.18), lineWidth: small ? 8 : 11)
            Circle()
                .trim(from: 0, to: min(max(share, 0.03), 1))
                .stroke(Color.pink, style: StrokeStyle(lineWidth: small ? 8 : 11, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(parts.first ?? "")
                    .font(small ? .title3.weight(.bold) : .title.weight(.bold))
                if parts.count > 1 {
                    Text(parts[1])
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label ?? "Your tips pay for about \(text) of Unhooked on the App Store")
    }
}

/// All tips together in one circle. Up to a year it is a single ring; every year after that adds a
/// ring around the outside (1 year 7 months: a full inner ring and a 7-month outer ring), with the
/// total in months in the middle.
struct TipRings: View {
    let share: Double

    var body: some View {
        if share <= 1 {
            TipRing(share: share, text: TipJar.cover(share))
                .frame(width: 112, height: 112)
        } else {
            let full = Int(share)
            let rest = share - Double(full)
            // The last ring is the part of a year after the full ones (if there is any).
            let shares = Array(repeating: 1.0, count: full) + (rest * 365 >= 1 ? [rest] : [])
            let step = min(14, 70 / CGFloat(max(shares.count - 1, 1)))
            // Thinner rings once there are many, so a gap always shows between them.
            let line = min(10, step - 3)
            let size = 112 + 2 * step * CGFloat(shares.count - 1)
            let months = Int((share * 12).rounded())
            ZStack {
                ForEach(Array(shares.enumerated()), id: \.offset) { i, part in
                    let inset = step * CGFloat(shares.count - 1 - i)
                    ZStack {
                        Circle().stroke(Color.pink.opacity(0.18), lineWidth: line)
                        Circle()
                            .trim(from: 0, to: min(max(part, 0.03), 1))
                            .stroke(Color.pink, style: StrokeStyle(lineWidth: line, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .padding(inset)
                }
                VStack(spacing: 0) {
                    Text("\(months)")
                        .font(.title.weight(.bold))
                    Text("months")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: size, height: size)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Your tips pay for about \(TipJar.cover(share)) of Unhooked on the App Store")
        }
    }
}

/// Top of Support Unhooked, once someone has tipped.
struct SupporterCard: View {
    @ObservedObject private var tips = TipJar.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("You're a supporter", systemImage: "heart.fill")
                .font(.headline)
                .foregroundStyle(.pink)
            Text("Thank you for helping keep Unhooked free. You've left \(tips.history.count) \(tips.history.count == 1 ? "tip" : "tips").")
                .font(.subheadline)
            Text("≈ \(tips.coverText) of Unhooked on the App Store")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.pink)
            NavigationLink {
                TipNotesView()
            } label: {
                HStack {
                    Text("Read your thank-you notes")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .font(.subheadline)
                .padding(.top, 4)
            }
            Text("Only stored on your iPhone.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.pink.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.pink.opacity(0.3), lineWidth: 0.5))
    }
}

/// Every thank-you received on this iPhone, newest first. Tap one to see it again.
struct TipNotesView: View {
    @ObservedObject private var tips = TipJar.shared
    @State private var open: TipJar.Record?

    var body: some View {
        ScrollViewReader { proxy in
        List {
            Section {
            ForEach(tips.history.reversed()) { record in
            Button {
                open = record
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: TipNote.symbol(record.productID))
                        .foregroundStyle(.pink)
                        .frame(width: 26)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(TipJar.fallbackName(record.productID))
                            .foregroundStyle(.primary)
                        Text(record.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(TipJar.money(record.amount, record.currencyCode))
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            }
            }

            // All tips together, under the list.
            Section {
                VStack(spacing: 12) {
                    TipRings(share: tips.yearShare)
                    Text("Your tips ≈ \(tips.coverText) of Unhooked on the App Store")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
                .id("total")
            }
        }
        #if DEBUG
        .onAppear {
            // Screenshot probes: -notesScroll total
            if UserDefaults.standard.string(forKey: "notesScroll") == "total" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { proxy.scrollTo("total", anchor: .bottom) }
            }
        }
        #endif
        }
        .navigationTitle("Your thank-you notes")
        .navigationBarTitleDisplayMode(.inline)
        .tipThanks($open)
    }
}
