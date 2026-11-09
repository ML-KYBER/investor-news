import Foundation
import Observation

@Observable
final class MarketDesk {
    static let shared = MarketDesk()

    nonisolated enum Part {
        case dayEvents, shorts, quotes, presentations, listings
    }

    private(set) var indexes: [MarketIndex] = []
    private(set) var stocks: [DanishStock] = []
    private(set) var shorts: [ShortedStock] = []
    private(set) var announcements: [Announcement] = []
    private(set) var dayEvents: [MarketEvent] = []
    private(set) var presentations: [Presentation] = []
    private(set) var listings: [StockListing] = []
    private(set) var quotes: [MarketQuote] = []
    private(set) var macro: [MacroEvent] = []
    private(set) var hasLoaded = false
    private(set) var failedParts: Set<Part> = []
    private(set) var stocksUpdated: Date?
    private(set) var groupStocks: [CompanyGroup: [DanishStock]] = [:]
    private(set) var failedGroups: Set<CompanyGroup> = []
    private var groupTimes: [CompanyGroup: Date] = [:]
    private var indexMembers: [String: Set<String>] = [:]
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var reloading: Task<Void, Never>?

    private static let quietKinds: Set<AnnouncementKind> = [.buyback, .managers, .shareholder, .meeting]
    private static let tellingKinds: Set<AnnouncementKind> = [.raised, .lowered, .guidance, .results]

    var clients: [DanishStock] {
        var best: [String: DanishStock] = [:]
        for stock in stocks where stock.company?.isCoveredBy?.contains(InderesAPI.publisher) == true {
            guard let id = stock.company?.id else { continue }
            if let current = best[id], (current.priceData?.dailyTurnover ?? 0) >= (stock.priceData?.dailyTurnover ?? 0) {
                continue
            }
            best[id] = stock
        }
        return Array(best.values)
    }

    func stocks(in group: CompanyGroup) -> [DanishStock]? {
        switch group {
        case .clients:
            return clients
        case .watchlist:
            return followed
        case .c25:
            guard let members = indexMembers["OMXC25"] else { return nil }
            return stocks.filter { stock in stock.symbol.map { members.contains($0) } ?? false }
        case .stockholm, .helsinki:
            return groupStocks[group]
        }
    }

    func isReady(_ group: CompanyGroup) -> Bool {
        switch group {
        case .clients: hasLoaded
        case .c25: hasLoaded && indexMembers["OMXC25"] != nil
        case .watchlist, .stockholm, .helsinki: groupTimes[group] != nil
        }
    }

    private var followed: [DanishStock] {
        let slugs = Set(Watchlist.shared.slugs)
        var best: [String: DanishStock] = [:]
        for stock in stocks + (groupStocks[.watchlist] ?? []) {
            guard let slug = stock.company?.slug, slugs.contains(slug) else { continue }
            if let current = best[slug], (current.priceData?.dailyTurnover ?? 0) >= (stock.priceData?.dailyTurnover ?? 0) {
                continue
            }
            best[slug] = stock
        }
        return Array(best.values)
    }

    func loadGroup(_ group: CompanyGroup, force: Bool = false) async {
        let isFresh = !force && (groupTimes[group].map { $0 > .now.addingTimeInterval(-60) } ?? false)
        switch group {
        case .clients:
            return
        case .watchlist:
            let known = Set(stocks.compactMap(\.company?.slug))
            let fetched = Set((groupStocks[group] ?? []).compactMap(\.company?.slug))
            let missing = Watchlist.shared.slugs.filter { !known.contains($0) }
            if isFresh, missing.allSatisfy({ fetched.contains($0) }) {
                return
            }
            if missing.isEmpty {
                groupStocks[group] = []
                groupTimes[group] = .now
                failedGroups.remove(group)
            } else if let value = try? await InderesAPI.stocks(slugs: missing) {
                groupStocks[group] = value
                groupTimes[group] = .now
                failedGroups.remove(group)
            } else {
                failedGroups.insert(group)
            }
        case .c25:
            if await members(of: "OMXC25") == nil {
                failedGroups.insert(group)
            } else {
                failedGroups.remove(group)
            }
        case .stockholm, .helsinki:
            guard !isFresh, let index = group.index, let region = group.region else { return }
            async let symbols = members(of: index)
            async let listed = try? InderesAPI.stocks(in: region, segment: group.segment)
            if let symbols = await symbols, let listed = await listed {
                groupStocks[group] = listed.filter { stock in stock.symbol.map { symbols.contains($0) } ?? false }
                groupTimes[group] = .now
                failedGroups.remove(group)
            } else if groupStocks[group] == nil {
                failedGroups.insert(group)
            }
        }
    }

    private func members(of index: String) async -> Set<String>? {
        if let known = indexMembers[index] {
            return known
        }
        let value = await IndexMembers.symbols(index)
        indexMembers[index] = value
        return value
    }

    var newsSlugs: Set<String> {
        let start = TradingDay.reasonStart()
        return Set(announcements
            .filter { $0.report.createdAt > start && $0.kind.map { Self.quietKinds.contains($0) } != true }
            .flatMap { $0.report.companies?.compactMap(\.slug) ?? [] })
    }

    func isClient(_ slug: String?) -> Bool {
        guard let slug else { return false }
        return stocks.contains { $0.company?.slug == slug && $0.company?.isCoveredBy?.contains(InderesAPI.publisher) == true }
    }

    func reason(for stock: DanishStock) -> Announcement? {
        guard let slug = stock.company?.slug else { return nil }
        let start = TradingDay.reasonStart()
        let own = announcements.filter { $0.report.createdAt > start && $0.report.companies?.contains { $0.slug == slug } == true }
        return own.first { $0.kind.map { Self.tellingKinds.contains($0) } == true } ?? own.first { $0.kind.map { Self.quietKinds.contains($0) } != true }
    }

