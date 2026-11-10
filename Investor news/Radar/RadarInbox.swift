import SwiftUI

@Observable
final class RadarInbox {
    static let shared = RadarInbox()
    static let window: TimeInterval = 7 * 86_400
    private static let readKey = "radarInboxRead"
    private static let seenKey = "radarInboxSeen"
    private static let visitedKey = "radarInboxVisited"
    private static let sinceKey = "radarInboxSince"
    private static let baselineKey = "radarInboxBaseline"

    private(set) var read: [String: Date]
    private(set) var firstSeen: [String: Date]
    private(set) var since: Date?
    private(set) var sitting: Set<String> = []
    private(set) var unread = 0
    let baseline: Date
    @ObservationIgnored private var visited: Date?

    init() {
        let defaults = UserDefaults.standard
        let cutoff = Date.now.addingTimeInterval(-30 * 86_400)
        read = (defaults.dictionary(forKey: Self.readKey) as? [String: Date] ?? [:]).filter { $0.value > cutoff }
        firstSeen = (defaults.dictionary(forKey: Self.seenKey) as? [String: Date] ?? [:]).filter { $0.value > cutoff }
        since = defaults.object(forKey: Self.sinceKey) as? Date
        visited = defaults.object(forKey: Self.visitedKey) as? Date
        if let stored = defaults.object(forKey: Self.baselineKey) as? Date {
            baseline = stored
        } else {
            baseline = Date.now.addingTimeInterval(-86_400)
            defaults.set(baseline, forKey: Self.baselineKey)
        }
    }

    func visit(now: Date = .now) {
        if let visited, now.timeIntervalSince(visited) < 1800 {
            self.visited = now
        } else {
            since = visited
            visited = now
            if !sitting.isEmpty {
                sitting = []
            }
            UserDefaults.standard.set(since, forKey: Self.sinceKey)
        }
        UserDefaults.standard.set(now, forKey: Self.visitedKey)
    }

    func leave(now: Date = .now) {
        visited = now
        UserDefaults.standard.set(now, forKey: Self.visitedKey)
    }

    func record(_ keys: [String], now: Date = .now) {
        var seen = firstSeen
        for key in keys where seen[key] == nil {
            seen[key] = now
        }
        guard seen.count != firstSeen.count else { return }
        firstSeen = seen
        UserDefaults.standard.set(seen, forKey: Self.seenKey)
    }

    func markRead(_ keys: [String], now: Date = .now) {
        guard !keys.isEmpty else { return }
        var marked = read
        for key in keys where marked[key] == nil {
            marked[key] = now
        }
        if marked.count != read.count {
            read = marked
            UserDefaults.standard.set(marked, forKey: Self.readKey)
        }
        if !sitting.isSuperset(of: keys) {
            sitting.formUnion(keys)
        }
    }

    func markUnread(_ keys: [String]) {
        var marked = read
        for key in keys {
            marked[key] = nil
        }
        guard marked.count != read.count else { return }
        read = marked
        UserDefaults.standard.set(marked, forKey: Self.readKey)
    }

    func markAllRead(_ events: [RadarEvent]) {
        markRead(events.filter { !isRead($0) }.flatMap(\.keys))
    }

    func isRead(_ event: RadarEvent) -> Bool {
        event.date < baseline || event.keys.contains { read[$0] != nil }
    }

    func isNew(_ event: RadarEvent) -> Bool {
        guard !isRead(event) else { return false }
        guard let seen = event.keys.compactMap({ firstSeen[$0] }).min() else { return true }
        return seen > (since ?? baseline)
    }

    func isShown(_ event: RadarEvent) -> Bool {
        !isRead(event) || event.keys.contains(where: sitting.contains)
    }

    func isUnread(key: String, date: Date, now: Date = .now) -> Bool {
        read[key] == nil && date >= baseline && date > now.addingTimeInterval(-Self.window) && date < Self.horizon(now)
    }

