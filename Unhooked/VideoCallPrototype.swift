#if DEBUG
import SwiftUI

/// A separate launch screen for judging the layout with mock video and local button state.
struct VideoCallPrototype: View {
    @State private var page = CallPage(canEnd: true, hasMic: true, mic: true, hasVideo: true,
                                       video: true, hasSpeaker: true, videos: 2)
    @State private var hidden = false
    @State private var ended = false

    var body: some View {
        ZStack {
            Color(white: 0.06).ignoresSafeArea()
            if ended {
                Text("Call ended").font(.title2.weight(.semibold))
            } else if hidden {
                Button("Back to call") { hidden = false }
                    .buttonStyle(.borderedProminent)
            } else {
                VStack(spacing: 14) {
                    header
                    videoArea
                    CallBar(page: page, press: toggle, end: { ended = true })
                        .padding(.bottom, 6)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { hidden = true } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .accessibilityLabel("Hide call")
            Text("Video call").font(.headline)
            Spacer()
        }
        .foregroundStyle(.white)
    }

    private var videoArea: some View {
        ZStack(alignment: .bottomTrailing) {
            placeholder("person.fill", colors: [Color(red: 0.10, green: 0.29, blue: 0.32), .black], size: 74)
                .clipShape(RoundedRectangle(cornerRadius: 28))
                .accessibilityLabel("Remote video placeholder")
            placeholder(page.video == true ? "person.fill" : "video.slash.fill",
                        colors: [Color(red: 0.29, green: 0.25, blue: 0.44), .black], size: 26)
                .frame(width: 94, height: 132)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.18)))
                .accessibilityLabel(page.video == true ? "Self preview placeholder" : "Self preview off")
                .padding(12)
        }
    }

    private func placeholder(_ icon: String, colors: [Color], size: CGFloat) -> some View {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Image(systemName: icon)
                    .font(.system(size: size, weight: .light))
                    .foregroundStyle(.white.opacity(0.55))
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .ignore)
    }

    private func toggle(_ control: String) {
        switch control {
        case "video": page.video = page.video != true
        case "mic": page.mic = page.mic != true
        case "speaker": page.speaker.toggle()
        default: break
        }
    }
}
#endif
