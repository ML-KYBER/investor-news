import AVKit
import SwiftUI

enum LiveGroup {
    case danish, finance, news
}

struct LiveChannel: Identifiable, Equatable {
    let id: String
    let name: String
    let stream: URL
    let color: Color
    let group: LiveGroup
    let isLive: Bool
    let detail: String?
    let poster: URL?
    let published: Date?
    let duration: TimeInterval?
    let tagline: LocalizedStringKey?
    let isAudio: Bool

    init(id: String? = nil, name: String, stream: URL, color: Color, group: LiveGroup = .finance, isLive: Bool = true, detail: String? = nil, poster: URL? = nil, published: Date? = nil, duration: TimeInterval? = nil, tagline: LocalizedStringKey? = nil, isAudio: Bool = false) {
        self.id = id ?? name
        self.name = name
        self.stream = stream
        self.color = color
        self.group = group
        self.isLive = isLive
        self.detail = detail
        self.poster = poster
        self.published = published
        self.duration = duration
        self.tagline = tagline
        self.isAudio = isAudio
    }

    init(episode: LiveEpisode) {
        if let show = Podcast.all.first(where: { $0.id == episode.show }) {
            self.init(id: episode.channelID, name: show.name, stream: episode.stream, color: .secondary, group: .danish, isLive: false, detail: episode.title, poster: episode.poster, published: episode.published, duration: episode.duration, isAudio: episode.isAudio)
        } else {
            self.init(id: episode.channelID, name: SampleShow.name, stream: episode.stream, color: .accentColor, group: .danish, isLive: false, detail: episode.title, poster: episode.poster, published: episode.published, duration: episode.duration, isAudio: episode.isAudio)
        }
    }

    static var all: [LiveChannel] {
        Demo.isOn ? SampleChannels.all : []
    }
}

@Observable
final class LiveChannelPlayer {
    static let shared = LiveChannelPlayer()

    private(set) var channel: LiveChannel?
    private(set) var hasFailed = false
    var isExpanded = false
    let player = AVPlayer()
    @ObservationIgnored private var observation: NSKeyValueObservation?
    @ObservationIgnored private var loop: Task<Void, Never>?

    func play(_ channel: LiveChannel) {
        if self.channel != channel || hasFailed || player.currentItem == nil {
            let item = AVPlayerItem(url: channel.stream)
            observation = item.observe(\.status) { @Sendable _, _ in
                Task { @MainActor in
                    LiveChannelPlayer.shared.updateFailure()
                }
            }
            hasFailed = false
            player.replaceCurrentItem(with: item)
            self.channel = channel
            loop?.cancel()
            loop = channel.isLive && channel.stream.isFileURL ? Task { await repeatClip(item) } : nil
        }
        player.play()
        NowPlaying.set(player: player, title: channel.name, subtitle: channel.isLive ? nil : channel.detail, isLive: channel.isLive, artworkURL: channel.poster)
    }