    static func horizon(_ now: Date = .now) -> Date {
        let today = Calendar.current.startOfDay(for: now)
        return Calendar.current.date(byAdding: .day, value: 8, to: today) ?? now.addingTimeInterval(window)
    }

    func unreadCount(_ events: [RadarEvent]) -> Int {
        Set(events.filter { !isRead($0) }.map(\.key)).count
    }

    func publish(unread count: Int) {
        guard count != unread else { return }
        unread = count
        RadarShare.update()
    }
}

struct RadarEvent: Identifiable {
    enum Kind {
        case announcement(Announcement)
        case media(Headline)
        case hca(Report)
        case research(Report)
        case webcast(Presentation)
        case insider(InsiderTrade)
        case short(ShortedStock, ShortedStock.Position)
        case upcoming(MarketEvent)
    }

    enum Group: String, CaseIterable, Identifiable {
        case announcements, hca, media, insiders, shorts, upcoming

        var id: String { rawValue }

        var title: Text {
            switch self {
            case .announcements: Text("Announcements")
            case .hca: Text(verbatim: "HCA")
            case .media: Text("Media")
            case .insiders: Text("Insider trades")
            case .shorts: Text("Short positions")
            case .upcoming: Text("Upcoming")
            }
        }
    }

    let id: String
    let keys: [String]
    let company: Company
    let date: Date
    let hasTime: Bool
    let isAhead: Bool
    let kind: Kind

    var key: String { keys.first ?? id }

    var group: Group {
        switch kind {
        case .announcement: .announcements
        case .hca, .research, .webcast: .hca
        case .media: .media
        case .insider: .insiders
        case .short: .shorts
        case .upcoming: .upcoming
        }
    }

    static func contentKey(_ id: String) -> String { "c-" + id }
    static func mediaKey(_ url: URL) -> String { "m-" + url.absoluteString }
    static func insiderKey(_ id: String) -> String { "i-" + id }
    static func shortKey(_ slug: String, _ position: ShortedStock.Position) -> String { "s-" + slug + position.id }
    static func upcomingKey(_ id: String) -> String { "e-" + id }

    static func alertKeys(company: Company, detail: RadarCompany) -> [String] {
        guard let slug = company.slug else { return [] }
        let positions = detail.shortStock(company)?.positions ?? []
        return detail.announcements.map { contentKey($0.id) } + detail.insiderTrades.map { insiderKey($0.id) } + positions.map { shortKey(slug, $0) }
    }

