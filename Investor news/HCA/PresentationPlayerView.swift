import AVKit
import SwiftUI

struct PresentationPlayerView: View {
    let presentation: Presentation
    var startTime: Double? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var mode = Mode.loading

    private enum Mode {
        case loading
        case recording(Playback)
        case live(LivePlayback)
        case processing
        case web
    }

    var body: some View {
        NavigationStack {
            Group {
                switch mode {
                case .loading:
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .recording(let playback):
                    RecordingContent(playback: playback)
                case .live(let playback):
                    LiveContent(playback: playback)
                case .processing:
                    ContentUnavailableView("Recording on its way", systemImage: "film", description: Text("The broadcast has ended. The recording starts here as soon as it is ready."))
                case .web:
                    if let url = presentation.videoEmbedUrl {
                        WebContainer(url: Videosync.eventPage(url))
                            .ignoresSafeArea(edges: .bottom)
                    } else {
                        ContentUnavailableView("No video for this presentation", systemImage: "film")
                    }
                }
            }
            .background(.black)
            .navigationTitle(presentation.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
            .toolbar(verticalSizeClass == .compact ? .hidden : .automatic, for: .navigationBar)
            .overlay(alignment: .topTrailing) {
                if verticalSizeClass == .compact {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .padding(8)
                    .accessibilityLabel(Text("Close"))
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden(verticalSizeClass == .compact)
        .persistentSystemOverlays(verticalSizeClass == .compact ? .hidden : .automatic)
        .rotates()
        .task {
            await start()
        }
        .onDisappear {
            switch mode {
            case .recording(let playback): playback.stop()
            case .live(let playback): playback.stop()
            default: break
            }
        }
    }

    private func start() async {
        LiveChannelPlayer.shared.stop()
        let studio = MorgenborsLive.shared.stream(for: presentation)
        let url = presentation.videoEmbedUrl
        var event: VideosyncEvent?
        if let url {
            event = try? await Videosync.event(from: url)
        }
        guard !Task.isCancelled else { return }
        let isOver = event?.hasEnded == true || event?.recording != nil
        if let streamURL = event?.liveStreamURL ?? (isOver ? nil : studio) {
            let playback = LivePlayback(pageURL: url, streamURL: streamURL, slideURL: event?.liveSlideURL, item: presentation.isSample ? await SampleEvents.film(streamURL) : nil)
            mode = .live(playback)
            playback.player.play()
            NowPlaying.set(player: playback.player, title: presentation.title, subtitle: String(localized: "Live"), isLive: true, artworkURL: presentation.imgUrl)
            async let slides: Void = playback.followSlides()
            try? await Task.sleep(for: .seconds(6))
            if playback.player.currentItem?.status == .failed {
                playback.stop()
                mode = .web
            }
            await slides
            guard playback.hasEnded, !Task.isCancelled else { return }
            await playback.playOut()
            guard playback.isActive, !Task.isCancelled else { return }
            playback.stop()
            if let recording = playback.recording {
                await play(recording, autoplay: false)
            } else if let url {
                await waitForRecording(from: url, autoplay: false)
            } else {
                await waitForEpisode()
            }
        } else if let recording = event?.recording {
            await play(recording)
        } else if let url, event?.hasEnded == true {
            await waitForRecording(from: url)
        } else if presentation.id.hasPrefix(MorgenborsLive.prefix) {
            await waitForEpisode()
        } else {
            mode = .web
        }
    }

    private func waitForEpisode() async {
        mode = .processing
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(30))
            guard let episode = try? await InderesAPI.morgenborsEpisodes(after: nil).items.first,
                  Calendar.current.isDateInToday(episode.liveTime),
                  let url = episode.videoEmbedUrl,
                  let recording = try? await Videosync.event(from: url).recording
            else {
                continue
            }
            await play(recording, autoplay: false)
            return
        }
    }

    private func waitForRecording(from url: URL, autoplay: Bool = true) async {
        mode = .processing
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(30))
            if let recording = try? await Videosync.event(from: url).recording {
                await play(recording, autoplay: autoplay)
                return
            }
        }
    }

    private func play(_ recording: Recording, autoplay: Bool = true) async {
        guard !Task.isCancelled else { return }
        let playback = Playback(recording: recording, item: presentation.isSample ? await SampleEvents.film(recording.videoURL) : nil)
        mode = .recording(playback)
        if autoplay {
            playback.player.play()
        }
        NowPlaying.set(player: playback.player, title: presentation.title, subtitle: presentation.isSample ? SampleCompany.name : "HC Andersen Capital", isLive: false, artworkURL: presentation.imgUrl)
        if let startTime, startTime > 0 {
            await playback.player.seek(to: CMTime(seconds: startTime, preferredTimescale: 600))
        }
        async let images: Void = playback.loadSlideImages()
        async let tracking: Void = playback.trackPlayback()
        _ = await (images, tracking)
    }
}

@Observable
private final class Playback {
    let player: AVPlayer
    let slides: [Recording.Slide]
    private(set) var images: [URL: UIImage] = [:]
    private(set) var currentIndex = 0
    private var pendingSeeks = 0

    init(recording: Recording, item: AVPlayerItem? = nil) {
        player = AVPlayer(playerItem: item ?? AVPlayerItem(url: recording.videoURL))
        slides = recording.slides
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        NowPlaying.clear(player)
    }

    func showSlide(_ index: Int) {
        guard slides.indices.contains(index), index != currentIndex else { return }
        currentIndex = index
        pendingSeeks += 1
        let time = CMTime(seconds: slides[index].time, preferredTimescale: 600)
        Task {
            _ = await player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
            pendingSeeks -= 1
        }
    }

