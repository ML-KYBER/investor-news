import AVKit
import SwiftUI

struct LiveChannel: Identifiable, Equatable {
    enum Kind: Equatable {
        case stream(URL)
        case page(URL)
        case app(URL)
    }

    let name: String
    let kind: Kind
    let logo: String
    let color: Color

    var id: String { name }

    var stream: URL? {
        if case .stream(let url) = kind { url } else { nil }
    }

    static let all = [
    ]
}

struct LiveTVShelf: View {
    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(LiveChannel.all) { channel in
                    ChannelLink(channel: channel)
                        .containerRelativeFrame(.horizontal, count: 5, span: 2, spacing: 12)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
    }
}

private struct ChannelLink: View {
    let channel: LiveChannel

    var body: some View {
        switch channel.kind {
        case .stream:
            NavigationLink {
                LiveTVView(channel: channel)
            } label: {
                LiveChannelTile(channel: channel)
            }
            .buttonStyle(.plain)
        case .page(let url):
            NavigationLink {
                WebContainer(url: url)
                    .ignoresSafeArea(edges: .bottom)
                    .navigationTitle(Text(verbatim: channel.name))
                    .navigationBarTitleDisplayMode(.inline)
            } label: {
                LiveChannelTile(channel: channel)
            }
            .buttonStyle(.plain)
        case .app(let url):
            Link(destination: url) {
                LiveChannelTile(channel: channel)
            }
            .buttonStyle(.plain)
        }
    }
}

struct LiveTVView: View {
    @State var channel: LiveChannel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let stream = channel.stream {
                    StreamPlayer(url: stream)
                        .id(channel.id)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .background(.black)
                        .clipShape(.rect(cornerRadius: 16))
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Other channels")
                        .font(.footnote.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                    VStack(spacing: 12) {
                        ForEach(Array(LiveChannel.all.filter { $0 != channel && $0.stream != nil }.enumerated()), id: \.element.id) { index, other in
                            if index > 0 {
                                Divider()
                            }
                            Button {
                                channel = other
                            } label: {
                                HStack(spacing: 12) {
                                    LogoTile(logo: other.logo, color: other.color)
                                        .frame(width: 72, height: 40)
                                        .clipShape(.rect(cornerRadius: 8))
                                    Text(verbatim: other.name)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer(minLength: 0)
                                    LiveBadge()
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .panel()
                }
            }
            .padding()
        }
        .background(Color(.canvas))
        .navigationTitle(Text(verbatim: channel.name))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LiveChannelTile: View {
    let channel: LiveChannel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LogoTile(logo: channel.logo, color: channel.color)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
                .overlay(alignment: .topLeading) {
                    LiveBadge()
                        .padding(6)
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: channel.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                if case .app = channel.kind {
                    Label {
                        Text(verbatim: "TV 2 Play")
                    } icon: {
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 2)
        }
        .contentShape(.rect)
    }
}

private struct StreamPlayer: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        let controller = AVPlayerViewController()
        controller.player = AVPlayer(url: url)
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.player?.play()
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: ()) {
        controller.player?.pause()
    }
}
