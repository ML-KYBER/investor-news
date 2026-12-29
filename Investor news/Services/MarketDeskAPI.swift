import Foundation

struct ListedCompany: Decodable {
    struct Sector: Decodable {
        let sectorname: String?
        var industry: String? = nil
    }

    let id: String
    let name: String
    let slug: String?
    let squareLogoUrl: URL?
    let isCoveredBy: [String]?
    let followersCount: Int?
    let sector: Sector?

    var summary: CompanySummary {
        CompanySummary(id: id, name: name, slug: slug, squareLogoUrl: squareLogoUrl, isCoveredBy: isCoveredBy, defaultInstrument: nil)
    }
}

struct DanishStock: Identifiable, Decodable {
    struct PriceData: Decodable {
        let lastPrice: Double?
        let diff1dPercentage: Double?
        let diff1mPercentage: Double?
        let diff1yPercentage: Double?
        let marketCap: Double?
        let dailyTurnover: Double?
        let tradeCurrency: String?
    }

    struct Fundamentals: Decodable {
        let eps: Double?
        let sales: Double?
        let ebit: Double?
        let dividend: Double?
    }

    struct Marketplace: Decodable {
        let name: String?
    }

    let id: String
    let name: String
    let symbol: String?
    let segment: String?
    let marketplace: Marketplace?
    let priceData: PriceData?
    let fundamentalData: Fundamentals?
    let company: ListedCompany?

    var title: String {
        name.trimmingCharacters(in: .whitespaces)
    }

    var sector: String? {
        company?.sector?.sectorname
    }

    var dayChange: Double? {
        priceData?.diff1dPercentage ?? (priceData?.lastPrice == nil ? nil : 0)
    }

    var isFirstNorth: Bool {
        marketplace?.name?.localizedCaseInsensitiveContains("First North") == true
    }

    var currency: String {
        priceData?.tradeCurrency ?? "DKK"
    }

    var priceToEarnings: Double? {
        guard let price = priceData?.lastPrice, let eps = fundamentalData?.eps, eps > 0 else { return nil }
        return price / eps
    }

    var dividendYield: Double? {
        guard let price = priceData?.lastPrice, price > 0, let dividend = fundamentalData?.dividend, dividend > 0 else { return nil }
        return dividend / price * 100
    }

    var priceToSales: Double? {
        guard let marketCap = priceData?.marketCap, let sales = fundamentalData?.sales, sales > 0 else { return nil }
        return marketCap / sales
    }

    var ebitMargin: Double? {
        guard let ebit = fundamentalData?.ebit, let sales = fundamentalData?.sales, sales > 0 else { return nil }
        return ebit / sales * 100
    }
}

struct ShortedStock: Identifiable, Decodable {
    struct Position: Identifiable, Decodable {
        let positionHolder: String
        let netShortPercent: Double
        let positionDate: String?

        var id: String { positionHolder + (positionDate ?? "") }

        var day: Date? {
            positionDate.flatMap(CalendarEvent.day(from:))
        }
    }

    let id: String
    let name: String
    let isin: String?
    let shortInterest: Double?
    let currentShortPositions: [Position]?
    let company: ListedCompany?
    var shortPositionJurisdiction: String? = nil

    var title: String {
        name.trimmingCharacters(in: .whitespaces)
    }

    var isDanish: Bool {
        (shortPositionJurisdiction ?? "DENMARK") == "DENMARK"
    }

    var positions: [Position] {
        (currentShortPositions ?? []).sorted { $0.netShortPercent > $1.netShortPercent }
    }
}

struct ShortPoint: Identifiable, Decodable {
    let date: String
    let totalShortPercent: Double
    let holderCount: Int?

    var id: String { date }

    var day: Date? {
        CalendarEvent.day(from: date)
    }
}

struct Announcement: Identifiable, Decodable {
    let report: Report
    let category: String?
    let guidanceDirection: String?

    var id: String { report.id }

    var kind: AnnouncementKind? {
        AnnouncementKind(category: category, direction: guidanceDirection, title: report.title)
    }

    init(from decoder: any Decoder) throws {
        report = try Report(from: decoder)
        let container = try decoder.container(keyedBy: Keys.self)
        category = try container.decodeIfPresent(String.self, forKey: .category)
        guidanceDirection = try container.decodeIfPresent(String.self, forKey: .guidanceDirection)
    }

    private enum Keys: String, CodingKey {
        case category, guidanceDirection
    }
}

extension Announcement: Encodable {
    func encode(to encoder: any Encoder) throws {
        try report.encode(to: encoder)
        var container = encoder.container(keyedBy: Keys.self)
        try container.encodeIfPresent(category, forKey: .category)
        try container.encodeIfPresent(guidanceDirection, forKey: .guidanceDirection)
    }
}

