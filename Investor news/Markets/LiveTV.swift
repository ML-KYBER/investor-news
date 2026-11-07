import AVKit
import SwiftUI

enum LiveGroup {
    case danish, finance, news
}

struct LiveChannel: Identifiable, Equatable {
    let id: String
    let name: String
    let stream: URL
    let logo: String
    let color: Color
    let group: LiveGroup
    let isLive: Bool
    let detail: String?
    let poster: URL?
    let published: Date?
    let duration: TimeInterval?
    let tagline: LocalizedStringKey?

    init(id: String? = nil, name: String, stream: URL, logo: String, color: Color, group: LiveGroup = .finance, isLive: Bool = true, detail: String? = nil, poster: URL? = nil, published: Date? = nil, duration: TimeInterval? = nil, tagline: LocalizedStringKey? = nil) {
        self.id = id ?? name
        self.name = name
        self.stream = stream
        self.logo = logo
        self.color = color
        self.group = group
        self.isLive = isLive
        self.detail = detail
        self.poster = poster
        self.published = published
        self.duration = duration
        self.tagline = tagline
    }

    init(episode: LiveEpisode) {
        self.init(id: episode.channelID, name: "Millionærklubben", stream: episode.stream, logo: "NewsLogoEuroinvestor", color: Color(red: 1, green: 0.863, blue: 0.592), group: .danish, isLive: false, detail: episode.title, poster: episode.poster, published: episode.published, duration: episode.duration)
    }

    private static let bloomberg = Color(red: 0.169, green: 0, blue: 0.843)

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
        if self.channel != channel {
            player.replaceCurrentItem(with: AVPlayerItem(url: channel.stream))
            self.channel = channel
        }
        player.play()
        NowPlaying.set(player: player, title: channel.name, subtitle: channel.isLive ? nil : channel.detail, isLive: channel.isLive, artworkURL: channel.poster, artwork: channel.poster == nil ? UIImage(named: channel.logo) : nil)
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        channel = nil
        isExpanded = false
        NowPlaying.clear(player)
    }
}

