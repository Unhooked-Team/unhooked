import SwiftUI

/// What the bottom bar shows right now. Kept apart from WebModel so a tap redraws only the bar.
@MainActor
final class BarState: ObservableObject {
    enum Tab: String {
        case home, search, messages, profile
    }

    /// The button that is filled in.
    @Published var selected: Tab? = .home
    /// Your profile picture, as Instagram's own bar shows it.
    @Published var avatar: URL?
    /// The address of your own profile, for the profile button.
    var profilePath: String?
    /// True when Instagram shows something new on its own messages button.
    @Published var unread = false
    private var tappedAt = Date.distantPast

    /// A tap fills the button in at once, before Instagram has drawn the page.
    func tapped(_ tab: Tab) {
        if tab != selected { Haptics.play(.select) }
        selected = tab
        tappedAt = Date()
    }

    /// What the page says is showing. Right after a tap the page still reports the old page for a
    /// moment. That is ignored, so the button does not flick back.
    func pageShows(_ tab: Tab?) {
        if Date().timeIntervalSince(tappedAt) < 1.2, tab != selected { return }
        if tab != selected { selected = tab }
    }
}

/// Unhooked's own bottom bar: Home, Search, Settings, Messages, Profile.
/// Instagram's bar is part of the web page, so it only changes once the page has, and it is missing
/// in the messages list. This one belongs to the app: it answers a tap at once and is there wherever
/// the app decides.
struct BottomBar: View {
    @ObservedObject var bar: BarState
    /// The page's own colour, so the bar looks like part of it.
    let color: UIColor
    /// Messages only: no Home and no Search button.
    var messagesOnly = false
    let go: (BarState.Tab) -> Void
    let openSettings: () -> Void

    private var ink: Color {
        var white: CGFloat = 0
        color.getWhite(&white, alpha: nil)
        return white < 0.5 ? .white : .black
    }

    var body: some View {
        HStack(spacing: 0) {
            if !messagesOnly {
                tab(.home, "house", "house.fill", "Home")
                tab(.search, "magnifyingglass", "magnifyingglass", "Search")
            }
            button("Unhooked settings", action: openSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 23, weight: .regular))
            }
            tab(.messages, "paperplane", "paperplane.fill", "Messages")
                .overlay {
                    // Something new in your messages.
                    if bar.unread, bar.selected != .messages {
                        Circle().fill(.red).frame(width: 9, height: 9).offset(x: 13, y: -11)
                            .accessibilityLabel("New messages")
                    }
                }
            if !messagesOnly || bar.profilePath != nil {
                button("Profile", action: { bar.tapped(.profile); go(.profile) }) {
                    profilePicture
                }
            }
        }
        .foregroundStyle(ink)
        .frame(height: 49)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) {
            Rectangle().fill(ink.opacity(0.14)).frame(height: 0.5)
        }
    }

    private func tab(_ tab: BarState.Tab, _ icon: String, _ filled: String, _ name: String) -> some View {
        let on = bar.selected == tab
        return button(name, action: { bar.tapped(tab); go(tab) }) {
            Image(systemName: on ? filled : icon)
                .font(.system(size: 23, weight: on && icon == filled ? .heavy : .regular))
        }
    }

    private func button<Label: View>(_ name: String, action: @escaping () -> Void,
                                     @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) {
            label()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(BarButtonStyle())
        .accessibilityLabel(name)
    }

    private var profilePicture: some View {
        let on = bar.selected == .profile
        return AsyncImage(url: bar.avatar) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Image(systemName: "person.crop.circle").font(.system(size: 23))
        }
        .frame(width: 26, height: 26)
        .clipShape(Circle())
        .overlay(Circle().stroke(ink, lineWidth: on ? 1.5 : 0).padding(-2.5))
    }
}

/// The button gives a little under the finger, so a tap is felt before anything else happens.
private struct BarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
