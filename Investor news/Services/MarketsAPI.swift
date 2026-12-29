import Foundation

struct MarketIndex: Identifiable, Decodable {
    struct PriceData: Decodable {
        let livePrice: Double?
        let diff1dprc: Double?
        let updatedAt: Date?
    }

    struct Returns: Decodable {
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

    struct History: Decodable {
        let data: [Point]

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            data = try container.decodeIfPresent([Point].self, forKey: .data) ?? []
        }

        private enum CodingKeys: String, CodingKey {
            case data
        }
    }

    struct Point: Identifiable, Decodable {
        let date: Date
        let value: Double

        var id: Date { date }
    }

    let id: String
    let name: String
    let symbol: String?
    let marketOpen: String?
    let marketClose: String?
    private(set) var priceData: PriceData?
    let returns: Returns?
    let priceHistory: History?

    var isDanish: Bool {
        symbol?.hasPrefix("OMXC") == true
    }

    var shortName: String {
        switch symbol {
        case "OMXC25": "C25"
        case "OMXCPI": "OMXC PI"
        case "OMXO20PI": "Oslo 20"
        case "OMXSPI": "OMXS PI"
        case "OMXHPI": "OMXH PI"
        case "OMXHCAPGI": "OMXH Cap"
        default: symbol ?? name
        }
    }

    var beforeOpening: MarketIndex {
        guard let priceData, priceData.diff1dprc == 0, let updated = priceData.updatedAt, let last = priceHistory?.data.last,
              !Calendar.current.isDate(updated, inSameDayAs: last.date), updated > last.date,
              let previous = priceHistory?.data.last(where: { !Calendar.current.isDate($0.date, inSameDayAs: last.date) }), previous.value > 0
        else { return self }
        var index = self
        index.priceData = PriceData(livePrice: last.value, diff1dprc: (last.value / previous.value - 1) * 100, updatedAt: last.date)
        return index
    }

    var session: [Point] {
        let calendar = Calendar.current
        let live = priceData.flatMap { data in data.livePrice.flatMap { price in data.updatedAt.map { Point(date: $0, value: price) } } }
        guard let last = priceHistory?.data.last else { return [live].compactMap { $0 } }
        var points = priceHistory?.data.filter { calendar.isDate($0.date, inSameDayAs: last.date) } ?? []
        if let live, live.date > last.date {
            if calendar.isDate(live.date, inSameDayAs: last.date) {
                points.append(live)
            } else {
                points = [live]
            }
        }
        return points
    }
}

struct MarketEvent: Identifiable, Decodable {
    struct Instrument: Decodable {
        struct PriceData: Decodable {
            let tradeCurrency: String?
            let lastPrice: Double?
        }

        let priceData: PriceData?
        let company: CompanySummary?
    }

    let id: String
    let date: String
    let type: String?
    let period: String?
    let dividend: Double?
    let paymentDate: String?
    let instrument: Instrument?

    var event: CalendarEvent {
        CalendarEvent(date: date, type: type, period: period, paymentDate: paymentDate)
    }

    var company: CompanySummary? {
        instrument?.company
    }
}

struct Mover: Identifiable, Decodable {
    struct PriceData: Decodable {
        let lastPrice: Double?
        let diff1dPercentage: Double?
    }

    let name: String
    let priceData: PriceData?
    let company: CompanySummary?

    var id: String { company?.id ?? name }
}

struct Movers {
    let gainers: [Mover]
    let losers: [Mover]
}

struct GeneralMeeting: Identifiable, Decodable {
    let id: String
    let agmDate: Date?
    let isExtra: Bool?
    let locationCity: String?
    let locationVenue: String?
    let invitationLink: String?
    let company: CompanySummary?
}

struct StockListing: Identifiable, Decodable {
    let id: String
    let tradingStartDate: String?
    let market: String?
    let subscriptionPrice: Double?
    let subscriptionPriceCurrency: String?
    let company: CompanySummary?
}

extension InderesAPI {
    private static let companyFields = "id name slug squareLogoUrl isCoveredBy defaultInstrument { symbol marketplace { name } priceData { lastPrice diff1dPercentage tradeCurrency } }"

    private static let dividendTypes = ["ANNUAL_DIVIDEND", "BONUS_DIVIDEND", "MONTHLY_DIVIDEND", "QUARTERLY_DIVIDEND", "HALF_YEAR_DIVIDEND", "TRIANNUAL_DIVIDEND", "BI_MONTHLY_DIVIDEND"]

    private static let eventTypes = ["INTERIM_REPORT", "ANNUAL_REPORT", "GENERAL_MEETING", "EXTRAORDINARY_GENERAL_MEETING", "CAPITAL_MARKET_DAY", "ANALYST_MEETING", "COMPANY_PRESENTATION", "ROADSHOW", "COMPANY_UPDATE", "BUSINESS_REVIEW", "DELISTING"]