enum AnnouncementKind: String, CaseIterable, Identifiable {
    case results, buyback, managers, shareholder, meeting, raised, lowered, guidance

    var id: String { rawValue }

    static let filters: [AnnouncementKind] = [.results, .buyback, .managers, .meeting]

    var category: String? {
        switch self {
        case .results: "RESULTS"
        case .buyback: "ACQUISITION_OF_OWN_SHARES"
        case .managers: "MANAGEMENT_TRANSACTIONS"
        case .meeting: "GENERAL_MEETING_INVITATION"
        case .shareholder: "FLAGGING_NOTIFICATIONS"
        case .raised, .lowered, .guidance: "CHANGES_OF_GUIDANCE"
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .results: "Results"
        case .buyback: "Buyback"
        case .managers: "Managers' transactions"
        case .shareholder: "Major shareholder"
        case .meeting: "General meeting"
        case .raised: "Raised guidance"
        case .lowered: "Lowered guidance"
        case .guidance: "Guidance"
        }
    }

    var symbol: String {
        switch self {
        case .results: "doc.text.magnifyingglass"
        case .buyback: "arrow.uturn.backward.circle"
        case .managers: "person.badge.key"
        case .shareholder: "person.3"
        case .meeting: "building.columns"
        case .raised: "arrow.up.right"
        case .lowered: "arrow.down.right"
        case .guidance: "scope"
        }
    }

    init?(category: String?, direction: String?, title: String) {
        let text = title.lowercased()
        let raisedWords = ["opjuster", "hæver forvent", "øger forvent", "løfter forvent", "raises", "raised", "upgrade", "increases its outlook", "increases outlook", "increases its guidance", "increases guidance"]
        let loweredWords = ["nedjuster", "sænker forvent", "nedsætter forvent", "reducerer forvent", "lowers", "lowered", "downgrade", "profit warning", "reduces its outlook", "reduces outlook", "reduces its guidance", "reduces guidance"]
        let guidanceWords = ["forventning", "guidance", "outlook"]
        switch category {
        case "RESULTS": self = .results
        case "ACQUISITION_OF_OWN_SHARES": self = .buyback
        case "MANAGEMENT_TRANSACTIONS": self = .managers
        case "FLAGGING_NOTIFICATIONS": self = .shareholder
        case "GENERAL_MEETING_INVITATION": self = .meeting
        case "CHANGES_OF_GUIDANCE":
            self = direction == "POSITIVE" ? .raised : direction == "NEGATIVE" ? .lowered : .guidance
        default:
            if raisedWords.contains(where: text.contains), guidanceWords.contains(where: text.contains) || text.contains("opjuster") {
                self = .raised
            } else if loweredWords.contains(where: text.contains), guidanceWords.contains(where: text.contains) || text.contains("nedjuster") || text.contains("profit warning") {
                self = .lowered
            } else if ["storaktionær", "major shareholder", "large shareholder", "flagning", "flagging"].contains(where: text.contains) {
                self = .shareholder
            } else if ["ledende medarbejder", "managers’ transaction", "managers' transaction", "manager's transaction", "executive’s transaction", "executive's transaction", "insider"].contains(where: text.contains) {
                self = .managers
            } else if ["tilbagekøb", "buy-back", "buyback", "share repurchase"].contains(where: text.contains) {
                self = .buyback
            } else if ["delårsrapport", "årsrapport", "kvartalsrapport", "halvårsrapport", "interim report", "annual report", "quarterly report", "half-year report", "half year report", "regnskabsmeddelelse", "financial results", "financial report", "nine months", "trading statement", "trading update", "periodemeddelelse", "kvartalsmeddelelse", "year-end report", "årsregnskab"].contains(where: text.contains) {
                self = .results
            } else if ["generalforsamling", "general meeting"].contains(where: text.contains) {
                self = .meeting
            } else {
                return nil
            }
        }
    }
}

extension InderesAPI {
    private static let listedCompanyFields = "company { id name slug squareLogoUrl isCoveredBy followersCount sector { sectorname industry } }"
    private static let stockFields = "id name symbol segment marketplace { name } priceData { lastPrice diff1dPercentage diff1mPercentage diff1yPercentage marketCap dailyTurnover tradeCurrency } fundamentalData { eps sales ebit dividend } \(listedCompanyFields)"

    static func danishStocks() async throws -> [DanishStock] {
        try await stocks(in: "DENMARK")
    }

