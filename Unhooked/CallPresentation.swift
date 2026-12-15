import SwiftUI

extension CallPeer {
    var displayName: String { name.isEmpty ? "Instagram call" : name }
}

/// The page clock wins. If it disappears during a camera change, continue from its last value.
struct CallTime: View {
    let page: CallPage

    var body: some View {
        Group {
            if let first = page.status.first, !first.isNumber {
                Text(page.status)
            } else if let start = page.connectedAt {
                Text(start, style: .timer)
            } else {
                Text(page.canEnd ? "Calling…" : "Connecting…")
            }
        }
        .monospacedDigit()
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct CallBackdrop: View {
    var body: some View {
        RadialGradient(colors: [Color(red: 0.29, green: 0.20, blue: 0.37),
                                Color(red: 0.13, green: 0.12, blue: 0.20),
                                Color(white: 0.045)],
                       center: UnitPoint(x: 0.38, y: 0.32), startRadius: 10, endRadius: 560)
            .ignoresSafeArea()
    }
}

struct CallPortrait: View {
    let peer: CallPeer
    var ringing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AsyncImage(url: peer.picture) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Circle().fill(.linearGradient(colors: [.purple, .pink, .orange], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay {
                    if let first = peer.name.first {
                        Text(String(first).uppercased()).font(.system(size: 54, weight: .medium))
                    } else {
                        Image(systemName: "person.fill").font(.system(size: 48))
                    }
                }
        }
        .frame(width: 132, height: 132)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white.opacity(0.18)))
        .background {
            if ringing {
                ForEach(1...2, id: \.self) { i in
                    Circle().stroke(.white.opacity(0.16 / Double(i)), lineWidth: 1.5)
                        .padding(CGFloat(i) * -19)
                        .phaseAnimator(reduceMotion ? [false] : [false, true]) { ring, expand in
                            ring.scaleEffect(expand ? 1.06 : 0.96)
                        } animation: { _ in .easeInOut(duration: 1.25) }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct CallInvitation: View {
    let peer: CallPeer
    let status: String
    var video = false
    let cancel: () -> Void
    var join: (() -> Void)?

    var body: some View {
        ZStack {
            CallBackdrop()
            VStack(spacing: 10) {
                Spacer()
                CallPortrait(peer: peer, ringing: true).padding(.bottom, 50)
                Text(peer.displayName).font(.title.weight(.semibold))
                    .lineLimit(2).multilineTextAlignment(.center)
                Text(status).foregroundStyle(.white.opacity(0.75))
                Spacer()
                HStack(spacing: 84) {
                    action("phone.down.fill", .red, join == nil ? "Cancel" : "Decline", cancel)
                    if let join { action(video ? "video.fill" : "phone.fill", .green, "Join", join) }
                }
                .padding(.bottom, 40)
            }
            .padding(.horizontal, 24)
        }
        .foregroundStyle(.white)
        .transition(.opacity)
    }

    private func action(_ icon: String, _ color: Color, _ title: String, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 10) {
                Image(systemName: icon).font(.title2.weight(.semibold))
                    .frame(width: 68, height: 68).background(color, in: Circle())
                    .accessibilityHidden(true)
                Text(title).font(.subheadline.weight(.medium))
            }
        }
        .accessibilityLabel(title)
    }
}