    static func marketIndexes() async throws -> [MarketIndex] {
        let start = Date.now.addingTimeInterval(-5 * 86_400).formatted(.iso8601.year().month().day())
        let query = "{ marketIndexes { id name symbol marketOpen marketClose priceData { livePrice diff1dprc updatedAt } returns { week month ytd year } priceHistory(scale: DAY, startDate: \"\(start)\") { data { date value } } } }"
        let payload: IndexesPayload = try await send(query: query, variables: NoVariables())
        let recent = Date.now.addingTimeInterval(-7 * 86_400)
        return payload.marketIndexes
            .filter { ($0.priceData?.updatedAt ?? .distantPast) > recent }
            .map(\.beforeOpening)
            .sorted { $0.isDanish && !$1.isDanish }
    }

    static func movers() async throws -> Movers {
        let fields = "edges { node { name priceData { lastPrice diff1dPercentage } company { id name slug squareLogoUrl isCoveredBy } } }"
        let query = """
            {
              gainers: instruments(first: 3, filter: {regions: [DENMARK]}, orderBy: {field: priceData_diff1dPercentage, direction: DESC, ignoreNullSortValues: true}) { \(fields) }
              losers: instruments(first: 3, filter: {regions: [DENMARK]}, orderBy: {field: priceData_diff1dPercentage, direction: ASC, ignoreNullSortValues: true}) { \(fields) }
            }
            """
        let payload: MoversPayload = try await send(query: query, variables: NoVariables())
        return Movers(gainers: payload.gainers.edges.map(\.node), losers: payload.losers.edges.map(\.node))
    }

    private static func calendarQuery(first: Int) -> String {
        """
        query($after: String, $filter: CalendarEventFilter) {
          calendarEvents(first: \(first), after: $after, filter: $filter) {
            pageInfo { hasNextPage endCursor }
            edges { node { id date type period dividend paymentDate instrument { priceData { tradeCurrency lastPrice } company { \(companyFields) } } } }
          }
        }
        """
    }

    static func calendar(dividends: Bool, after cursor: String?) async throws -> Page<MarketEvent> {
        let today = Date.now.formatted(.iso8601.year().month().day())
        let variables = CalendarVariables(after: cursor, filter: .init(regions: ["DENMARK"], date_gte: today, type: dividends ? dividendTypes : eventTypes))
        let payload: CalendarPayload = try await send(query: calendarQuery(first: 30), variables: variables)
        return payload.calendarEvents.page
    }

    static func calendarEvents(from start: Date, through end: Date) async throws -> [MarketEvent] {
        let style = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        var items: [MarketEvent] = []
        var cursor: String?
        for _ in 0..<8 {
            let variables = CalendarVariables(after: cursor, filter: .init(regions: ["DENMARK"], date_gte: start.formatted(style), type: eventTypes + dividendTypes, date_lte: end.formatted(style)))
            let payload: CalendarPayload = try await send(query: calendarQuery(first: 100), variables: variables)
            let page = payload.calendarEvents.page
            items += page.items
            guard let next = page.nextCursor else { break }
            cursor = next
        }
        return items
    }

    static func generalMeetings(after cursor: String?) async throws -> Page<GeneralMeeting> {
        let query = """
            query($after: String, $filter: AgmInvitationFilter) {
              agmInvitations(first: 30, after: $after, filter: $filter) {
                pageInfo { hasNextPage endCursor }
                edges { node { id agmDate isExtra locationCity locationVenue invitationLink company { \(companyFields) } } }
              }
            }
            """
        let today = Date.now.formatted(.iso8601.year().month().day())
        let variables = MeetingVariables(after: cursor, filter: .init(regions: ["DENMARK"], startDate: today))
        let payload: MeetingsPayload = try await send(query: query, variables: variables)
        return payload.agmInvitations.page
    }

    static func stockListings() async throws -> (upcoming: [StockListing], latest: [StockListing]) {
        let fields = "id tradingStartDate market subscriptionPrice subscriptionPriceCurrency company { \(companyFields) }"
        let query = "{ ipos(filter: {regions: [DENMARK]}) { upcoming { \(fields) } latest { \(fields) } } }"
        let payload: ListingsPayload = try await send(query: query, variables: NoVariables())
        return (payload.ipos.upcoming ?? [], payload.ipos.latest ?? [])
    }

    private struct NoVariables: Encodable {}

    private struct CalendarVariables: Encodable {
        struct Filter: Encodable {
            let regions: [String]
            let date_gte: String
            let type: [String]
            var date_lte: String?
        }

        let after: String?
        let filter: Filter
    }

    private struct MeetingVariables: Encodable {
        struct Filter: Encodable {
            let regions: [String]
            let startDate: String
        }

        let after: String?
        let filter: Filter
    }

    private struct MoversPayload: Decodable {
        struct Edges: Decodable {
            struct Edge: Decodable {
                let node: Mover
            }

            let edges: [Edge]
        }

        let gainers: Edges
        let losers: Edges
    }

    private struct IndexesPayload: Decodable {
        let marketIndexes: [MarketIndex]
    }

    private struct CalendarPayload: Decodable {
        let calendarEvents: Connection<MarketEvent>
    }

    private struct MeetingsPayload: Decodable {
        let agmInvitations: Connection<GeneralMeeting>
    }

    private struct ListingsPayload: Decodable {
        struct IPOs: Decodable {
            let upcoming: [StockListing]?
            let latest: [StockListing]?
        }

        let ipos: IPOs
    }
}
