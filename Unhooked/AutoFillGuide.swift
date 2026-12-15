import SwiftUI

/// Help > Log in faster: how to fill in a saved Instagram password with AutoFill, in three steps.
/// The pictures are drawn here rather than screenshots, so they follow light and dark mode and
/// never show Instagram's page or anyone's account.
struct AutoFillGuideView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "key.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.blue)
                    .frame(width: 64, height: 64)
                    .background(Color.blue.opacity(0.15), in: Circle())
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Text("Log in faster with AutoFill")
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                Text("If your Instagram password is saved on this iPhone (in Passwords or a password manager), it fills in with a couple of taps.")
                    .foregroundStyle(.secondary)

                step(1, "Tap the username box", "The keyboard comes up.") { UsernameBoxPicture() }
                step(2, "Tap \u{201C}Passwords\u{201D} above the keyboard", "Or tap the box once more and choose AutoFill.") { PasswordsPicture() }
                step(3, "Pick your Instagram login", "Confirm with Face ID. Your username and password both fill in. Then tap Log in.") { PickLoginPicture() }

                Text("Not seeing your login? Check that AutoFill is on in the iPhone's Settings, under General, AutoFill & Passwords.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .padding(24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Log in faster")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func step<Picture: View>(_ number: Int, _ title: String, _ text: String,
                                     @ViewBuilder picture: () -> Picture) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(number)")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Color.blue, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(text).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            picture()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .padding(.horizontal, 14)
                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - The pictures

/// A login box with the cursor in it and a finger tapping.
private struct UsernameBoxPicture: View {
    var body: some View {
        VStack(spacing: 10) {
            field("Username", active: true)
            field("Password", active: false)
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "hand.tap.fill")
                .font(.system(size: 26))
                .foregroundStyle(.blue)
                .offset(x: -18, y: 14)
                .accessibilityHidden(true)
        }
    }

    private func field(_ placeholder: String, active: Bool) -> some View {
        HStack(spacing: 2) {
            if active { Rectangle().fill(Color.blue).frame(width: 2, height: 18) }
            Text(placeholder).foregroundStyle(.secondary)
            Spacer()
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .frame(height: 40)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? Color.blue : Color.secondary.opacity(0.4), lineWidth: active ? 2 : 1))
    }
}

/// The bar above the keyboard with "Passwords", and the small AutoFill menu as the other way.
private struct PasswordsPicture: View {
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "key.fill").accessibilityHidden(true)
                Text("Passwords")
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.blue.opacity(0.15), in: Capsule())
            .overlay(Capsule().stroke(Color.blue, lineWidth: 2))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 10))
            Text("or").font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 0) {
                Text("Paste").padding(.horizontal, 14)
                Divider().frame(height: 18)
                Text("AutoFill")
                    .fontWeight(.semibold)
                    .foregroundStyle(.blue)
                    .padding(.horizontal, 14)
            }
            .font(.subheadline)
            .padding(.vertical, 8)
            .background(Color(.systemGray5), in: Capsule())
        }
    }
}

/// The list of saved logins with an Instagram one picked, and Face ID.
private struct PickLoginPicture: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("instagram.com").font(.subheadline.weight(.semibold))
                Text("your username").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "faceid")
                .font(.system(size: 26))
                .foregroundStyle(.blue)
                .accessibilityHidden(true)
        }
        .padding(12)
        .background(Color.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.blue, lineWidth: 2))
    }
}
