import SwiftUI
import WidgetKit

enum NewsItem: Identifiable {
    case hca(Report)
    case external(Headline)

    var id: String {
        switch self {
        case .hca(let report): "hca-\(report.id)"
        case .external(let headline): headline.url.absoluteString
        }
    }

    var date: Date {
        switch self {
        case .hca(let report): report.createdAt
        case .external(let headline): headline.date
        }
    }

    var title: String {
        switch self {
        case .hca(let report): report.title.trimmingCharacters(in: .whitespaces)
        case .external(let headline): headline.title
        }
    }

    var imageURL: URL? {
        switch self {
        case .hca(let report): report.imgUrl
        case .external(let headline): headline.imageURL
        }
    }

    var source: String {
        switch self {
        case .hca: NewsSource.hca.name
        case .external(let headline): headline.source
        }
    }

    var topic: NewsTopic {
        switch self {
        case .hca: NewsSource.hca.topic
        case .external(let headline): headline.topic
        }
    }

    var company: String? {
        switch self {
        case .hca(let report): report.company?.name
        case .external: nil
        }
    }

    var score: Double {
        switch self {
        case .hca: 0
        case .external(let headline): headline.score
        }
    }

    var outlets: [String] {
        switch self {
        case .hca: []
        case .external(let headline): headline.outlets
        }
    }

    var isHCA: Bool {
        if case .hca = self { true } else { false }
    }

    var isPaywalled: Bool {
        switch self {
        case .hca: false
        case .external(let headline): headline.paywalled ?? (NewsSource.named(headline.source)?.access ?? .free != .free)
        }
    }

    var isStock: Bool {
        switch self {
        case .hca: true
        case .external(let headline): headline.isStock
        }
    }

    var rank: Int {
        NewsSource.ranks[source] ?? 0
    }

    static func topStories(_ items: [NewsItem], count: Int) -> [NewsItem] {
        var picked = Array(items.filter { $0.score > 0 }.sorted { $0.score > $1.score }.prefix(count))
        let ids = Set(picked.map(\.id))
        picked += items.filter { $0.imageURL != nil && !ids.contains($0.id) }.prefix(count - picked.count)
        if let lead = picked.prefix(3).firstIndex(where: { $0.imageURL != nil }), lead > 0 {
            picked.insert(picked.remove(at: lead), at: 0)
        }
        return picked
    }

    static func followed(_ items: [NewsItem], slugs: Set<String>, count: Int) -> [NewsItem] {
        var picked = Array(items.filter { $0.isAbout(slugs) }.prefix(count))
        if let lead = picked.prefix(3).firstIndex(where: { $0.imageURL != nil }), lead > 0 {
            picked.insert(picked.remove(at: lead), at: 0)
        }
        return picked
    }

    func isAbout(_ slugs: Set<String>) -> Bool {
        switch self {
        case .hca(let report): report.company?.slug.map(slugs.contains) ?? false
        case .external(let headline): headline.companies.contains(where: slugs.contains)
        }
    }

    static func visible(_ items: [NewsItem], hiddenSources: String, hiddenTopics: String, freeOnly: Bool = false, stocksOnly: Bool = false) -> [NewsItem] {
        let sources = NewsSource.hidden(in: hiddenSources)
        let topics = NewsTopic.hidden(in: hiddenTopics)
        var locked: [Int: Set<String>] = [:]
        if freeOnly {
            for item in items where item.isPaywalled {
                if case .external(let headline) = item, let story = headline.story {
                    locked[story, default: []].insert(headline.source)
                }
            }
        }
        var seen = Set<String>()
        return items.compactMap { item in
            guard !sources.contains(item.source), !topics.contains(item.topic), !(freeOnly && item.isPaywalled), stocksOnly ? item.isStock : !item.isHCA else { return nil }
            var item = item
            if case .external(var headline) = item, !headline.outlets.isEmpty {
                let blocked = headline.story.flatMap { locked[$0] } ?? []
                headline.outlets.removeAll { sources.contains($0) || blocked.contains($0) }
                guard headline.outlets.first == headline.source else { return nil }
                item = .external(headline)
            }
            return seen.insert(item.title.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")).inserted ? item : nil
        }
    }
}

@Observable
final class NewsStore {
    static let shared = NewsStore()

    var headlines: [NewsCountry: [Headline]] = [:]
    let comments = Feed(fetch: { cursor in try await InderesAPI.comments(after: cursor) })
    var hasLoaded = false
    var loadedAt: [String: Date] = [:]
    @ObservationIgnored private var running: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var stamps: [NewsCountry: Date] = [:]

    var danish: [Headline] {
        headlines[.denmark] ?? []
    }

    func refresh(country: NewsCountry, hiddenSources: String) async {
        let key = country.rawValue + "\n" + hiddenSources
        if let task = running[key] {
            await task.value
            return
        }
        let task = Task {
            await load(country: country, hiddenSources: hiddenSources)
            running[key] = nil
        }
        running[key] = task
        await task.value
    }

    private func load(country: NewsCountry, hiddenSources: String) async {
        let newest = comments.items.first?.id
        async let latest = MarketNews.latest(country: country)
        async let commentsLoad: Void = comments.reload()
        if headlines[country] == nil {
            let archived = await MarketNews.archived(country: country)
            if headlines[country] == nil, !archived.isEmpty {
                headlines[country] = archived
            }
        }
        let fresh = await latest
        guard !Task.isCancelled else { return }
        if stamps[country] != fresh.stamp {
            stamps[country] = fresh.stamp
            headlines[country] = fresh.headlines
            if country == .denmark {
                MentionArchive.shared.record(fresh.headlines)
            }
        }
        await commentsLoad
        if comments.items.first?.id != newest {
            WidgetCenter.shared.reloadTimelines(ofKind: "Latest")
        }
        hasLoaded = true
        loadedAt[country.rawValue + "\n" + hiddenSources] = .now
    }

    func refreshIfStale(country: NewsCountry = .denmark) async {
        let hidden = UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? ""
        if let last = loadedAt[country.rawValue + "\n" + hidden], last.timeIntervalSinceNow > -300 {
            return
        }
        await refresh(country: country, hiddenSources: hidden)
    }

    func coverage(of headline: Headline) -> [Headline] {
        guard let story = headline.story, let batch = headlines.values.first(where: { $0.contains { $0.url == headline.url } }) else { return [headline] }
        let members = headline.outlets.compactMap { outlet in
            batch.first { $0.story == story && $0.source == outlet }
        }
        return members.isEmpty ? [headline] : members
    }

    func items(for country: NewsCountry) -> [NewsItem] {
        ((country == .denmark ? comments.items.map(NewsItem.hca) : []) + (headlines[country] ?? []).map(NewsItem.external)).sorted { ($0.date, $1.rank) > ($1.date, $0.rank) }
    }
}
