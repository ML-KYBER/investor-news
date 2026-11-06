import AVKit
import SwiftUI

struct LiveChannel: Identifiable, Equatable {
    let name: String
    let stream: URL
    let logo: String
    let color: Color

    var id: String { name }

    static let all = [
    ]
}

@Observable
final class LiveChannelPlayer {
    static let shared = LiveChannelPlayer()

    private(set) var channel: LiveChannel?
    var isExpanded = false
    let player = AVPlayer()

    func play(_ channel: LiveChannel) {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        if self.channel != channel {
            player.replaceCurrentItem(with: AVPlayerItem(url: channel.stream))
            self.channel = channel
        }
        player.play()
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        channel = nil
        isExpanded = false
    }
}

struct LiveTVShelf: View {
    @State private var morgenbors: Presentation?
    @State private var isWatching = false

    var body: some View {
        Shelf(fraction: 2) {
            if let morgenbors {
                Button {
                    isWatching = true
                } label: {
                    MorgenborsLiveTile(episode: morgenbors)
                }
                .buttonStyle(.plain)
            }
            ForEach(LiveChannel.all) { channel in
                ChannelLink(channel: channel)
            }
        }
        .task {
            while !Task.isCancelled {
                do {
                    let live = try await InderesAPI.liveMorgenbors()
                    withAnimation(.snappy) {
                        morgenbors = live
                    }
                } catch {}
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .fullScreenCover(isPresented: $isWatching) {
            if let morgenbors {
                PresentationPlayerView(presentation: morgenbors)
            }
        }
    }
}

private struct MorgenborsLiveTile: View {
    let episode: Presentation

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    Image("MorgenborsCover")
                        .resizable()
                        .scaledToFill()
                }
                .clipShape(.rect(cornerRadius: 12))
                .overlay(alignment: .topLeading) {
                    LiveBadge()
                        .padding(6)
                }
                .overlay(alignment: .bottomTrailing) {
                    PlayBadge()
                        .padding(6)
                }
            Text(verbatim: "Morgenbørs")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 2)
        }
        .contentShape(.rect)
        .accessibilityLabel(Text(verbatim: "Morgenbørs " + episode.title))
    }
}

private struct ChannelLink: View {
    let channel: LiveChannel

    var body: some View {
        let live = LiveChannelPlayer.shared
        Button {
            withAnimation(.snappy) {
                if live.channel == channel {
                    live.isExpanded = true
                } else {
                    live.play(channel)
                }
            }
        } label: {
            LiveChannelTile(channel: channel, isPlaying: live.channel == channel)
        }
        .buttonStyle(.plain)
    }
}

struct LiveTVView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let live = LiveChannelPlayer.shared
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    StreamPlayer(player: live.player)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .background(.black)
                        .clipShape(.rect(cornerRadius: 16))

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Other channels")
                            .font(.footnote.weight(.semibold))
                            .textCase(.uppercase)
                            .foregroundStyle(.secondary)
                            .padding(.leading, 4)
                        VStack(spacing: 12) {
                            ForEach(Array(LiveChannel.all.filter { $0 != live.channel }.enumerated()), id: \.element.id) { index, other in
                                if index > 0 {
                                    Divider()
                                }
                                Button {
                                    withAnimation(.snappy) {
                                        live.play(other)
                                    }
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
            .navigationTitle(Text(verbatim: live.channel?.name ?? ""))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .accessibilityLabel(Text("Minimize"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        live.stop()
                    }
                }
            }
        }
        .presentationDragIndicator(.visible)
    }
}

struct LiveMiniPlayer: View {
    @State private var isLeading = false
    @State private var drag = CGSize.zero

    var body: some View {
        let live = LiveChannelPlayer.shared
        ZStack {
            if let channel = live.channel, !live.isExpanded {
                PlayerSurface(player: live.player)
                    .frame(width: 200, height: 112.5)
                    .background(.black)
                    .overlay(alignment: .topLeading) {
                        LiveBadge()
                            .padding(7)
                    }
                    .overlay(alignment: .bottomLeading) {
                        Text(verbatim: channel.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .padding(.top, 14)
                            .padding(.bottom, 7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                    }
                    .overlay(alignment: .topTrailing) {
                        Button {
                            withAnimation(.snappy) {
                                live.stop()
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 28, height: 28)
                                .background(.black.opacity(0.55), in: .circle)
                        }
                        .buttonStyle(.plain)
                        .padding(6)
                        .accessibilityLabel(Text("Close"))
                    }
                    .clipShape(.rect(cornerRadius: 16))
                    .shadow(color: .black.opacity(0.3), radius: 18, y: 8)
                    .contentShape(.rect(cornerRadius: 16))
                    .onTapGesture {
                        live.isExpanded = true
                    }
                    .offset(drag)
                    .gesture(
                        DragGesture(minimumDistance: 8)
                            .onChanged { drag = $0.translation }
                            .onEnded { value in
                                withAnimation(.snappy) {
                                    if value.predictedEndTranslation.width < -60 {
                                        isLeading = true
                                    } else if value.predictedEndTranslation.width > 60 {
                                        isLeading = false
                                    }
                                    drag = .zero
                                }
                            }
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 72)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isLeading ? .bottomLeading : .bottomTrailing)
                    .transition(.scale(scale: 0.6, anchor: isLeading ? .bottomLeading : .bottomTrailing).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: live.isExpanded)
        .animation(.snappy, value: live.channel?.id)
    }
}

private struct LiveChannelTile: View {
    let channel: LiveChannel
    var isPlaying = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LogoTile(logo: channel.logo, color: channel.color)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
                .overlay(alignment: .topLeading) {
                    LiveBadge()
                        .padding(6)
                }
                .overlay(alignment: .bottomTrailing) {
                    if isPlaying {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(.black.opacity(0.5), in: .circle)
                            .padding(6)
                    }
                }
                .overlay {
                    if isPlaying {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(.tint, lineWidth: 2.5)
                    }
                }
            Text(verbatim: channel.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 2)
        }
        .contentShape(.rect)
    }
}

private struct StreamPlayer: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.allowsPictureInPicturePlayback = false
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player {
            controller.player = player
        }
    }
}

private struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> LiveLayerView {
        let view = LiveLayerView()
        view.playerLayer.videoGravity = .resizeAspectFill
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: LiveLayerView, context: Context) {
        if view.playerLayer.player !== player {
            view.playerLayer.player = player
        }
    }

    static func dismantleUIView(_ view: LiveLayerView, coordinator: ()) {
        view.playerLayer.player = nil
    }
}

private final class LiveLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }
}
