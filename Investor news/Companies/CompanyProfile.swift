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
    var regions: [String]? = nil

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
            let dayHighPrice: Double?
            let dayLowPrice: Double?
            let dailyTurnover: Double?
            let dailyVolume: Double?
            let marketCap: Double?
        }

        struct Returns: Decodable {
            let day: Double?
            let week: Double?
            let month: Double?
            let threeMonths: Double?
            let sixMonths: Double?
            let ytd: Double?
            let year: Double?
            let threeYears: Double?
            let fiveYears: Double?
            let tenYears: Double?
        }

        struct Fundamentals: Decodable {
            let eps: Double?
            let sales: Double?
            let ebit: Double?
            let dividend: Double?
        }

        struct ShortHolder: Decodable {
            let positionHolder: String?
            let netShortPercent: Double?
            let positionDate: String?
        }

        struct Events: Decodable {
            struct Edge: Decodable {
                let node: CalendarEvent
            }

            let edges: [Edge]
        }

        let instrumentInsref: Int?
        let isin: String?
        let symbol: String?
        let segment: String?
        let marketplace: Listing.Marketplace?
        let priceData: PriceData?
        let returns: Returns?
        let fundamentalData: Fundamentals?
        let shortInterest: Double?
        let shortPositionJurisdiction: String?
        let currentShortPositions: [ShortHolder]?
        let calendarEvents: Events?
        let recentEarningsEvent: CalendarEvent?
    }

    struct MarketData: Decodable {
        let marketCap: Double?
        let numberOfShares: Int?
    }

    struct Owners: Decodable {
        let source: String?
        let holders: [Owner]?
    }

    struct Owner: Decodable, Identifiable {
        let name: String
        let capitalPercent: Double?
        let votingPowerPercent: Double?

        var id: String { name }
    }

    struct Sector: Decodable {
        let sectorname: String?
        let industry: String?
    }

    struct Meeting: Decodable, Identifiable {
        let agmDate: Date?
        let isExtra: Bool?
        let locationCity: String?
        let locationVenue: String?
        let registrationEnd: String?
        let invitationLink: String?

        var id: Date { agmDate ?? .distantPast }

        var link: URL? {
            guard let url = invitationLink.flatMap(URL.init(string:)), url.scheme?.hasPrefix("http") == true else { return nil }
            return url
        }

        var registrationDeadline: Date? {
            registrationEnd.flatMap(CalendarEvent.day(from:))
        }
    }

    struct Insiders: Decodable {
        struct Edge: Decodable {
            let node: InsiderTrade
        }

        let edges: [Edge]
    }

    let name: String
    let description: String?
    let websiteUrl: String?
    let isCoveredBy: [String]?
    let followersCount: Int?
    let sector: Sector?
    let marketData: MarketData?
    let analysts: [Report.Name]?
    let topOwners: Owners?
    let agmInvitations: [Meeting]?
    let insiderTransactions: Insiders?
    let defaultInstrument: Instrument?

    var isClient: Bool {
        isCoveredBy?.contains(InderesAPI.publisher) == true
    }

    var website: URL? {
        websiteUrl.flatMap { URL(string: $0) }
    }

    var price: Double? {
        defaultInstrument?.priceData.flatMap { $0.livePrice ?? $0.lastPrice }
    }

    var currency: String {
        defaultInstrument?.priceData?.tradeCurrency ?? "DKK"
    }

    var shares: Double? {
        marketData?.numberOfShares.map(Double.init)
    }

    var marketCap: Double? {
        marketData?.marketCap ?? defaultInstrument?.priceData?.marketCap
    }

    var owners: [Owner] {
        (topOwners?.holders ?? []).filter { ($0.capitalPercent ?? 0) > 0 }
    }

    var insiderTrades: [InsiderTrade] {
        (insiderTransactions?.edges ?? []).map(\.node)
    }

    var upcomingEvents: [CalendarEvent] {
        let today = Calendar.current.startOfDay(for: .now)
        return (defaultInstrument?.calendarEvents?.edges ?? []).map(\.node).filter { ($0.day ?? .distantPast) >= today }
    }

    var upcomingMeetings: [Meeting] {
        let today = Calendar.current.startOfDay(for: .now)
        return (agmInvitations ?? []).filter { ($0.agmDate ?? .distantPast) >= today }.sorted { ($0.agmDate ?? .distantPast) < ($1.agmDate ?? .distantPast) }
    }

    var priceToEarnings: Double? {
        guard let price, let eps = defaultInstrument?.fundamentalData?.eps, eps > 0 else { return nil }
        return price / eps
    }

    var dividendYield: Double? {
        guard let price, price > 0, let dividend = defaultInstrument?.fundamentalData?.dividend else { return nil }
        return dividend / price * 100
    }

    var shortStock: ShortedStock {
        let positions = (defaultInstrument?.currentShortPositions ?? []).compactMap { holder -> ShortedStock.Position? in
            guard let name = holder.positionHolder, let percent = holder.netShortPercent else { return nil }
            return ShortedStock.Position(positionHolder: name, netShortPercent: percent, positionDate: holder.positionDate)
        }
        return ShortedStock(id: defaultInstrument?.isin ?? name, name: name, isin: defaultInstrument?.isin, shortInterest: defaultInstrument?.shortInterest ?? 0, currentShortPositions: positions, company: nil, shortPositionJurisdiction: defaultInstrument?.shortPositionJurisdiction)
    }
}