    private func repeatClip(_ item: AVPlayerItem) async {
        for await _ in NotificationCenter.default.notifications(named: AVPlayerItem.didPlayToEndTimeNotification, object: item).map({ _ in () }) {
            await player.seek(to: .zero)
            player.play()
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        observation = nil
        hasFailed = false
        channel = nil
        isExpanded = false
        NowPlaying.clear(player)
    }

    private func updateFailure() {
        hasFailed = player.currentItem?.status == .failed
    }
}

struct LiveTVShelf: View {
    @State private var studio = MorgenborsLive.shared
    @State private var watching: Presentation?
    @State private var shows = LiveShows.shared
    @AppStorage(Demo.key) private var isDemo = true
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2), spacing: 12) {
                if let morgenbors = studio.episode {
                    ShowTile(image: morgenbors.imgUrl, fallback: "MorgenborsCover", name: "Morgenbørs", title: morgenbors.title, isLive: true, titleLines: 2) {
                        watching = morgenbors
                    }
                } else if let latest = shows.morgenbors.first {
                    ShowTile(image: latest.imgUrl, fallback: "MorgenborsCover", day: Browse.day(latest.liveTime, locale: locale), name: "Morgenbørs", title: latest.title, titleLines: 2) {
                        watching = latest
                    }
                }
                if isDemo, let episode = SampleShow.episodes(locale: locale).first {
                    EpisodeLink(episode: episode, titleLines: 2)
                }
            }
            .animation(.snappy, value: studio.episode?.id)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Channels")
                        .font(.headline)
                    Spacer()
                    if isDemo {
                        DemoBadge()
                    }
                }
                .padding(.horizontal, 4)
                if isDemo {
                    Shelf(fraction: 2) {
                        ForEach(LiveChannel.all) { channel in
                            ChannelLink(channel: channel)
                        }
                    }
                } else {
                    HiddenNote("Plays live finance channels from around the world.")
                        .panel()
                }
            }
        }
        .task {
            await shows.refresh()
        }
        .task(id: scenePhase != .background) {
            guard scenePhase != .background else { return }
            while !Task.isCancelled {
                await studio.refresh()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .fullScreenCover(item: $watching) { episode in
            PresentationPlayerView(presentation: episode)
        }
    }
}

private struct ChannelLink: View {
    let channel: LiveChannel