    static func events(watchlist: Watchlist, radar: RadarStore, desk: MarketDesk, news: NewsStore, language: String, now: Date = .now) -> [RadarEvent] {
        let weekAgo = now.addingTimeInterval(-window)
        let today = Calendar.current.startOfDay(for: now)
        let weekAhead = RadarInbox.horizon(now)
        var stories: [Int: [String]] = [:]
        for headline in news.danish {
            if let story = headline.story {
                stories[story, default: []].append(mediaKey(headline.url))
            }
        }
        var events: [RadarEvent] = []
        for company in watchlist.companies {
            guard let slug = company.slug else { continue }
            let detail = radar.details[slug]
            let mentions = { (companies: [Company]?) in companies?.contains { $0.slug == slug } == true }
            let all = (detail?.announcements ?? []) + desk.announcements.filter { mentions($0.report.companies) }
            for announcement in all.preferring(language) where announcement.report.createdAt > weekAgo {
                let siblings = all.filter { $0.report.createdAt == announcement.report.createdAt }.map { contentKey($0.id) }
                events.append(RadarEvent(id: "a-" + slug + announcement.id, keys: unique([contentKey(announcement.id)] + siblings), company: company, date: announcement.report.createdAt, hasTime: true, isAhead: false, kind: .announcement(announcement)))
            }
            var seenStories = Set<Int>()
            for headline in news.danish where headline.date > weekAgo && headline.companies.contains(slug) {
                if let story = headline.story, !seenStories.insert(story).inserted {
                    continue
                }
                let members = headline.story.flatMap { stories[$0] } ?? []
                events.append(RadarEvent(id: "m-" + slug + headline.url.absoluteString, keys: unique([mediaKey(headline.url)] + members), company: company, date: headline.date, hasTime: true, isAhead: false, kind: .media(headline)))
            }
            var content = Set<String>()
            for post in news.comments.items where post.createdAt > weekAgo && mentions(post.companies) && content.insert(post.id).inserted {
                events.append(RadarEvent(id: "h-" + slug + post.id, keys: [contentKey(post.id)], company: company, date: post.createdAt, hasTime: true, isAhead: false, kind: .hca(post)))
            }
            for report in radar.research where report.createdAt > weekAgo && mentions(report.companies) && content.insert(report.id).inserted {
                events.append(RadarEvent(id: "r-" + slug + report.id, keys: [contentKey(report.id)], company: company, date: report.createdAt, hasTime: true, isAhead: false, kind: .research(report)))
            }
            for webcast in radar.webcasts where webcast.liveTime > weekAgo && webcast.liveTime < weekAhead && mentions(webcast.companies) && content.insert(webcast.id).inserted {
                events.append(RadarEvent(id: "w-" + slug + webcast.id, keys: [contentKey(webcast.id)], company: company, date: webcast.liveTime, hasTime: true, isAhead: webcast.liveTime > now, kind: .webcast(webcast)))
            }
            for trade in detail?.insiderTrades ?? [] {
                guard let day = trade.day, day > weekAgo, day <= now else { continue }
                events.append(RadarEvent(id: "i-" + slug + trade.id, keys: [insiderKey(trade.id)], company: company, date: day, hasTime: false, isAhead: false, kind: .insider(trade)))
            }
            if let stock = detail?.shortStock(company) {
                for position in stock.positions {
                    guard let day = position.day, day > weekAgo, day <= now else { continue }
                    events.append(RadarEvent(id: "s-" + slug + position.id, keys: [shortKey(slug, position)], company: company, date: day, hasTime: false, isAhead: false, kind: .short(stock, position)))
                }
            }
            for event in radar.upcoming where event.company?.slug == slug {
                guard let day = event.event.day, day >= today, day < weekAhead else { continue }
                events.append(RadarEvent(id: "e-" + slug + event.id, keys: [upcomingKey(event.id)], company: company, date: day, hasTime: false, isAhead: true, kind: .upcoming(event)))
            }
        }
        return events.sorted { first, second in
            if first.isAhead != second.isAhead {
                return first.isAhead
            }
            return first.isAhead ? first.date < second.date : first.date > second.date
        }
    }

    private static let window = RadarInbox.window

    private static func unique(_ keys: [String]) -> [String] {
        var seen = Set<String>()
        return keys.filter { seen.insert($0).inserted }
    }
}

struct RadarInboxSync: View {
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared
    @State private var desk = MarketDesk.shared
    @State private var news = NewsStore.shared
    @State private var inbox = RadarInbox.shared
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let events = RadarEvent.events(watchlist: watchlist, radar: radar, desk: desk, news: news, language: locale.language.languageCode?.identifier ?? "da")
        let keys = events.flatMap(\.keys)
        let unread = inbox.unreadCount(events)
        Color.clear
            .onChange(of: keys, initial: true) {
                inbox.record(keys)
            }
            .onChange(of: unread, initial: true) {
                inbox.publish(unread: unread)
            }
            .task(id: scenePhase == .active) {
                guard scenePhase == .active, !watchlist.slugs.isEmpty else { return }
                async let mentions: Void = news.refreshIfStale()
                await radar.loadIfStale(watchlist.slugs)
                await mentions
            }
    }
}

struct UnreadDot: View {
    let key: String
    let date: Date
    let companies: [Company]
    @State private var inbox = RadarInbox.shared
    @State private var watchlist = Watchlist.shared

    var body: some View {
        if companies.contains(where: { watchlist.contains($0.slug) }), inbox.isUnread(key: key, date: date) {
            Circle()
                .fill(.tint)
                .frame(width: 8, height: 8)
                .accessibilityLabel(Text("Unread"))
        }
    }
}
