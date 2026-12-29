import Foundation
import Observation

nonisolated struct LiveEpisode: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let published: Date
    let duration: TimeInterval?
    let stream: URL
    let poster: URL?
    var show: String
    var isAudio = false

    var channelID: String { show + "-" + id }
}

nonisolated enum SampleShow {
    static let id = "sample-show"
    static let name = "Sample show"

    private static let posters = ["news-4", "news-8", "news-7", "news-6", "news-10"]

    private static let titles: [String.LocalizationValue] = [
        "How to read an interim report",
        "What a share buyback does",
        "Why rates move bond prices",
        "What short interest tells you",
        "Reading a cash flow statement",
    ]

    static func episodes(locale: Locale) -> [LiveEpisode] {
        guard Demo.isOn, let clip = Demo.clip("clip-studio") else { return [] }
        let calendar = Calendar.current
        var day = calendar.startOfDay(for: .now)
        return zip(titles, posters).map { title, poster in
            repeat {
                day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
            } while calendar.isDateInWeekend(day)
            let id = String(calendar.dateComponents([.day], from: .distantPast, to: day).day ?? 0)
            return LiveEpisode(id: id, title: String(localized: LocalizedStringResource(title, locale: locale)), published: day, duration: nil, stream: clip, poster: SampleImage.url(poster), show: Self.id)
        }
    }
}

nonisolated struct Podcast: Identifiable, Hashable {
    let id: String
    let name: String
    let publisher: String
    let blurb: String
    let feed: URL

    static var all: [Podcast] {
        Demo.isOn ? SamplePodcasts.all : live
    }

    private static let live = [
        Podcast(id: "borssnak", name: "Børssnak", publisher: "Saxo Bank", blurb: "Saxo Bank's weekly talk on the markets", feed: URL(string: "https://feed.podbean.com/borssnak/feed.xml")!),
        Podcast(id: "saxo-market-call", name: "Saxo Market Call", publisher: "Saxo Bank", blurb: "Saxo's daily market call, in English", feed: URL(string: "https://feed.podbean.com/saxostrats/feed.xml")!),
        Podcast(id: "investeringspodcasten", name: "Investeringspodcasten", publisher: "Nordnet", blurb: "Nordnet's weekly investment podcast", feed: URL(string: "https://rss.buzzsprout.com/2049142.rss")!),
        Podcast(id: "borsen-investor", name: "Børsen Investor", publisher: "Børsen", blurb: "Børsen on investing and personal finance", feed: URL(string: "https://feed.pod.space/borseninvestor")!),
        Podcast(id: "borsen-morgenbriefing", name: "Børsen Morgenbriefing", publisher: "Børsen", blurb: "The morning's business news from Børsen", feed: URL(string: "https://feed.pod.space/borsenmorgenbriefing")!),
        Podcast(id: "lyn-analyse", name: "Lyn-analyse", publisher: "Finans", blurb: "Finans' quick analysis of the big story", feed: URL(string: "https://www.omnycontent.com/d/playlist/87e48115-d0ce-4e9b-83f0-ae5b01244e0a/e926adbb-3c87-428a-ab8a-b118008f50e5/2c967e2f-3cec-40a1-a5ed-b2ad00a319a4/podcast.rss")!),
        Podcast(id: "euroinvestor-morgennyheder", name: "Morgennyheder", publisher: "Euroinvestor", blurb: "Euroinvestor's morning news from the markets", feed: URL(string: "https://www.omnycontent.com/d/playlist/1283f5f4-2508-4981-a99f-acb500e64dcf/27227e3c-350d-490f-a649-aea7005a9d26/2b6fbc8d-404d-45fe-9754-aea7005af015/podcast.rss")!),
        Podcast(id: "store-penge", name: "Store Penge", publisher: "Ekstra Bladet", blurb: "Ekstra Bladet on money and investing", feed: URL(string: "https://www.omnycontent.com/d/playlist/87e48115-d0ce-4e9b-83f0-ae5b01244e0a/3fbe8edc-3bc4-464e-9bcf-b11100854baf/077d3658-064a-4a8d-8f3d-b11100854dff/podcast.rss")!),
        Podcast(id: "kurs-mod-ugen", name: "Kurs mod ugen", publisher: "Dansk Aktionærforening", blurb: "Dansk Aktionærforening's weekly market update", feed: URL(string: "https://rss.buzzsprout.com/2453415.rss")!),
        Podcast(id: "markedspladsen", name: "Markedspladsen", publisher: "Danske Bank", blurb: "Danske Bank's week in Danish and global economics", feed: URL(string: "https://feeds.soundcloud.com/users/soundcloud:users:281733715/sounds.rss")!),
        Podcast(id: "pengepulsen", name: "PengePulsen", publisher: "Nordea", blurb: "Nordea on investing and your money", feed: URL(string: "https://anchor.fm/s/f7bfca3c/podcast/rss")!),
        Podcast(id: "investor-insights", name: "Investor Insights", publisher: "Nykredit", blurb: "Nykredit's chief strategist on the markets", feed: URL(string: "https://feeds.soundcloud.com/users/soundcloud:users:286367377/sounds.rss")!),
        Podcast(id: "jyske-bank-tv", name: "Jyske Bank TV", publisher: "Jyske Bank", blurb: "Jyske Bank's market videos", feed: URL(string: "https://jyskebank.tv/rss/dk/video/finans/")!),
    ]
}