    func trackPlayback() async {
        while !Task.isCancelled {
            if pendingSeeks == 0 {
                let seconds = player.currentTime().seconds
                let index = slides.lastIndex { $0.time <= seconds } ?? 0
                if index != currentIndex {
                    currentIndex = index
                }
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    func loadSlideImages() async {
        for slide in slides where images[slide.imageURL] == nil {
            guard let data = try? await URLSession.shared.data(from: slide.imageURL).0 else { continue }
            images[slide.imageURL] = UIImage(data: data)
        }
    }
}

@Observable
private final class LivePlayback {
    let player: AVPlayer
    private(set) var slideImage: UIImage?
    private(set) var hasEnded = false
    private(set) var recording: Recording?
    private var slideURL: URL?
    private(set) var isActive = true
    private var hasPlayedToEnd = false
    private var endObserver: (any NSObjectProtocol)?
    private let pageURL: URL?
    private let streamURL: URL

    init(pageURL: URL?, streamURL: URL, slideURL: URL?, item: AVPlayerItem? = nil) {
        player = AVPlayer(playerItem: item ?? AVPlayerItem(url: streamURL))
        self.pageURL = pageURL
        self.streamURL = streamURL
        self.slideURL = slideURL
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.hasPlayedToEnd = true
            }
        }
    }

    func stop() {
        isActive = false
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        NowPlaying.clear(player)
    }

    func followSlides() async {
        var shownURL: URL?
        while isActive && !hasEnded && !Task.isCancelled {
            if let slideURL, slideURL != shownURL,
               let data = try? await URLSession.shared.data(from: slideURL).0 {
                slideImage = UIImage(data: data)
                shownURL = slideURL
            }
            try? await Task.sleep(for: .seconds(10))
            guard let pageURL else {
                await MorgenborsLive.shared.refresh()
                if isActive, MorgenborsLive.shared.broadcast?.stream != streamURL {
                    hasEnded = true
                }
                continue
            }
            guard let event = try? await Videosync.event(from: pageURL), isActive else { continue }
            if event.hasEnded {
                recording = event.recording
                hasEnded = true
            } else if let url = event.liveSlideURL {
                slideURL = url
            }
        }
    }

    func playOut() async {
        var stalled = 0
        while isActive && !hasPlayedToEnd && stalled < 45 && !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            if player.currentItem?.status == .failed || player.timeControlStatus == .waitingToPlayAtSpecifiedRate {
                stalled += 1
            } else {
                stalled = 0
            }
        }
    }
}

private struct RecordingContent: View {
    let playback: Playback
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        if verticalSizeClass == .compact {
            HStack(spacing: 12) {
                if !playback.slides.isEmpty {
                    slides
                }
                VideoPlayer(player: playback.player)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .frame(maxWidth: playback.slides.isEmpty ? .infinity : 240)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 12) {
                if !playback.slides.isEmpty {
                    slides
                }
                VideoPlayer(player: playback.player)
                    .aspectRatio(16 / 9, contentMode: .fit)
                if playback.slides.count > 1 {
                    SlideStrip(playback: playback)
                        .padding(.top, 8)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
        }
    }

    private var slides: some View {
        TabView(selection: Binding(get: { playback.currentIndex }, set: { playback.showSlide($0) })) {
            ForEach(playback.slides.indices, id: \.self) { index in
                SlideView(image: playback.images[playback.slides[index].imageURL])
                    .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .aspectRatio(16 / 9, contentMode: .fit)
    }
}

private struct LiveContent: View {
    let playback: LivePlayback
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        if verticalSizeClass == .compact {
            HStack(spacing: 12) {
                if playback.slideImage != nil {
                    SlideView(image: playback.slideImage)
                }
                video
                    .frame(maxWidth: playback.slideImage == nil ? .infinity : 240)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 12) {
                if playback.slideImage != nil {
                    SlideView(image: playback.slideImage)
                }
                video
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
        }
    }

    private var video: some View {
        VideoPlayer(player: playback.player)
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay(alignment: .topLeading) {
                LiveBadge()
                    .padding(10)
            }
    }
}

private struct SlideStrip: View {
    let playback: Playback

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Slide \(playback.currentIndex + 1) of \(playback.slides.count)")
                    .foregroundStyle(.secondary)
                if let title = playback.slides[playback.currentIndex].title {
                    Text(verbatim: title)
                        .foregroundStyle(.white)
                    Spacer(minLength: 8)
                    DemoBadge()
                }
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 8) {
                        ForEach(playback.slides.indices, id: \.self) { index in
                            Button {
                                playback.showSlide(index)
                            } label: {
                                AsyncImage(url: playback.slides[index].thumbnailURL) { image in
                                    image.resizable().scaledToFill()
                                } placeholder: {
                                    Color.white.opacity(0.08)
                                }
                                .frame(width: 104, height: 58)
                                .clipShape(.rect(cornerRadius: 6))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(.white, lineWidth: index == playback.currentIndex ? 2 : 0)
                                }
                                .opacity(index == playback.currentIndex ? 1 : 0.5)
                            }
                            .buttonStyle(.plain)
                            .id(index)
                        }
                    }
                    .padding(.horizontal)
                }
                .scrollIndicators(.hidden)
                .frame(height: 58)
                .onChange(of: playback.currentIndex) {
                    withAnimation(.snappy) {
                        proxy.scrollTo(playback.currentIndex, anchor: .center)
                    }
                }
            }
        }
    }
}

private struct SlideView: View {
    let image: UIImage?

    var body: some View {
        Color.white.opacity(0.06)
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                }
            }
    }
}