struct LiveTVShelf: View {
    @State private var morgenbors: Presentation?
    @State private var watching: Presentation?
    @State private var shows = LiveShows.shared
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2), spacing: 12) {
                if let morgenbors {
                    ShowTile(image: morgenbors.imgUrl, fallback: "MorgenborsCover", name: "Morgenbørs", title: morgenbors.title, isLive: true, titleLines: 2) {
                        watching = morgenbors
                    }
                } else if let latest = shows.morgenbors.first {
                    ShowTile(image: latest.imgUrl, fallback: "MorgenborsCover", day: Browse.day(latest.liveTime, locale: locale), name: "Morgenbørs", title: latest.title, titleLines: 2) {
                        watching = latest
                    }
                }
                if let episode = shows.episodes.first {
                    EpisodeLink(episode: episode, titleLines: 2)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Channels")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                Shelf(fraction: 2) {
                    ForEach(LiveChannel.all) { channel in
                        ChannelLink(channel: channel)
                    }
                }
            }
        }
        .task {
            await shows.refresh()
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
        .fullScreenCover(item: $watching) { episode in
            PresentationPlayerView(presentation: episode)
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
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var isFullScreen = false

    var body: some View {
        let live = LiveChannelPlayer.shared
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(spacing: 12) {
                        StreamPlayer(player: live.player)
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .background(.black)
                            .clipShape(.rect(cornerRadius: 16))
                        if let detail = live.channel?.detail {
                            Text(verbatim: detail)
                                .font(.headline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 4)
                        }
                        Button {
                            isFullScreen = true
                        } label: {
                            Label("Full screen", systemImage: "arrow.up.left.and.arrow.down.right")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                    }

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
        .rotates()
        .onChange(of: verticalSizeClass) {
            if verticalSizeClass == .compact {
                isFullScreen = true
            }
        }
        .fullScreenCover(isPresented: $isFullScreen) {
            LiveFullScreen()
        }
    }
}

private struct LiveFullScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var showsControls = true
    @State private var fills = false

    var body: some View {
        let live = LiveChannelPlayer.shared
        PlayerSurface(player: live.player, gravity: fills ? .resizeAspectFill : .resizeAspect)
            .background(.black)
            .ignoresSafeArea()
            .contentShape(.rect)
            .onTapGesture(count: 2) {
                fills.toggle()
            }
            .onTapGesture {
                withAnimation(.smooth(duration: 0.25)) {
                    showsControls.toggle()
                }
            }
            .overlay(alignment: .topLeading) {
                if showsControls {
                    HStack(spacing: 12) {
                        Button {
                            Rotation.turn(to: .portrait)
                            dismiss()
                        } label: {
                            Image(systemName: "arrow.down.right.and.arrow.up.left")
                                .font(.body.weight(.semibold))
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .accessibilityLabel(Text("Exit full screen"))
                        RoutePicker()
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular.interactive(), in: .circle)
                            .accessibilityLabel(Text("AirPlay"))
                        if live.channel?.isLive == true {
                            LiveBadge()
                        }
                        if let channel = live.channel {
                            Text(verbatim: channel.name)
                                .font(.subheadline.weight(.semibold))
                                .shadow(color: .black.opacity(0.5), radius: 6)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(20)
                    .transition(.opacity)
                }
            }
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
            .onAppear {
                Rotation.hold()
                if verticalSizeClass != .compact {
                    Rotation.turn(to: .landscapeRight)
                }
            }
            .onDisappear {
                Rotation.release()
            }
            .onChange(of: verticalSizeClass) {
                if verticalSizeClass == .regular {
                    dismiss()
                }
            }
            .task(id: showsControls) {
                guard showsControls else { return }
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                withAnimation(.smooth(duration: 0.4)) {
                    showsControls = false
                }
            }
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
                        if channel.isLive {
                            LiveBadge()
                                .padding(7)
                        }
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
                    if channel.isLive {
                        LiveBadge()
                            .padding(6)
                    }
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
            if let tagline = channel.tagline {
                Text(tagline)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 2)
            }
        }
        .contentShape(.rect)
    }
}

private struct ShowTile: View {
    let image: URL?
    var fallback: String?
    var day: String?
    let name: String
    let title: String
    var isLive = false
    var isPlaying = false
    var titleLines = 1
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Group {
                    if image == nil, let fallback {
                        Color.clear
                            .overlay {
                                Image(fallback)
                                    .resizable()
                                    .scaledToFill()
                            }
                    } else {
                        ContentImage(url: image)
                    }
                }
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 12))
                    .overlay(alignment: .topLeading) {
                        if isLive {
                            LiveBadge()
                                .padding(6)
                        } else if let day {
                            DayBadge(text: day)
                                .padding(6)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        PlayBadge()
                            .padding(6)
                    }
                    .overlay {
                        if isPlaying {
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(.tint, lineWidth: 2.5)
                        }
                    }
                Text(verbatim: name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 2)
                Text(verbatim: title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(titleLines, reservesSpace: titleLines > 1)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 2)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: name + " " + title))
    }
}

private struct EpisodeLink: View {
    let episode: LiveEpisode
    var titleLines = 1
    @Environment(\.locale) private var locale

    var body: some View {
        let live = LiveChannelPlayer.shared
        let isPlaying = live.channel?.id == episode.channelID
        ShowTile(image: episode.poster, day: Browse.day(episode.published, locale: locale), name: "Millionærklubben", title: episode.title, isPlaying: isPlaying, titleLines: titleLines) {
            withAnimation(.snappy) {
                if isPlaying {
                    live.isExpanded = true
                } else {
                    live.play(LiveChannel(episode: episode))
                }
            }
        }
    }
}

private struct DayBadge: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.caption2.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.black.opacity(0.55), in: .capsule)
    }
}