nonisolated struct PodcastLatest: Identifiable {
    let show: Podcast
    let episode: LiveEpisode

    var id: String { show.id }
}

nonisolated enum PodcastFeed {
    struct Result: Sendable {
        let id: String
        let artwork: URL?
        let episodes: [LiveEpisode]
    }

    @concurrent static func load(_ show: Podcast) async throws -> Result {
        let (data, _) = try await URLSession.shared.data(from: show.feed)
        let parsed = parse(data, show: show.id)
        return Result(id: show.id, artwork: parsed.artwork, episodes: Array(parsed.episodes.prefix(60)))
    }

    static func parse(_ data: Data, show: String) -> (artwork: URL?, episodes: [LiveEpisode]) {
        guard let xml = String(data: data, encoding: .utf8) else { return (nil, []) }
        let parts = xml.split(separator: /<item[\s>]/)
        guard let head = parts.first, parts.count > 1 else { return (nil, []) }
        let artwork = image(in: head)
        let formatters = ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz", "EEE, d MMM yyyy HH:mm:ss Z"].map { format in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = format
            return formatter
        }
        var episodes: [LiveEpisode] = []
        for part in parts.dropFirst() {
            let item = String(part)
            guard let title = tag("title", in: item), !title.isEmpty,
                  let stamp = tag("pubDate", in: item),
                  let published = formatters.lazy.compactMap({ $0.date(from: stamp) }).first,
                  let match = item.firstMatch(of: /<enclosure[^>]*url="([^"]+)"/),
                  let url = URL(string: unescape(String(match.1)))
            else {
                continue
            }
            let type = item.firstMatch(of: /<enclosure[^>]*type="([^"]+)"/).map { String($0.1) } ?? ""
            let isAudio = type.hasPrefix("audio") || (type.isEmpty && ["mp3", "m4a", "aac"].contains(url.pathExtension.lowercased()))
            let id = tag("guid", in: item) ?? url.absoluteString
            episodes.append(LiveEpisode(id: id, title: title, published: published, duration: tag("itunes:duration", in: item).flatMap(seconds), stream: url, poster: image(in: item) ?? artwork, show: show, isAudio: isAudio))
        }
        return (artwork, episodes.sorted { $0.published > $1.published })
    }

    private static func image(in text: Substring) -> URL? {
        image(in: String(text))
    }

    private static func image(in text: String) -> URL? {
        text.firstMatch(of: /<itunes:image[^>]*href="([^"]+)"/).flatMap { URL(string: unescape(String($0.1))) }
    }

    private static func seconds(_ text: String) -> TimeInterval? {
        let parts = text.split(separator: ":")
        let values = parts.compactMap { Double($0) }
        guard !values.isEmpty, values.count == parts.count else { return nil }
        return values.reduce(0) { $0 * 60 + $1 }
    }

    private static func tag(_ name: String, in item: String) -> String? {
        guard let open = item.range(of: "<\(name)>") ?? item.range(of: "<\(name) "),
              let openEnd = item.range(of: ">", range: open.lowerBound..<item.endIndex),
              let close = item.range(of: "</\(name)>", range: openEnd.upperBound..<item.endIndex)
        else {
            return nil
        }
        var text = String(item[openEnd.upperBound..<close.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("<![CDATA[") {
            text = String(text.dropFirst(9).dropLast(3)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return unescape(text)
    }

    private static func unescape(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = text
        for (entity, value) in [("&quot;", "\""), ("&apos;", "'"), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">")] {
            result = result.replacingOccurrences(of: entity, with: value)
        }
        result = result.replacing(/&#(x?)([0-9a-fA-F]+);/) { match in
            let value = UInt32(match.2, radix: match.1.isEmpty ? 10 : 16).flatMap(Unicode.Scalar.init)
            return value.map { String(Character($0)) } ?? String(match.0)
        }
        return result.replacingOccurrences(of: "&amp;", with: "&")
    }
}

@Observable
final class PodcastStore {
    static let shared = PodcastStore()

    private(set) var episodes: [String: [LiveEpisode]] = [:]
    private(set) var artwork: [String: URL] = [:]
    private(set) var hasLoaded = false
    private var loaded: Date?
    private var isLoading = false
    private var language: AppLanguage?

    func reset() {
        episodes = [:]
        artwork = [:]
        hasLoaded = false
        loaded = nil
    }

    var latest: [PodcastLatest] {
        Podcast.all
            .compactMap { show in episodes[show.id]?.first.map { PodcastLatest(show: show, episode: $0) } }
            .sorted { $0.episode.published > $1.episode.published }
    }

    func refresh(force: Bool = false) async {
        if Demo.isOn {
            guard force || !hasLoaded || language != .current else { return }
            for result in SamplePodcasts.results(isDanish: AppLanguage.current == .danish) {
                episodes[result.id] = result.episodes
                artwork[result.id] = result.artwork
            }
            language = .current
            hasLoaded = true
            return
        }
        if !force, let loaded, loaded.timeIntervalSinceNow > -7200 {
            return
        }
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        let results = await withTaskGroup(of: PodcastFeed.Result?.self) { group in
            for show in Podcast.all {
                group.addTask {
                    try? await PodcastFeed.load(show)
                }
            }
            var all: [PodcastFeed.Result] = []
            for await result in group {
                if let result {
                    all.append(result)
                }
            }
            return all
        }
        guard !Demo.isOn else { return }
        for result in results where !result.episodes.isEmpty {
            episodes[result.id] = result.episodes
            if let image = result.artwork {
                artwork[result.id] = image
            }
        }
        hasLoaded = true
        if !results.isEmpty {
            loaded = .now
        }
    }
}

@Observable
final class LiveShows {
    static let shared = LiveShows()

    private(set) var morgenbors: [Presentation] = []
    private(set) var hasLoaded = false
    private var loaded: Date?

    func refresh(force: Bool = false) async {
        if !force, let loaded, loaded.timeIntervalSinceNow > -1800 {
            return
        }
        var complete = true
        if let fresh = try? await InderesAPI.morgenborsEpisodes(after: nil), !fresh.items.isEmpty {
            morgenbors = fresh.items
        } else {
            complete = false
        }
        hasLoaded = true
        if complete {
            loaded = .now
        }
    }
}

@Observable
final class MorgenborsLive {
    struct Broadcast {
        let id: String
        let title: String
        let stream: URL
        let since: Date
    }

    static let shared = MorgenborsLive()
    static let prefix = "studio-"

    private(set) var listed: Presentation?
    private(set) var broadcast: Broadcast?
    private var hasMissed = false
    private var checked: Date?
    private var pending: Task<Void, Never>?

    var episode: Presentation? {
        if let listed {
            return listed
        }
        guard let broadcast else { return nil }
        return Presentation(id: Self.prefix + broadcast.id, title: broadcast.title, imgUrl: nil, liveTime: broadcast.since, isLive: true, videoEmbedUrl: nil, htmlBody: nil, publishers: nil, companies: nil, pageUrl: nil)
    }

    func stream(for presentation: Presentation) -> URL? {
        presentation.id == episode?.id ? broadcast?.stream : nil
    }

    func refresh() async {
        if let pending {
            await pending.value
            return
        }
        if let checked, checked.timeIntervalSinceNow > -45 {
            return
        }
        let task = Task {
            await load()
        }
        pending = task
        await task.value
        pending = nil
    }

    private func load() async {
        async let inderes = InderesAPI.liveMorgenbors()
        async let website = Self.onAir()
        do {
            listed = try await inderes
        } catch {}
        do {
            if let event = try await website {
                hasMissed = false
                if broadcast?.id != event.id || broadcast?.stream != event.hls {
                    broadcast = Broadcast(id: event.id, title: event.title, stream: event.hls, since: .now)
                }
            } else if hasMissed {
                broadcast = nil
            } else {
                hasMissed = true
            }
        } catch {}
        checked = .now
    }

    private static let endpoint = URL(string: "https://hcandersencapital.dk/wp-json/hca/v1/tv-live")!

    private static func onAir() async throws -> Reply.Live? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Copenhagen") ?? .current
        let now = calendar.dateComponents([.weekday, .hour], from: .now)
        guard (2...6).contains(now.weekday ?? 1), (8..<12).contains(now.hour ?? 0) else { return nil }
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        guard (response as? HTTPURLResponse)?.statusCode == 200, reply.error == nil else {
            throw URLError(.badServerResponse)
        }
        guard let live = reply.live, live.title.localizedCaseInsensitiveContains("morgenb") else { return nil }
        return live
    }

    private struct Reply: Decodable {
        struct Live: Decodable {
            let id: String
            let title: String
            let hls: URL
        }

        let live: Live?
        let error: String?
    }
}
