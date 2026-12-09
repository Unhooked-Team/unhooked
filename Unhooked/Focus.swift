import SwiftUI

/// "That's your time for today." Shown over the page when the daily limit is reached.
/// It offers the two honest ways on: keep only your messages, or take five more minutes.
struct LimitView: View {
    let minutes: Int
    let extra: Int
    let used: String
    let messagesOnly: () -> Void
    let more: () -> Void
    let settings: () -> Void

    var body: some View {
        ZStack {
            Rectangle().fill(.regularMaterial).ignoresSafeArea()
            VStack(spacing: 14) {
                Spacer()
                Image(systemName: "hourglass")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.secondary)
                Text("That's your \(MinutesField.text(minutes)) for today")
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text(extra > 0 ? "Time in Unhooked today: \(used), with \(extra) extra minutes." : "Time in Unhooked today: \(used).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Spacer()
                Button(action: messagesOnly) {
                    Text("Messages only for the rest of today")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                Button(action: more) {
                    Text("5 more minutes")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                Button("Change the limit in Settings", action: settings)
                    .font(.footnote)
                    .padding(.top, 6)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 28)
        }
    }
}

/// A line at the top of the screen after a long sitting. It goes away by itself.
struct BreakNotice: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        Button(action: dismiss) {
            HStack(spacing: 10) {
                Image(systemName: "cup.and.saucer")
                Text(text)
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.18), radius: 8, y: 2)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .accessibilityLabel("Break reminder. \(text)")
    }
}