struct LiveChannelsPage: View {
    @State private var shows = LiveShows.shared
    @State private var morgenbors: Presentation?
    @State private var watching: Presentation?
    @Environment(\.locale) private var locale

    var body: some View {
        let live = LiveChannelPlayer.shared
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                VStack(alignment: .leading, spacing: 20) {
                    SectionTitle(title: "Danish shows")
                    if let morgenbors {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2), spacing: 16) {
                            Button {
                                watching = morgenbors
                            } label: {
                                MorgenborsLiveTile(episode: morgenbors)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    ShowGroup(name: "Morgenbørs", note: "HCA's morning programme on the stock market, live on weekday mornings and published after the broadcast.", isLoading: !shows.hasLoaded, isEmpty: shows.morgenbors.isEmpty) {
                        ForEach(Array(shows.morgenbors.prefix(10).enumerated()), id: \.element.id) { index, episode in
                            if index > 0 {
                                Divider()
                            }
                            ShowRow(image: episode.imgUrl, title: episode.title, caption: Browse.day(episode.liveTime, locale: locale), isPlaying: false) {
                                watching = episode
                            }
                        }
                    }
                    ShowGroup(name: "Millionærklubben", note: "Millionærklubben is Euroinvestor's daily investment programme, published every weekday morning after the broadcast.", isLoading: !shows.hasLoaded, isEmpty: shows.episodes.isEmpty) {
                        ForEach(Array(shows.episodes.prefix(10).enumerated()), id: \.element.id) { index, episode in
                            if index > 0 {
                                Divider()
                            }
                            let isPlaying = live.channel?.id == episode.channelID
                            ShowRow(image: episode.poster, title: episode.title, caption: caption(episode), isPlaying: isPlaying) {
                                withAnimation(.snappy) {
                                    if isPlaying {
                                        live.isExpanded = true
                                    } else {
                                        live.play(LiveChannel(episode: episode))
                                    }
                                }
                            }
                        }
                    }
                }
                ChannelGrid(title: "Finance TV", channels: LiveChannel.all.filter { $0.group == .finance })
                ChannelGrid(title: "News with markets", channels: LiveChannel.all.filter { $0.group == .news })
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Live finance"))
        .task {
            await shows.refresh()
            morgenbors = try? await InderesAPI.liveMorgenbors()
        }
        .fullScreenCover(item: $watching) { episode in
            PresentationPlayerView(presentation: episode)
        }
    }

    private func caption(_ episode: LiveEpisode) -> String {
        var text = Browse.day(episode.published, locale: locale)
        if let duration = episode.duration {
            text += ", " + Duration.seconds(duration).formatted(.units(allowed: [.minutes], width: .abbreviated).locale(locale))
        }
        return text
    }
}

private struct ShowGroup<Content: View>: View {
    let name: String
    let note: LocalizedStringKey
    let isLoading: Bool
    let isEmpty: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: name)
                .font(.headline)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else if isEmpty {
                Text("No episodes yet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            } else {
                VStack(spacing: 14) {
                    content()
                }
                .panel()
            }
            Text(note)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }
}

private struct ShowRow: View {
    let image: URL?
    let title: String
    let caption: String
    let isPlaying: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ContentImage(url: image)
                    .frame(width: 72, height: 40)
                    .clipShape(.rect(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(verbatim: caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: isPlaying ? "speaker.wave.2.fill" : "play.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.tint)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct ChannelGrid: View {
    let title: LocalizedStringKey
    let channels: [LiveChannel]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: title)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2), spacing: 16) {
                ForEach(channels) { channel in
                    ChannelLink(channel: channel)
                }
            }
        }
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
    var gravity = AVLayerVideoGravity.resizeAspectFill

    func makeUIView(context: Context) -> LiveLayerView {
        let view = LiveLayerView()
        view.playerLayer.videoGravity = gravity
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: LiveLayerView, context: Context) {
        if view.playerLayer.videoGravity != gravity {
            view.playerLayer.videoGravity = gravity
        }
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
