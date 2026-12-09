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
    /// What the page itself last said is showing. Not changed by a tap.
    private(set) var pageTab: Tab? = .home
    /// For how long after a tap the page's word is not taken.
    private static let grace: TimeInterval = 1.2

    /// A tap fills the button in at once, before Instagram has drawn the page.
    func tapped(_ tab: Tab) {
        if tab != selected { Haptics.play(.select) }
        decided(tab)
    }

    /// A swipe back has gone through, to a page whose button is known: it is filled in at once.
    func wentBack(to tab: Tab?) {
        decided(tab)
    }

    private func decided(_ tab: Tab?) {
        if tab != selected { selected = tab }
        tappedAt = Date()
    }

    /// What the page says is showing. Right after a tap or a swipe back the page still reports the
    /// old page for a moment. That is not shown, so the button does not flick back. But it is kept:
    /// the page says each thing only once, so if it was right after all (a tap on Messages and a swipe
    /// straight back to the feed) it has to be taken up when the moment is over. Dropping it left the
    /// wrong button filled in for good.
    func pageShows(_ tab: Tab?) {
        pageTab = tab
        let wait = BarState.grace - Date().timeIntervalSince(tappedAt)
        guard wait > 0, tab != selected else {
            if tab != selected { selected = tab }
            return
        }
        let stamp = tappedAt
        DispatchQueue.main.asyncAfter(deadline: .now() + wait + 0.05) { [weak self] in
            guard let self, self.tappedAt == stamp, self.pageTab != self.selected else { return }
            self.selected = self.pageTab
        }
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

/// Lab: the bottom bar as a floating capsule of Liquid Glass, as in Instagram's newest app (iOS 26 and
/// later only). Built the way Apple describes for custom bars: one glass shape for the whole bar,
/// interactive because it is tapped, and a lighter capsule that slides to the selected button. The
/// system adapts the glass to what scrolls underneath, and to Reduce Transparency and Increase Contrast.
@available(iOS 26.0, *)
struct GlassBottomBar: View {
    @ObservedObject var bar: BarState
    /// The page underneath is dark: the glass and the icons follow it.
    let dark: Bool
    var messagesOnly = false
    let go: (BarState.Tab) -> Void
    let openSettings: () -> Void
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 23 points above the screen's edge on iPhones with a home bar, as in Instagram's app; 12 without.
    private static let lift: CGFloat = {
        let bottom = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first?.safeAreaInsets.bottom ?? 0
        return bottom > 0 ? bottom - 23 : -12
    }()

    /// Apple's plain glass comes out mid grey over a dark page. Instagram's dark bar is tinted almost to
    /// black (measured on W's phone, 9 Dec 2026: bar 17 of 255 over a page of 15, ours was 47), so in
    /// dark the glass gets a black tint, and in light a white one. (The phone darkens the tint far
    /// more than the simulator. On W's phone: no tint 47, 0.29 gave 20, 0.4 gave 9, 0.62 gave 0; 0.32 gave 17.5, so 0.33.)
    private var glass: Glass {
        dark ? .regular.tint(Color.black.opacity(Self.darkTint)).interactive()
             : .regular.tint(Color.white.opacity(Self.lightTint)).interactive()
    }
    static let darkTint = 0.33
    /// Light: Instagram's bar is plain white (255, measured 9 Dec 2026); the untinted glass gave 250 to 253,
    /// a white tint of 0.3 gives 255.
    static let lightTint = 0.3

    var body: some View {
        HStack(spacing: 0) {
            if !messagesOnly {
                item(.home, "house", "house.fill", "Home")
                item(.search, "magnifyingglass", "magnifyingglass", "Search")
            }
            button("Unhooked settings", on: false, action: openSettings) {
                Image(systemName: "gearshape").font(.system(size: 22, weight: .regular))
            }
            item(.messages, "paperplane", "paperplane.fill", "Messages")
                .overlay {
                    if bar.unread, bar.selected != .messages {
                        Circle().fill(.red).frame(width: 9, height: 9).offset(x: 13, y: -11)
                            .accessibilityLabel("New messages")
                    }
                }
            if !messagesOnly || bar.profilePath != nil {
                button("Profile", on: bar.selected == .profile, action: { bar.tapped(.profile); go(.profile) }) {
                    AsyncImage(url: bar.avatar) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Image(systemName: "person.crop.circle").font(.system(size: 22))
                    }
                    .frame(width: 26, height: 26)
                    .clipShape(Circle())
                }
            }
        }
        .padding(4)
        .frame(height: 58)
        .foregroundStyle(.primary)
        .glassEffect(glass, in: .capsule)
        .padding(.horizontal, 22)
        .offset(y: Self.lift)
        .environment(\.colorScheme, dark ? .dark : .light)
        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.8), value: bar.selected)
    }

    private func item(_ tab: BarState.Tab, _ icon: String, _ filled: String, _ name: String) -> some View {
        let on = bar.selected == tab
        return button(name, on: on, action: { bar.tapped(tab); go(tab) }) {
            Image(systemName: on ? filled : icon)
                .font(.system(size: 22, weight: on && icon == filled ? .heavy : .regular))
        }
    }

    private func button<Label: View>(_ name: String, on: Bool, action: @escaping () -> Void,
                                     @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) {
            label()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    // The lighter capsule behind the selected button. One shape, it slides between buttons.
                    if on {
                        // Over the darker glass in dark mode it needs more white to come out as Instagram's (66 of 255;
                        // on the phone 0.26 over a bar of 9 gave 73, 0.21 over 17.5 gave 67). In light Instagram's pill is
                        // 240 over a white bar; black 0.1 gave 227, 0.06 gave 244, so 0.08.
                        Capsule().fill(Color.primary.opacity(dark ? 0.205 : 0.08))
                            .matchedGeometryEffect(id: "selected", in: selection)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(BarButtonStyle())
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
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
