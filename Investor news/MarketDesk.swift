import Foundation
import Observation

@Observable
final class MarketDesk {
    static let shared = MarketDesk()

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
        if let value = await indexes { self.indexes = value }
        if let value = await stocks { self.stocks = value }
        if let value = await dayEvents { self.dayEvents = value }
        if let value = await announcements { self.announcements = value }
        if let value = await shorts { self.shorts = value }
        let quoteValues = await quotes
        if !quoteValues.isEmpty { self.quotes = quoteValues }
        let macroValues = await macro
        if !macroValues.isEmpty { self.macro = macroValues }
        let next = await upcoming
        let recent = await past
        if next != nil || recent != nil {
            self.presentations = (next?.items ?? []) + (recent?.items ?? [])
        }
        if let value = await listings { self.listings = value.upcoming + value.latest }
        hasLoaded = true
    }

    func refreshLive(language: String) async {
        async let indexes = try? InderesAPI.marketIndexes()
        async let stocks = try? InderesAPI.danishStocks()
        async let announcements = try? InderesAPI.announcements(nil, language: language, after: nil)
        if let value = await indexes { self.indexes = value }
        if let value = await stocks { self.stocks = value }
        if let value = await announcements {
            self.announcements = Self.collapsed(value.items + self.announcements, language: language)
                .sorted { $0.report.createdAt > $1.report.createdAt }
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

    func reloadIndexes() async {
        if let value = try? await InderesAPI.marketIndexes() { indexes = value }
    }

    func reloadStocks() async {
        if let value = try? await InderesAPI.danishStocks() { stocks = value }
    }

    func reloadShorts() async {
        if let value = try? await InderesAPI.shortedStocks() { shorts = value }
    }

    func reloadQuotes() async {
        let value = await OpenMarketData.all()
        if !value.isEmpty { quotes = value }
    }

    func reloadMacro() async {
        let value = await MacroCalendar.events()
        if !value.isEmpty { macro = value }
    }
}
