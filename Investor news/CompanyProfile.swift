import Foundation

struct Listing: Decodable {
    struct Marketplace: Decodable {
        let name: String
    }

    struct Quote: Decodable {
        let lastPrice: Double?
        let diff1dPercentage: Double?
        let tradeCurrency: String?
    }

    let symbol: String?
    let marketplace: Marketplace?
    var priceData: Quote?

    var summary: String? {
        let parts = [symbol, marketplace?.name].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

struct CompanySummary: Identifiable, Decodable {
    let id: String
    let name: String
    let slug: String?
    let squareLogoUrl: URL?
    let isCoveredBy: [String]?
    let defaultInstrument: Listing?

    var company: Company {
        Company(name: name, slug: slug, squareLogoUrl: squareLogoUrl)
    }

    var isClient: Bool {
        isCoveredBy?.contains(InderesAPI.publisher) == true
    }
}

struct CompanyProfile: Decodable {
    struct Instrument: Decodable {
        struct PriceData: Decodable {
            let lastPrice: Double?
            let livePrice: Double?
            let diff1d: Double?
            let diff1dPercentage: Double?
            let tradeCurrency: String?
            let updatedAt: Date?
            let yearHighPrice: Double?
            let yearLowPrice: Double?
            let marketCap: Double?
        }

        struct Returns: Decodable {
            let ytd: Double?
            let year: Double?
        }

        struct Events: Decodable {
            struct Edge: Decodable {
                let node: CalendarEvent
            }

            let edges: [Edge]
        }

        let symbol: String?
        let marketplace: Listing.Marketplace?
        let priceData: PriceData?
        let returns: Returns?
        let calendarEvents: Events?
    }

    struct MarketData: Decodable {
        let marketCap: Double?
        let numberOfShares: Int?
    }

    struct Owners: Decodable {
        let holders: [Owner]?
    }

    struct Owner: Decodable {
        let name: String
        let capitalPercent: Double?
    }

    let name: String
    let description: String?
    let websiteUrl: String?
    let isCoveredBy: [String]?
    let marketData: MarketData?
    let analysts: [Report.Name]?
    let topOwners: Owners?
    let defaultInstrument: Instrument?

    var isClient: Bool {
        isCoveredBy?.contains(InderesAPI.publisher) == true
    }

    var website: URL? {
        websiteUrl.flatMap { URL(string: $0) }
    }

    var listing: String? {
        Listing(symbol: defaultInstrument?.symbol, marketplace: defaultInstrument?.marketplace).summary
    }

    var price: Double? {
        defaultInstrument?.priceData.flatMap { $0.livePrice ?? $0.lastPrice }
    }

    var upcomingEvents: [CalendarEvent] {
        let today = Calendar.current.startOfDay(for: .now)
        return (defaultInstrument?.calendarEvents?.edges ?? []).map(\.node).filter { ($0.day ?? .distantPast) >= today }
    }
}

struct CalendarEvent: Decodable, Identifiable {
    let date: String
    let type: String?
    let period: String?

    var id: String { date + (type ?? "") }

    var day: Date? {
        Self.day(from: date)
    }

    static func day(from string: String) -> Date? {
        try? Date(string, strategy: Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }

    var periodLabel: String? {
        period.map { $0.split(separator: "-").reversed().joined(separator: " ") }
    }

    func title(locale: Locale) -> String {
        var kind = kind
        kind.locale = locale
        return [String(localized: kind), periodLabel].compactMap { $0 }.joined(separator: " ")
    }

    var kind: LocalizedStringResource {
        switch type {
        case "ANNUAL_REPORT": "Annual report"
        case "INTERIM_REPORT": "Interim report"
        case "GENERAL_MEETING": "Annual general meeting"
        case "EXTRAORDINARY_GENERAL_MEETING": "Extraordinary general meeting"
        case "CAPITAL_MARKET_DAY": "Capital markets day"
        case "ANALYST_MEETING": "Analyst meeting"
        case "COMPANY_PRESENTATION": "Company presentation"
        case "ROADSHOW": "Roadshow"
        case "DELISTING": "Delisting"
        case let type? where type.hasSuffix("DIVIDEND"): "Dividend"
        default: "Company event"
        }
    }
}

struct PricePoint: Decodable, Identifiable {
    let price: Double
    let date: Date

    var id: Date { date }
}