    static func stocks(in region: String, segment: String? = nil) async throws -> [DanishStock] {
        let segmentFilter = segment.map { ", segment: " + $0.filter { $0.isLetter || $0 == "_" } } ?? ""
        let query = """
            {
              instruments(first: 1000, filter: {regions: [\(region.filter(\.isLetter))]\(segmentFilter)}) {
                edges { node { \(stockFields) } }
              }
            }
            """
        let payload: StocksPayload = try await send(query: query, variables: DeskNoVariables())
        return payload.instruments.edges.map(\.node).filter { $0.company != nil }
    }

    static func stocks(slugs: [String]) async throws -> [DanishStock] {
        guard !slugs.isEmpty else { return [] }
        let body = slugs.enumerated().map { index, slug in
            let clean = slug.filter { $0 != "\"" && $0 != "\\" }
            return "c\(index): company(companySlug: \"\(clean)\") { defaultInstrument { \(stockFields) } }"
        }.joined(separator: " ")
        let payload: [String: SlugStock?] = try await send(query: "{ \(body) }", variables: DeskNoVariables())
        return slugs.indices.compactMap { (payload["c\($0)"] ?? nil)?.defaultInstrument }.filter { $0.company != nil }
    }

    static func shortedStocks() async throws -> [ShortedStock] {
        let query = """
            {
              instruments(first: 100, filter: {regions: [DENMARK], hasShortPositions: true}, orderBy: {field: shortPercent, direction: DESC, ignoreNullSortValues: true}) {
                edges { node { id name isin shortInterest shortPositionJurisdiction currentShortPositions { positionHolder netShortPercent positionDate } \(listedCompanyFields) } }
              }
            }
            """
        let payload: ShortsPayload = try await send(query: query, variables: DeskNoVariables())
        return payload.instruments.edges.map(\.node).filter { ($0.shortInterest ?? 0) > 0 }
    }

    static func shortHistory(isin: String) async throws -> [ShortPoint] {
        let query = "query($isin: String) { instrument(isin: $isin) { shortInterestHistory { date totalShortPercent holderCount } } }"
        let payload: ShortHistoryPayload = try await send(query: query, variables: IsinVariables(isin: isin))
        return payload.instrument?.shortInterestHistory ?? []
    }

    static func announcements(_ kind: AnnouncementKind?, language: String, after cursor: String?) async throws -> Page<Announcement> {
        let query = """
            query($after: String, $filter: ContentFeedFilter) {
              feedContent(first: 30, after: $after, filter: $filter) {
                pageInfo { hasNextPage endCursor }
                edges { node { ... on Content { id title createdAt imgUrl lang htmlBody authors { name } publishers { name } companies { name slug squareLogoUrl } } ... on StockExchangeRelease { reportUrl category guidanceDirection } } }
              }
            }
            """
        let variables = AnnouncementVariables(after: cursor, filter: .init(types: ["STOCK_EXCHANGE_RELEASE"], regions: ["DENMARK"], sxrCategory: kind?.category))
        let payload: AnnouncementsPayload = try await send(query: query, variables: variables)
        let page = payload.feedContent.page
        let key = { (item: Announcement) in "\(item.report.companies?.first?.name ?? "")\n\(Int(item.report.createdAt.timeIntervalSince1970 / 60))" }
        let translated = Set(page.items.filter { $0.report.lang == language }.map(key))
        let items = page.items.filter { $0.report.lang == language || !translated.contains(key($0)) }
        return Page(items: items, nextCursor: page.nextCursor)
    }

    private struct DeskNoVariables: Encodable {}

    private struct IsinVariables: Encodable {
        let isin: String
    }

    private struct AnnouncementVariables: Encodable {
        struct Filter: Encodable {
            let types: [String]
            let regions: [String]
            let sxrCategory: String?
        }

        let after: String?
        let filter: Filter
    }

    private struct StocksPayload: Decodable {
        let instruments: Connection<DanishStock>
    }

    private struct SlugStock: Decodable {
        let defaultInstrument: DanishStock?
    }

    private struct ShortsPayload: Decodable {
        let instruments: Connection<ShortedStock>
    }

    private struct ShortHistoryPayload: Decodable {
        struct Instrument: Decodable {
            let shortInterestHistory: [ShortPoint]?
        }

        let instrument: Instrument?
    }

    private struct AnnouncementsPayload: Decodable {
        let feedContent: Connection<Announcement>
    }
}

enum IndexMembers {
    static let c25Day = "2026-12-21"
    static let c25: Set<String> = [
        "ALSYDB", "AMBU B", "CARL B", "COLO B", "DANSKE", "DEMANT", "DSV", "FLS", "GMAB", "GN", "ISS", "JYSK", "MAERSK A",
        "MAERSK B", "NKT", "NOVO B", "NSIS B", "ORSTED", "PNDORA", "RBREW", "ROCK B", "TRMD A", "TRYG", "VWS", "ZEAL",
    ]
}