struct InsiderTrade: Identifiable, Decodable {
    let id: String
    let insider: String?
    let position: String?
    let type: String?
    let volume: Double?
    let price: Double?
    let date: String?

    var day: Date? {
        date.flatMap(CalendarEvent.day(from:))
    }

    var value: Double? {
        guard let volume, let price, price > 0 else { return nil }
        return volume * price
    }

    var isBuy: Bool {
        type == "BUY" || type == "SUBSCRIPTION"
    }

    var isSell: Bool {
        type == "SELL" || type == "SHORT_SELL"
    }

    var role: LocalizedStringResource? {
        switch position {
        case "CHIEF_EXECUTIVE_OFFICER": "CEO"
        case "CHIEF_FINANCIAL_OFFICER": "CFO"
        case "MEMBER_OF_THE_BOARD": "Board member"
        case "MEMBER_OF_THE_SUPERVISORY_BOARD": "Supervisory board"
        case "OTHER_SENIOR_MANAGEMENT": "Senior management"
        case "RELATED_PARTY": "Related party"
        case "LEGAL_ENTITY": "Company"
        default: nil
        }
    }

    var kind: LocalizedStringResource {
        switch type {
        case "BUY": "Buy"
        case "SELL": "Sell"
        case "SHORT_SELL": "Short sale"
        case "SUBSCRIPTION": "Subscription"
        case "EXERCISE_OF_SHARE_OPTION", "EXERCISE_OF_RIGHTS_PUT_CALL_OPTIONS": "Options exercised"
        case "APPROVAL_OF_SHARE_OPTION": "Options granted"
        case "RECEPTION_OF_SHARE_PREMIUM": "Share award"
        case "GIFT_DONATION_OR_LEGACY_RECEIVED": "Gift received"
        case "GIFT_DONATION_OR_LEGACY_GIVEN": "Gift given"
        case "PLEDGE": "Pledge"
        case "TERMINATION_OF_PLEDGE": "Pledge released"
        case "LENDING": "Lending"
        case "BORROWING": "Borrowing"
        default: "Other"
        }
    }
}

struct FinancialYear: Identifiable, Decodable {
    let year: Int?
    let quarter: Int?
    let currency: String?
    let revenue: Double?
    let ebitda: Double?
    let ebitReported: Double?
    let ebitPercent: Double?
    let ptp: Double?
    let netIncome: Double?
    let epsReported: Double?
    let dividend: Double?
    let dividendYield: Double?
    let pe: Double?
    let evEbit: Double?
    let evEbitda: Double?
    let evSales: Double?
    let pb: Double?
    let roe: Double?
    let roi: Double?
    let equityRatio: Double?
    let gearingRatio: Double?
    let marketCap: Double?
    let enterpriseValue: Double?
    let sharesTotal: Double?
    let sharePrice: Double?

    var id: Int { year ?? 0 }

    var payoutRatio: Double? {
        guard let dividend, let eps = epsReported, eps > 0 else { return nil }
        return dividend / eps
    }
}

struct CalendarEvent: Decodable, Identifiable {
    let date: String
    let type: String?
    let period: String?
    var dividend: Double?
    var paymentDate: String?
    var marketReaction: Double?

    var id: String { date + (type ?? "") }

    var isDividend: Bool {
        type?.hasSuffix("DIVIDEND") == true
    }

    var payment: Date? {
        paymentDate.flatMap(Self.day(from:))
    }

    var day: Date? {
        Self.day(from: date)
    }

    nonisolated static func day(from string: String) -> Date? {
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

nonisolated struct PricePoint: Decodable, Identifiable, Sendable {
    let price: Double
    let date: Date

    var id: Date { date }
}
