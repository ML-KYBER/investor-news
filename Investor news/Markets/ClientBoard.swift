import Foundation
import Observation

struct ClientHealth: Identifiable {
    enum Attention: Identifiable {
        case stale(days: Int?)
        case media(count: Int)
        case results(Date)

        var id: String {
            switch self {
            case .stale: "stale"
            case .media: "media"
            case .results: "results"
            }
        }
    }

    let stock: DanishStock
    let slug: String
    let company: Company
    let buzz: MediaBuzz?
    let short: Double?
    let nextEvent: MarketEvent?
    let lastHCA: Date?
    let hcaCount: Int

    var id: String { slug }

    var daysSinceHCA: Int? {
        lastHCA.map { Calendar.current.dateComponents([.day], from: $0, to: .now).day ?? 0 }
    }

    var isStale: Bool {
        (daysSinceHCA ?? 99) >= 30
    }

    var reportsSoon: Date? {
        guard let event = nextEvent, event.type?.hasSuffix("REPORT") == true, let day = event.event.day, day.timeIntervalSinceNow < 7 * 86_400 else { return nil }
        return day
    }

    var attention: [Attention] {
        var items: [Attention] = []
        if isStale {
            items.append(.stale(days: daysSinceHCA))
        }
        if let buzz, buzz.isUnusual {
            items.append(.media(count: buzz.recent.count))
        }
        if let day = reportsSoon {
            items.append(.results(day))
        }
        return items
    }
}

enum ClientOrder: CaseIterable, Identifiable {
    case attention, change, followers, name

    var id: Self { self }
}

@Observable
final class ClientHealthStore {
    static let shared = ClientHealthStore()
    static let staleAfter = 30
    static let window = 60

    private(set) var clients: [ClientHealth] = []
    private(set) var hcaPosts: [Report] = []
    private(set) var events: [MarketEvent] = []
    private(set) var isLoading = false
    private var loadedAt: Date?

    func load(stocks: [DanishStock], shorts: [ShortedStock], headlines: [Headline], force: Bool = false) async {
        if force || loadedAt == nil || (loadedAt?.timeIntervalSinceNow ?? 0) < -1800 {
            isLoading = clients.isEmpty
            let today = Calendar.current.startOfDay(for: .now)
            let end = Calendar.current.date(byAdding: .day, value: 45, to: today) ?? today
            async let eventsLoad = try? InderesAPI.calendarEvents(from: today, through: end)
            async let postsLoad = recentPosts()
            if let value = await eventsLoad {
                events = value
            }
            hcaPosts = await postsLoad
            loadedAt = .now
        }
        clients = build(stocks: stocks, shorts: shorts, headlines: headlines)
        isLoading = false
    }

    func rebuild(stocks: [DanishStock], shorts: [ShortedStock], headlines: [Headline]) {
        guard loadedAt != nil, !stocks.isEmpty else { return }
        clients = build(stocks: stocks, shorts: shorts, headlines: headlines)
    }

    func posts(for slug: String, days: Int) -> [Report] {
        let cutoff = Date.now.addingTimeInterval(-Double(days) * 86_400)
        return hcaPosts.filter { $0.createdAt >= cutoff && $0.companies?.contains { $0.slug == slug } == true }
    }

    func events(for slug: String) -> [MarketEvent] {
        events.filter { $0.company?.slug == slug }.sorted { ($0.event.day ?? .distantFuture) < ($1.event.day ?? .distantFuture) }
    }

    private func recentPosts() async -> [Report] {
        let cutoff = Date.now.addingTimeInterval(-Double(Self.window) * 86_400)
        var posts: [Report] = []
        var cursor: String?
        for _ in 0..<12 {
            guard let page = try? await InderesAPI.comments(after: cursor) else { break }
            posts += page.items
            if page.items.last.map({ $0.createdAt < cutoff }) ?? true {
                break
            }
            guard let next = page.nextCursor else { break }
            cursor = next
        }
        if let reports = try? await InderesAPI.reports(after: nil) {
            posts += reports.items
        }
        return posts.filter { $0.createdAt >= cutoff }
    }

    private func build(stocks: [DanishStock], shorts: [ShortedStock], headlines: [Headline]) -> [ClientHealth] {
        let buzz = Dictionary(MediaBarometer.buzz(headlines).map { ($0.slug, $0) }, uniquingKeysWith: { first, _ in first })
        return stocks.compactMap { stock in
            guard let listed = stock.company, let slug = listed.slug else { return nil }
            let own = posts(for: slug, days: Self.window)
            return ClientHealth(
                stock: stock,
                slug: slug,
                company: Company(name: listed.name, slug: slug, squareLogoUrl: listed.squareLogoUrl),
                buzz: buzz[slug],
                short: shorts.first { $0.company?.slug == slug }?.shortInterest,
                nextEvent: events(for: slug).first { ($0.event.day ?? .distantPast) >= Calendar.current.startOfDay(for: .now) },
                lastHCA: own.map(\.createdAt).max(),
                hcaCount: own.count
            )
        }
    }
}

struct ClientWeek {
    let from: Date
    let to: Date
    let weekChange: Double?
    let indexChange: Double?
    let announcements: [Report]
    let headlines: [Headline]
    let posts: [Report]
    let events: [MarketEvent]

    static func load(client: ClientHealth, board: ClientHealthStore, language: String) async -> ClientWeek {
        let now = Date.now
        let from = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now
        async let historyLoad = try? InderesAPI.priceHistory(client.slug)
        async let indexLoad = try? InderesAPI.indexHistory("OMXC25", scale: .day, from: Calendar.current.date(byAdding: .day, value: -14, to: now) ?? now)
        async let announcementsLoad = try? InderesAPI.companyAnnouncements(client.slug, language: language, after: nil)
        let history = (await historyLoad ?? []).sorted { $0.date < $1.date }
        let index = (await indexLoad ?? []).sorted { $0.date < $1.date }
        func change(_ points: [(date: Date, value: Double)]) -> Double? {
            guard let last = points.last, let start = points.last(where: { $0.date <= from }) ?? points.first, start.value > 0 else { return nil }
            return (last.value / start.value - 1) * 100
        }
        let announcements = (await announcementsLoad?.items ?? []).map(\.report).filter { $0.createdAt >= from }
        return ClientWeek(
            from: from,
            to: now,
            weekChange: change(history.map { ($0.date, $0.price) }),
            indexChange: change(index.map { ($0.date, $0.value) }),
            announcements: announcements,
            headlines: (client.buzz?.week ?? []).sorted { $0.date > $1.date },
            posts: board.posts(for: client.slug, days: 7),
            events: Array(board.events(for: client.slug).prefix(2))
        )
    }
}
