import SwiftUI
import WidgetKit

@Observable
final class NewsStore {
    static let shared = NewsStore()

    var headlines: [NewsCountry: [Headline]] = [:]
    let comments = Feed(fetch: { cursor in try await InderesAPI.comments(after: cursor) })
    var hasLoaded = false
    var loadedAt: [String: Date] = [:]
    @ObservationIgnored private var running: [NewsCountry: (key: String, task: Task<Void, Never>)] = [:]

    static var edition: String {
        Demo.isOn ? "sample-" + AppLanguage.current.rawValue : "live"
    }

    static func key(_ country: NewsCountry, _ hiddenSources: String) -> String {
        [edition, country.rawValue, hiddenSources].joined(separator: "\n")
    }

    func reset() {
        for entry in running.values {
            entry.task.cancel()
        }
        running = [:]
        headlines = [:]
        loadedAt = [:]
        hasLoaded = false
        MentionArchive.shared.reset()
    }

    var isSample: Bool {
        danish.first?.isSample == true
    }

    var danish: [Headline] {
        headlines[.denmark] ?? []
    }

    func refresh(country: NewsCountry, hiddenSources: String) async {
        let key = Self.key(country, hiddenSources)
        if let current = running[country] {
            if current.key == key {
                await current.task.value
                return
            }
            current.task.cancel()
        }
        let task = Task {
            await load(country: country, hiddenSources: hiddenSources)
            if !Task.isCancelled {
                running[country] = nil
            }
        }
        running[country] = (key, task)
        await task.value
    }

    private func load(country: NewsCountry, hiddenSources: String) async {
        let newest = comments.items.first?.id
        async let latest = Self.latest(country: country)
        async let commentsLoad: Void = comments.reload()
        if headlines[country] == nil {
            let archived = Demo.isOn ? await MarketNews.sample(country: country, facts: SampleFacts(), isDanish: AppLanguage.current == .danish) : await MarketNews.archived(country: country)
            if headlines[country] == nil, !archived.isEmpty {
                headlines[country] = archived
            }
        }
        let fresh = await latest
        guard !Task.isCancelled else { return }
        headlines[country] = fresh
        if country == .denmark {
            MentionArchive.shared.record(fresh)
        }
        await commentsLoad
        if comments.items.first?.id != newest {
            WidgetCenter.shared.reloadTimelines(ofKind: "Latest")
        }
        hasLoaded = true
        loadedAt[Self.key(country, hiddenSources)] = .now
    }

    private static func latest(country: NewsCountry) async -> [Headline] {
        guard Demo.isOn else { return await MarketNews.latest(country: country) }
        let language = AppLanguage.current
        return await MarketNews.sample(country: country, facts: await SampleFacts.load(language: language.rawValue), isDanish: language == .danish)
    }

    func refreshIfStale(country: NewsCountry = .denmark) async {
        let hidden = UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? ""
        if let last = loadedAt[Self.key(country, hidden)], last.timeIntervalSinceNow > -300 {
            return
        }
        await refresh(country: country, hiddenSources: hidden)
    }

    func coverage(of headline: Headline) -> [Headline] {
        guard let story = headline.story, let batch = headlines.values.first(where: { $0.contains { $0.url == headline.url } }) else { return [headline] }
        let members = headline.outlets.compactMap { outlet in
            batch.first { $0.story == story && $0.source == outlet }
        }
        return members.isEmpty ? [headline] : members.sorted { $0.date < $1.date }
    }

    func items(for country: NewsCountry) -> [NewsItem] {
        ((country == .denmark ? comments.items.map(NewsItem.hca) : []) + (headlines[country] ?? []).map(NewsItem.external)).sorted { ($0.date, $1.rank) > ($1.date, $0.rank) }
    }
}
