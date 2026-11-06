import Foundation
import Observation

@Observable
final class MarketDesk {
    private(set) var indexes: [MarketIndex] = []
    private(set) var stocks: [DanishStock] = []
    private(set) var shorts: [ShortedStock] = []
    private(set) var announcements: [Announcement] = []
    private(set) var events: [MarketEvent] = []
    private(set) var quotes: [MarketQuote] = []
    private(set) var macro: [MacroEvent] = []
    private(set) var news: [Headline] = []
    private(set) var hasLoaded = false

    func load(language: String) async {
        async let indexes = try? InderesAPI.marketIndexes()
        async let stocks = try? InderesAPI.danishStocks()
        async let events = try? InderesAPI.calendarEvents(on: .now)
        async let announcements = try? InderesAPI.announcements(nil, language: language, after: nil)
        async let shorts = try? InderesAPI.shortedStocks()
        async let quotes = OpenMarketData.all()
        async let macro = MacroCalendar.events()
        async let news = MarketNews.latest(country: .denmark)
        if let value = await indexes { self.indexes = value }
        if let value = await stocks { self.stocks = value }
        if let value = await events { self.events = value }
        if let value = await announcements { self.announcements = value.items }
        if let value = await shorts { self.shorts = value }
        let quoteValues = await quotes
        if !quoteValues.isEmpty { self.quotes = quoteValues }
        let macroValues = await macro
        if !macroValues.isEmpty { self.macro = macroValues }
        let headlines = await news
        if !headlines.isEmpty { self.news = headlines }
        hasLoaded = true
    }

    func refreshLive(language: String) async {
        async let indexes = try? InderesAPI.marketIndexes()
        async let stocks = try? InderesAPI.danishStocks()
        async let announcements = try? InderesAPI.announcements(nil, language: language, after: nil)
        if let value = await indexes { self.indexes = value }
        if let value = await stocks { self.stocks = value }
        if let value = await announcements { self.announcements = value.items }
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