    func load(language: String) async {
        if let loading {
            await loading.value
            return
        }
        let task = Task {
            await fetchAll(language: language)
        }
        loading = task
        await task.value
        loading = nil
    }

    private func fetchAll(language: String) async {
        let day = TradingDay.displayDay()
        async let indexes = try? InderesAPI.marketIndexes()
        async let stocks = try? InderesAPI.danishStocks()
        async let dayEvents = try? InderesAPI.calendarEvents(from: day, through: day)
        async let announcements = Self.recentAnnouncements(language: language)
        async let shorts = try? InderesAPI.shortedStocks()
        async let quotes = OpenMarketData.all()
        async let macro = MacroCalendar.events()
        async let upcoming = try? InderesAPI.presentations(upcoming: true, after: nil)
        async let past = try? InderesAPI.presentations(upcoming: false, after: nil)
        async let listings = try? InderesAPI.stockListings()
        var failed: Set<Part> = []
        if let value = await indexes { self.indexes = value }
        if let value = await stocks {
            self.stocks = value
            stocksUpdated = .now
            FollowerHistory.shared.record(value)
        }
        if let value = await dayEvents { self.dayEvents = value } else { failed.insert(.dayEvents) }
        if let value = await announcements { self.announcements = value }
        if let value = await shorts { self.shorts = value } else { failed.insert(.shorts) }
        let quoteValues = await quotes
        if !quoteValues.isEmpty { self.quotes = quoteValues } else { failed.insert(.quotes) }
        let macroValues = await macro
        if !macroValues.isEmpty { self.macro = macroValues }
        let next = await upcoming
        let recent = await past
        if next != nil || recent != nil {
            self.presentations = (next?.items ?? []) + (recent?.items ?? [])
        } else {
            failed.insert(.presentations)
        }
        if let value = await listings { self.listings = value.upcoming + value.latest } else { failed.insert(.listings) }
        failedParts = failed
        hasLoaded = true
    }

    func refreshLive(language: String) async {
        if !failedParts.isEmpty {
            Task {
                await reloadFailed()
            }
        }
        async let indexes = try? InderesAPI.marketIndexes()
        async let stocks = try? InderesAPI.danishStocks()
        async let announcements = try? InderesAPI.announcements(nil, language: language, after: nil)
        if let value = await indexes { self.indexes = value }
        if let value = await stocks {
            self.stocks = value
            stocksUpdated = .now
            FollowerHistory.shared.record(value)
        }
        if let value = await announcements {
            self.announcements = Self.collapsed(value.items + self.announcements, language: language)
                .sorted { $0.report.createdAt > $1.report.createdAt }
        }
    }

    func reloadFailed() async {
        if let reloading {
            await reloading.value
            return
        }
        let task = Task {
            await fetchFailed()
        }
        reloading = task
        await task.value
        reloading = nil
    }

    private func fetchFailed() async {
        let parts = failedParts
        if parts.contains(.dayEvents) {
            let day = TradingDay.displayDay()
            if let value = try? await InderesAPI.calendarEvents(from: day, through: day) {
                dayEvents = value
                failedParts.remove(.dayEvents)
            }
        }
        if parts.contains(.shorts) {
            await reloadShorts()
        }
        if parts.contains(.quotes) {
            await reloadQuotes()
        }
        if parts.contains(.presentations) {
            async let upcoming = try? InderesAPI.presentations(upcoming: true, after: nil)
            async let past = try? InderesAPI.presentations(upcoming: false, after: nil)
            let next = await upcoming
            let recent = await past
            if next != nil || recent != nil {
                presentations = (next?.items ?? []) + (recent?.items ?? [])
                failedParts.remove(.presentations)
            }
        }
        if parts.contains(.listings), let value = try? await InderesAPI.stockListings() {
            listings = value.upcoming + value.latest
            failedParts.remove(.listings)
        }
    }

    private static func recentAnnouncements(language: String) async -> [Announcement]? {
        let start = TradingDay.reasonStart()
        var items: [Announcement] = []
        var cursor: String?
        for _ in 0..<6 {
            guard let page = try? await InderesAPI.announcements(nil, language: language, after: cursor) else { break }
            items += page.items
            guard let next = page.nextCursor, let oldest = items.last?.report.createdAt, oldest > start else { break }
            cursor = next
        }
        return items.isEmpty ? nil : collapsed(items, language: language)
    }

    private static func collapsed(_ items: [Announcement], language: String) -> [Announcement] {
        let key = { (item: Announcement) in "\(item.report.companies?.first?.name ?? "")\n\(Int(item.report.createdAt.timeIntervalSince1970 / 60))" }
        let preferred = Set(items.filter { $0.report.lang == language }.map(key))
        var seen = Set<String>()
        return items.filter { ($0.report.lang == language || !preferred.contains(key($0))) && seen.insert($0.id).inserted }
    }

    func reloadStocks() async {
        if let value = try? await InderesAPI.danishStocks() {
            stocks = value
            stocksUpdated = .now
            FollowerHistory.shared.record(value)
        }
    }

    func reloadShorts() async {
        if let value = try? await InderesAPI.shortedStocks() {
            shorts = value
            failedParts.remove(.shorts)
        }
    }

    func reloadQuotes() async {
        let value = await OpenMarketData.all()
        if !value.isEmpty {
            quotes = value
            failedParts.remove(.quotes)
        }
    }

    func reloadMacro() async {
        let value = await MacroCalendar.events()
        if !value.isEmpty { macro = value }
    }
}