    var body: some View {
        let live = LiveChannelPlayer.shared
        Button {
            withAnimation(.snappy) {
                if live.channel == channel, !live.hasFailed {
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
    @AppStorage(Demo.key) private var isDemo = true

    var body: some View {
        let live = LiveChannelPlayer.shared
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(spacing: 12) {
                        StreamPlayer(player: live.player, artwork: live.channel?.isAudio == true ? live.channel?.poster : nil)
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .background(.black)
                            .overlay {
                                if live.hasFailed, let channel = live.channel {
                                    Button {
                                        live.play(channel)
                                    } label: {
                                        Label("Try again", systemImage: "arrow.clockwise")
                                            .font(.body.weight(.semibold))
                                    }
                                    .buttonStyle(.glass)
                                }
                            }
                            .clipShape(.rect(cornerRadius: 16))
                        if let detail = live.channel?.detail {
                            Text(verbatim: detail)
                                .font(.headline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 4)
                        }
                        if live.channel?.isAudio != true {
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
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Other channels")
                                .font(.headline)
                            Spacer()
                            if isDemo {
                                DemoBadge()
                            }
                        }
                        .padding(.horizontal, 4)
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
                                        ChannelCover(channel: other)
                                            .frame(width: 72, height: 40.5)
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
            if verticalSizeClass == .compact, live.channel?.isAudio != true {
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
                Group {
                    if channel.isAudio {
                        AudioArtwork(url: channel.poster)
                    } else {
                        PlayerSurface(player: live.player)
                    }
                }
                    .frame(width: 200, height: 112.5)
                    .background(.black)
                    .overlay {
                        if live.hasFailed {
                            Button {
                                withAnimation(.snappy) {
                                    live.play(channel)
                                }
                            } label: {
                                Label("Try again", systemImage: "arrow.clockwise")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(.black.opacity(0.55), in: .capsule)
                            }
                            .buttonStyle(.plain)
                        }
                    }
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

private struct ChannelCover: View {
    let channel: LiveChannel

    var body: some View {
        if let poster = channel.poster {
            ContentImage(url: poster)
        } else {
            LogoTile(name: channel.name, color: channel.color)
        }
    }
}

private struct LiveChannelTile: View {
    let channel: LiveChannel
    var isPlaying = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ChannelCover(channel: channel)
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
        ShowTile(image: episode.poster, day: Browse.day(episode.published, locale: locale), name: SampleShow.name, title: episode.title, isPlaying: isPlaying, titleLines: titleLines) {
            withAnimation(.snappy) {
                if isPlaying, !live.hasFailed {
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
    @State private var podcasts = PodcastStore.shared
    @State private var studio = MorgenborsLive.shared
    @State private var watching: Presentation?
    @AppStorage(Demo.key) private var isDemo = true
    @Environment(\.locale) private var locale

    var body: some View {
        let live = LiveChannelPlayer.shared
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "Danish shows")
                    ProgramCard(program: .morgenbors, isLoading: !shows.hasLoaded && studio.episode == nil) {
                        if let morgenbors = studio.episode {
                            ShowRow(image: morgenbors.imgUrl, fallback: "MorgenborsCover", title: morgenbors.title, caption: Browse.day(morgenbors.liveTime, locale: locale), isLive: true, width: 112, isPlaying: false) {
                                watching = morgenbors
                            }
                        } else if let latest = shows.morgenbors.first {
                            ShowRow(image: latest.imgUrl, title: latest.title, caption: Browse.day(latest.liveTime, locale: locale), eyebrow: "Latest episode", width: 112, isPlaying: false) {
                                watching = latest
                            }
                        } else {
                            ProgramEmpty()
                        }
                    }
                    if isDemo {
                        ProgramCard(program: .sample, isLoading: false) {
                            if let latest = SampleShow.episodes(locale: locale).first {
                                ShowRow(image: latest.poster, title: latest.title, caption: episodeCaption(latest, locale: locale), eyebrow: "Latest episode", width: 112, isPlaying: live.channel?.id == latest.channelID) {
                                    playEpisode(latest)
                                }
                            } else {
                                ProgramEmpty()
                            }
                        }
                    } else {
                        HiddenNote("Lists the episodes of another publisher's daily investment show.")
                            .panel()
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "Podcasts", isSample: isDemo)
                    let latest = podcasts.latest
                    if latest.isEmpty {
                        Group {
                            if podcasts.hasLoaded {
                                ProgramEmpty()
                            } else {
                                ProgressView()
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .panel()
                    } else {
                        DividedRows(items: latest) { item in
                            NavigationLink {
                                ProgramPage(program: .podcast(item.show))
                            } label: {
                                PodcastRow(item: item)
                            }
                            .buttonStyle(.plain)
                        }
                        .panel()
                    }
                }
                if isDemo {
                    ChannelGrid(title: "Finance TV", channels: LiveChannel.all.filter { $0.group == .finance })
                    ChannelGrid(title: "News with markets", channels: LiveChannel.all.filter { $0.group == .news })
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Finance TV")
                        HiddenNote("Plays live finance channels from around the world.")
                            .panel()
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Live finance"))
        .task {
            await shows.refresh()
            await studio.refresh()
        }
        .task {
            await podcasts.refresh()
        }
        .fullScreenCover(item: $watching) { episode in
            PresentationPlayerView(presentation: episode)
        }
    }
}

enum DanishProgram: Hashable {
    case morgenbors, sample
    case podcast(Podcast)

    var name: String {
        switch self {
        case .morgenbors: "Morgenbørs"
        case .sample: SampleShow.name
        case .podcast(let show): show.name
        }
    }

    var blurb: LocalizedStringKey {
        switch self {
        case .morgenbors: "HCA's morning show, live on weekdays"
        case .sample: "A sample of a daily investment show"
        case .podcast(let show): LocalizedStringKey(show.blurb)
        }
    }

    var note: LocalizedStringKey {
        switch self {
        case .morgenbors: "HCA's morning programme on the stock market, live on weekday mornings and published after the broadcast."
        case .sample: "A sample show made for this repository. Every episode plays the same short, silent clip."
        case .podcast(let show): LocalizedStringKey(show.blurb)
        }
    }
}

private func episodeCaption(_ episode: LiveEpisode, locale: Locale) -> String {
    var text = Browse.day(episode.published, locale: locale)
    if let duration = episode.duration {
        text += ", " + Duration.seconds(duration).formatted(.units(allowed: [.minutes], width: .abbreviated).locale(locale))
    }
    return text
}

private func playEpisode(_ episode: LiveEpisode) {
    let live = LiveChannelPlayer.shared
    withAnimation(.snappy) {
        if live.channel?.id == episode.channelID, !live.hasFailed {
            live.isExpanded = true
        } else {
            live.play(LiveChannel(episode: episode))
        }
    }
}

private struct ProgramCover: View {
    let program: DanishProgram
    let size: CGFloat

    var body: some View {
        Group {
            switch program {
            case .morgenbors:
                Color.clear
                    .overlay {
                        Image("MorgenborsCover")
                            .resizable()
                            .scaledToFill()
                    }
            case .sample:
                ContentImage(url: SampleImage.url("news-4"))
            case .podcast(let show):
                ContentImage(url: PodcastStore.shared.artwork[show.id])
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.22))
        .accessibilityHidden(true)
    }
}

private struct ProgramEmpty: View {
    var body: some View {
        Text("No episodes yet")
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }
}

private struct ProgramCard<Latest: View>: View {
    let program: DanishProgram
    let isLoading: Bool
    @ViewBuilder let latest: () -> Latest

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink {
                ProgramPage(program: program)
            } label: {
                HStack(spacing: 14) {
                    ProgramCover(program: program, size: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: program.name)
                            .font(.headline)
                        Text(program.blurb)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if program == .sample {
                            DemoBadge()
                        }
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 4) {
                        Text("All episodes")
                        Image(systemName: "chevron.right")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tint)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Divider()
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else {
                latest()
            }
        }
        .panel()
    }
}

struct ProgramPage: View {
    let program: DanishProgram
    @State private var podcasts = PodcastStore.shared
    @State private var feed = Feed(fetch: { cursor in try await InderesAPI.morgenborsEpisodes(after: cursor) })
    @AppStorage(Demo.key) private var isDemo = true
    @State private var watching: Presentation?
    @Environment(\.locale) private var locale

    var body: some View {
        let live = LiveChannelPlayer.shared
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    ProgramCover(program: program, size: 76)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(program.note)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if isSample {
                            DemoBadge()
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 12)
                switch program {
                case .morgenbors:
                    if let latest = feed.items.first {
                        ProgramHero(image: latest.imgUrl, fallback: "MorgenborsCover", title: latest.title, caption: Browse.day(latest.liveTime, locale: locale), isPlaying: false) {
                            watching = latest
                        }
                        .padding(.bottom, 16)
                    }
                    ForEach(Browse.groups(Array(feed.items.dropFirst()), by: .month, date: \.liveTime), id: \.start) { group in
                        GroupHeading(title: Text(verbatim: Browse.month(group.start, locale: locale)))
                        DividedRows(items: group.items) { episode in
                            ShowRow(image: episode.imgUrl, title: episode.title, caption: Browse.day(episode.liveTime, locale: locale), isPlaying: false) {
                                watching = episode
                            }
                        }
                        .panel()
                        .padding(.bottom, 10)
                    }
                    if feed.canLoadMore {
                        if feed.error != nil {
                            Button("Try again") {
                                Task {
                                    await feed.loadMore()
                                }
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                        } else {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .task(id: feed.items.count) {
                                    await feed.loadMore()
                                }
                        }
                    } else if !feed.hasLoaded {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 160)
                    } else if feed.items.isEmpty, feed.error != nil {
                        Button("Try again") {
                            Task {
                                await feed.reload()
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 160)
                    }
                case .sample, .podcast:
                    if program == .sample, !isDemo {
                        HiddenNote("Lists the episodes of another publisher's daily investment show.")
                            .panel()
                    }
                    if let latest = onDemand.first {
                        ProgramHero(image: latest.poster, title: latest.title, caption: episodeCaption(latest, locale: locale), isPlaying: live.channel?.id == latest.channelID, isSquare: isPodcast) {
                            playEpisode(latest)
                        }
                        .padding(.bottom, 16)
                    }
                    ForEach(Browse.groups(Array(onDemand.dropFirst()), by: .month, date: \.published), id: \.start) { group in
                        GroupHeading(title: Text(verbatim: Browse.month(group.start, locale: locale)))
                        DividedRows(items: group.items) { episode in
                            ShowRow(image: episode.poster, title: episode.title, caption: episodeCaption(episode, locale: locale), isSquare: isPodcast, isPlaying: live.channel?.id == episode.channelID) {
                                playEpisode(episode)
                            }
                        }
                        .panel()
                        .padding(.bottom, 10)
                    }
                    if isPodcast, !podcasts.hasLoaded {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 160)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text(verbatim: program.name))
        .task {
            switch program {
            case .morgenbors:
                if !feed.hasLoaded {
                    await feed.reload()
                }
            case .sample:
                break
            case .podcast:
                await podcasts.refresh()
            }
        }
        .fullScreenCover(item: $watching) { episode in
            PresentationPlayerView(presentation: episode)
        }
    }

    private var isSample: Bool {
        isDemo && program != .morgenbors
    }

    private var isPodcast: Bool {
        if case .podcast = program { true } else { false }
    }

    private var onDemand: [LiveEpisode] {
        if case .podcast(let show) = program {
            return podcasts.episodes[show.id] ?? []
        }
        return SampleShow.episodes(locale: locale)
    }
}

private struct ProgramHero: View {
    let image: URL?
    var fallback: String?
    let title: String
    let caption: String
    let isPlaying: Bool
    var isSquare = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Group {
                    if isSquare {
                        AudioArtwork(url: image)
                    } else if image == nil, let fallback {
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
                .clipShape(.rect(cornerRadius: 16))
                .overlay(alignment: .bottomTrailing) {
                    PlayBadge(size: 44)
                        .padding(10)
                }
                .overlay {
                    if isPlaying {
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(.tint, lineWidth: 3)
                    }
                }
                .padding(.bottom, 4)
                Text("Latest episode")
                    .font(.caption2.weight(.bold))
                    .textCase(.uppercase)
                    .foregroundStyle(.tint)
                    .padding(.horizontal, 4)
                Text(verbatim: title)
                    .font(.headline)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 4)
                Text(verbatim: caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct ShowRow: View {
    let image: URL?
    var fallback: String?
    let title: String
    let caption: String
    var eyebrow: LocalizedStringKey?
    var isLive = false
    var width: CGFloat = 72
    var isSquare = false
    let isPlaying: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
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
                    .frame(width: isSquare ? 48 : width, height: isSquare ? 48 : (width * 9 / 16).rounded())
                    .clipShape(.rect(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 3) {
                    if isLive {
                        LiveBadge()
                    } else if let eyebrow {
                        Text(eyebrow)
                            .font(.caption2.weight(.bold))
                            .textCase(.uppercase)
                            .foregroundStyle(.tint)
                    }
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
            SectionTitle(title: title, isSample: true)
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
    var artwork: URL?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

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
        context.coordinator.show(artwork, in: controller)
    }

    final class Coordinator {
        private var host: UIHostingController<AudioArtwork>?

        func show(_ artwork: URL?, in controller: AVPlayerViewController) {
            guard let artwork else {
                host?.view.removeFromSuperview()
                host = nil
                return
            }
            if let host {
                host.rootView = AudioArtwork(url: artwork)
                return
            }
            guard let overlay = controller.contentOverlayView else { return }
            let host = UIHostingController(rootView: AudioArtwork(url: artwork))
            host.view.backgroundColor = .clear
            host.view.frame = overlay.bounds
            host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            overlay.addSubview(host.view)
            self.host = host
        }
    }
}

private struct AudioArtwork: View {
    let url: URL?

    var body: some View {
        ZStack {
            Color.black
            ContentImage(url: url)
                .blur(radius: 28)
                .opacity(0.6)
            ContentImage(url: url)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 10))
                .padding(12)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

private struct PodcastRow: View {
    let item: PodcastLatest
    @State private var podcasts = PodcastStore.shared
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 12) {
            ContentImage(url: podcasts.artwork[item.show.id] ?? item.episode.poster)
                .frame(width: 56, height: 56)
                .clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.show.name)
                    .font(.headline)
                Text(verbatim: item.episode.title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(verbatim: item.show.publisher + ", " + Browse.day(item.episode.published, locale: locale))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(.rect)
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
