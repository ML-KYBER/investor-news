import Foundation

@MainActor
private enum SampleNotices {
    static var items: [Announcement] = []
    static var language = ""
    static var loadedAt = Date.distantPast
}

extension SampleFacts {
    static func load(language: String, now: Date = .now) async -> SampleFacts {
        let desk = MarketDesk.shared
        async let week = notices(language: language, now: now)
        async let ownStocks = desk.stocks.isEmpty ? (try? InderesAPI.danishStocks()) : nil
        async let ownIndexes = desk.indexes.isEmpty ? (try? InderesAPI.marketIndexes()) : nil
        let listed = await ownStocks ?? desk.stocks
        let indexes = await ownIndexes ?? desk.indexes
        let stocks = MediaBarometer.stocks(listed)
        let announcements = await week + desk.announcements
        var seen = Set<String>()
        var facts = SampleFacts()
        facts.session = TradingDay.lastSession(now: now)
        facts.index = indexes.first { $0.symbol == "OMXC25" }?.priceData?.diff1dprc
        facts.moves = stocks.compactMap { slug, stock in
            guard let change = stock.priceData?.diff1dPercentage, let turnover = stock.priceData?.dailyTurnover, let price = stock.priceData?.lastPrice, let name = stock.company?.name else { return nil }
            return Move(slug: slug, name: name.trimmingCharacters(in: .whitespaces), change: change, price: price, currency: stock.currency, turnover: turnover, sector: stock.sector)
        }
        facts.notices = announcements.compactMap { announcement in
            let report = announcement.report
            guard seen.insert(announcement.id).inserted, report.lang == language, let company = report.companies?.first, let slug = company.slug else { return nil }
            return Notice(id: announcement.id, slug: slug, name: company.name.trimmingCharacters(in: .whitespaces), title: report.title, date: report.createdAt, kind: kind(of: announcement), sector: stocks[slug]?.sector)
        }
        facts.quotes = desk.quotes.compactMap { quote in
            quote.date.map { Quote(id: quote.id, value: quote.value, change: quote.change, date: $0) }
        }
        return facts
    }

    private static func kind(of announcement: Announcement) -> Notice.Kind {
        let title = announcement.report.title.lowercased()
        if title.contains("manager") || title.contains("managerial") || title.contains("ledende") {
            return .managers
        }
        return switch announcement.kind {
        case .results: .results
        case .raised, .lowered, .guidance: .outlook
        case .buyback: .buyback
        case .managers: .managers
        default: .other
        }
    }

    private static func notices(language: String, now: Date) async -> [Announcement] {
        if SampleNotices.language == language, now.timeIntervalSince(SampleNotices.loadedAt) < 1800 {
            return SampleNotices.items
        }
        let start = now.addingTimeInterval(-7 * 86_400)
        var items: [Announcement] = []
        var cursor: String?
        for _ in 0..<8 {
            guard let page = try? await InderesAPI.announcements(nil, language: language, after: cursor) else { return items }
            items += page.items
            guard let next = page.nextCursor, let oldest = items.last?.report.createdAt, oldest > start else { break }
            cursor = next
        }
        SampleNotices.items = items
        SampleNotices.language = language
        SampleNotices.loadedAt = now
        return items
    }
}
