import Foundation

struct Page<Item> {
    let items: [Item]
    let nextCursor: String?
}

nonisolated protocol Published {
    var publishers: [Report.Name]? { get }
}

extension Page where Item: Published {
    var onlyHCA: Page<Item> {
        let hcaItems = items.filter { item in
            item.publishers?.contains { $0.name == InderesAPI.publisher } == true
        }
        return Page(items: hcaItems, nextCursor: nextCursor)
    }
}

enum InderesAPI {
    static let publisher = "HC Andersen Capital"

    static func presentations(upcoming: Bool, after cursor: String?) async throws -> Page<Presentation> {
        let variables = PresentationVariables(
            upcoming: upcoming,
            order: .init(field: "liveTime", direction: upcoming ? "ASC" : "DESC"),
            after: cursor
        )
        let payload: VideosPayload = try await send(query: presentationsQuery, variables: variables)
        return payload.videos.page
    }

    static func morgenborsEpisodes(after cursor: String?) async throws -> Page<Presentation> {
        let payload: VideosPayload = try await send(query: morgenborsQuery, variables: CursorVariables(after: cursor))
        let page = payload.videos.page
        return Page(items: page.items.filter { $0.isLive != true }, nextCursor: page.nextCursor)
    }

    static func liveMorgenbors() async throws -> Presentation? {
        let payload: VideosPayload = try await send(query: morgenborsQuery, variables: CursorVariables(after: nil))
        return payload.videos.page.items.first { $0.isLive == true }
    }

    static func comments(after cursor: String?) async throws -> Page<Report> {
        let payload: FeedPayload<Report> = try await send(query: commentsQuery, variables: CursorVariables(after: cursor))
        return payload.feedContent.page.onlyHCA
    }

    static func reports(after cursor: String?) async throws -> Page<Report> {
        let payload: ReportsPayload = try await send(query: reportsQuery, variables: CursorVariables(after: cursor))
        return payload.companyReports.page
    }

    static func searchPresentations(_ term: String, after cursor: String?) async throws -> Page<Presentation> {
        let page: Page<Presentation> = try await search(term, types: ["WEBCAST"], fields: videoFields, after: cursor)
        return page.onlyHCA
    }

    static func searchReports(_ term: String, after cursor: String?) async throws -> Page<Report> {
        let page: Page<Report> = try await search(term, types: ["COMPANY_REPORT"], fields: reportFields, after: cursor)
        return page.onlyHCA
    }

    static func searchVideos(_ term: String, after cursor: String?) async throws -> Page<Presentation> {
        let page: Page<Presentation> = try await search(term, types: ["VIDEO"], fields: videoFields, after: cursor)
        let hca = page.onlyHCA
        return Page(items: hca.items.filter { $0.isLive != true }, nextCursor: hca.nextCursor)
    }

    static func searchComments(_ term: String, after cursor: String?) async throws -> Page<Report> {
        let page: Page<Report> = try await search(term, types: ["ANALYST_COMMENT"], fields: reportFields, after: cursor)
        return page.onlyHCA
    }

    static func content(id: String) async throws -> SearchHit? {
        if let sample = SampleEvents.presentation(id) {
            return .presentation(sample)
        }
        let query = """
            query($id: ID) {
              content(id: $id) { __typename \(videoFields) \(reportFields) }
            }
            """
        let payload: ContentPayload = try await send(query: query, variables: IDVariables(id: id))
        return payload.content
    }

    struct CompanySearch {
        var main: [CompanySummary] = []
        var other: [CompanySummary] = []

        var all: [CompanySummary] {
            main + other
        }
    }

    static func searchCompanies(_ term: String) async throws -> CompanySearch {
        let fields = "id name slug squareLogoUrl isCoveredBy regions defaultInstrument { symbol marketplace { name } }"
        let query = """
            query($term: String) {
              clients: companies(first: 5, filter: {searchQuery: $term, isCoveredBy: "HC Andersen Capital"}) { pageInfo { hasNextPage endCursor } edges { node { \(fields) } } }
              danish: companies(first: 8, filter: {searchQuery: $term, regions: [DENMARK]}) { pageInfo { hasNextPage endCursor } edges { node { \(fields) } } }
              other: companies(first: 20, filter: {searchQuery: $term}) { pageInfo { hasNextPage endCursor } edges { node { \(fields) } } }
            }
            """
        let payload: CompanySearchPayload = try await send(query: query, variables: TermVariables(term: term))
        let clients = payload.clients.edges.map(\.node)
        let danish = payload.danish.edges.map(\.node).filter { company in !clients.contains { $0.id == company.id } }
        let known = Set((clients + danish).map(\.id))
        let other = payload.other.edges.map(\.node).filter { company in
            !known.contains(company.id) && company.slug != nil && company.defaultInstrument != nil && company.regions?.contains("DENMARK") != true
        }
        return CompanySearch(main: Array((clients + danish).prefix(10)), other: Array(other.prefix(10)))
    }

    static func companyProfile(_ slug: String) async throws -> CompanyProfile? {
        if let sample = SampleCompany.profile(slug) {
            return sample
        }
        let query = """
            query($slug: String) {
              company(companySlug: $slug) {
                name description websiteUrl isCoveredBy followersCount
                sector { sectorname industry }
                marketData { marketCap numberOfShares }
                analysts { name slug }
                topOwners { source holders { name capitalPercent votingPowerPercent } }
                agmInvitations { agmDate isExtra locationCity locationVenue registrationEnd invitationLink }
                insiderTransactions { edges { node { id insider position type volume price date } } }
                defaultInstrument {
                  instrumentInsref isin symbol segment marketplace { name }
                  priceData { lastPrice livePrice diff1d diff1dPercentage tradeCurrency updatedAt yearHighPrice yearLowPrice dayHighPrice dayLowPrice dailyTurnover dailyVolume marketCap }
                  returns { day week month threeMonths sixMonths ytd year threeYears fiveYears tenYears }
                  fundamentalData { eps sales ebit dividend }
                  shortInterest
                  shortPositionJurisdiction
                  currentShortPositions { positionHolder netShortPercent positionDate }
                  calendarEvents(first: 12) { edges { node { date type period dividend paymentDate } } }
                  recentEarningsEvent { date type period marketReaction }
                }
              }
            }
            """
        let payload: CompanyPayload<CompanyProfile> = try await send(query: query, variables: SlugVariables(slug: slug))
        return payload.company
    }

    static func companyFinancials(_ slug: String) async throws -> [FinancialYear] {
        let query = """
            query($slug: String) {
              company(companySlug: $slug) {
                defaultInstrument {
                  nonERCompanyNumberSet(first: 10, includeQuarters: false) {
                    year quarter currency revenue ebitda ebitReported ebitPercent ptp netIncome epsReported dividend dividendYield
                    pe evEbit evEbitda evSales pb roe roi equityRatio gearingRatio marketCap enterpriseValue sharesTotal sharePrice
                  }
                }
              }
            }
            """
        let payload: CompanyPayload<FinancialsPayload> = try await send(query: query, variables: SlugVariables(slug: slug))
        let years = payload.company?.defaultInstrument?.nonERCompanyNumberSet ?? []
        return years.filter { $0.year != nil && $0.quarter == nil }.sorted { ($0.year ?? 0) < ($1.year ?? 0) }
    }

    static func indexHistory(_ symbol: String, weekly: Bool, from start: Date) async throws -> [MarketIndex.Point] {
        let day = start.formatted(.iso8601.year().month().day())
        let query = "{ marketIndexes { symbol priceHistory(scale: \(weekly ? "WEEK" : "DAY"), startDate: \"\(day)\") { data { date value } } } }"
        let payload: IndexHistoryPayload = try await send(query: query, variables: CursorVariables(after: nil))
        return payload.marketIndexes.first { $0.symbol == symbol }?.priceHistory?.data ?? []
    }

    static func priceHistory(_ slug: String) async throws -> [PricePoint] {
        let query = """
            query($slug: String) {
              company(companySlug: $slug) { defaultInstrument { marketHistoryData(scale: DAY) { price date } } }
            }
            """
        let payload: CompanyPayload<HistoryPayload> = try await send(query: query, variables: SlugVariables(slug: slug))
        return payload.company?.defaultInstrument?.marketHistoryData ?? []
    }

    static func companyComments(_ slug: String, after cursor: String?) async throws -> Page<Report> {
        let page: Page<Report> = try await companyContent(slug, types: ["ANALYST_COMMENT"], fields: reportFields, after: cursor)
        return page.onlyHCA
    }

    static func companyPresentations(_ slug: String, after cursor: String?) async throws -> Page<Presentation> {
        let page: Page<Presentation> = try await companyContent(slug, types: ["WEBCAST"], fields: videoFields, after: cursor)
        return page.onlyHCA
    }

    static func companyVideos(_ slug: String, after cursor: String?) async throws -> Page<Presentation> {
        let page: Page<Presentation> = try await companyContent(slug, types: ["VIDEO"], fields: videoFields, after: cursor)
        let hca = page.onlyHCA
        return Page(items: hca.items.filter { $0.isLive != true }, nextCursor: hca.nextCursor)
    }

    static func companyReports(_ slug: String, after cursor: String?) async throws -> Page<Report> {
        let page: Page<Report> = try await companyContent(slug, types: ["COMPANY_REPORT"], fields: reportFields, after: cursor)
        return page.onlyHCA
    }

    static func companyAnnouncements(_ slug: String, language: String, after cursor: String?) async throws -> Page<Announcement> {
        let fields = "... on Content { id title createdAt imgUrl lang htmlBody authors { name slug } publishers { name } } ... on StockExchangeRelease { reportUrl category guidanceDirection } ... on PressRelease { reportUrl }"
        let page: Page<Announcement> = try await companyContent(slug, types: ["STOCK_EXCHANGE_RELEASE", "PRESS_RELEASE"], fields: fields, after: cursor)
        let translated = Set(page.items.filter { $0.report.lang == language }.map(\.report.createdAt))
        return Page(items: page.items.filter { $0.report.lang == language || !translated.contains($0.report.createdAt) }, nextCursor: page.nextCursor)
    }

    private static func companyContent<Item: Decodable>(_ slug: String, types: [String], fields: String, after cursor: String?) async throws -> Page<Item> {
        let query = """
            query($slug: String, $after: String, $filter: ContentFeedFilter) {
              company(companySlug: $slug) {
                contentFeed(first: 20, after: $after, filter: $filter) {
                  pageInfo { hasNextPage endCursor }
                  edges { node { \(fields) } }
                }
              }
            }
            """
        let variables = CompanyContentVariables(slug: slug, after: cursor, filter: .init(types: types))
        let payload: CompanyPayload<CompanyFeed<Item>> = try await send(query: query, variables: variables)
        return payload.company?.contentFeed.page ?? Page(items: [], nextCursor: nil)
    }

    private static func search<Item: Decodable>(
        _ term: String,
        types: [String],
        tags: [String]? = nil,
        fields: String,
        after cursor: String?
    ) async throws -> Page<Item> {
        let variables = SearchVariables(
            after: cursor,
            filter: .init(searchQuery: term, types: types, regions: ["DENMARK"], tags: tags)
        )
        let query = """
            query($after: String, $filter: ContentFeedFilter) {
              feedContent(first: 20, after: $after, filter: $filter) {
                pageInfo { hasNextPage endCursor }
                edges { node { \(fields) } }
              }
            }
            """
        let payload: FeedPayload<Item> = try await send(query: query, variables: variables)
        return payload.feedContent.page
    }

    static let videoFields = "... on VideoInterface { id title imgUrl liveTime isLive videoEmbedUrl htmlBody pageUrl } ... on Content { publishers { name } companies { name slug squareLogoUrl } } ... on Webcast { transcript { speakers { speakerId } } }"

    static let reportFields = "... on Content { id title createdAt imgUrl htmlBody pageUrl authors { name slug imgUrl } publishers { name } companies { name slug squareLogoUrl } } ... on CompanyReport { reportUrl }"

    static func send<Variables: Encodable, Payload: Decodable>(query: String, variables: Variables) async throws -> Payload {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Request(query: query, variables: variables))

        let (data, _) = try await URLSession.shared.data(for: request)
        return try decoder.decode(Response<Payload>.self, from: data).data
    }

    private static let endpoint = URL(string: "https://www.inderes.dk/api/graphql")!

    private static let presentationsQuery = """
        query($upcoming: Boolean, $order: VideoOrder, $after: String) {
          videos(first: 20, after: $after, upcoming: $upcoming, order: $order, publishers: ["HC Andersen Capital"], types: [WEBCAST]) {
            pageInfo { hasNextPage endCursor }
            edges { node { ... on VideoInterface { id title imgUrl liveTime isLive videoEmbedUrl htmlBody pageUrl } ... on Content { companies { name slug squareLogoUrl } } ... on Webcast { transcript { speakers { speakerId } } } } }
          }
        }
        """

    private static let morgenborsQuery = """
        query($after: String) {
          videos(first: 20, after: $after, upcoming: false, order: {field: liveTime, direction: DESC}, tag: "TAG:73", publishers: ["HC Andersen Capital"]) {
            pageInfo { hasNextPage endCursor }
            edges { node { ... on VideoInterface { id title imgUrl liveTime isLive videoEmbedUrl htmlBody pageUrl } ... on Content { companies { name slug squareLogoUrl } } } }
          }
        }
        """

    private static let reportsQuery = """
        query($after: String) {
          companyReports(first: 20, after: $after, publishers: ["HC Andersen Capital"]) {
            pageInfo { hasNextPage endCursor }
            edges { node { id title createdAt imgUrl htmlBody pageUrl authors { name slug imgUrl } companies { name slug squareLogoUrl } ... on CompanyReport { reportUrl } } }
          }
        }
        """

    private static let commentsQuery = """
        query($after: String) {
          feedContent(first: 20, after: $after, filter: {types: [ANALYST_COMMENT], regions: [DENMARK]}) {
            pageInfo { hasNextPage endCursor }
            edges { node { ... on Content { id title createdAt imgUrl htmlBody pageUrl authors { name slug imgUrl } publishers { name } companies { name slug squareLogoUrl } } } }
          }
        }
        """

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let string = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string) {
                return date
            }
            return try Date.ISO8601FormatStyle().parse(string)
        }
        return decoder
    }()

    private struct Request<Variables: Encodable>: Encodable {
        let query: String
        let variables: Variables
    }

    private struct PresentationVariables: Encodable {
        struct Order: Encodable {
            let field: String
            let direction: String
        }

        let upcoming: Bool
        let order: Order
        let after: String?
    }

    private struct CursorVariables: Encodable {
        let after: String?
    }

    private struct SearchVariables: Encodable {
        struct Filter: Encodable {
            let searchQuery: String
            let types: [String]
            let regions: [String]
            let tags: [String]?
        }

        let after: String?
        let filter: Filter
    }

    private struct IDVariables: Encodable {
        let id: String
    }

    private struct ContentPayload: Decodable {
        let content: SearchHit?
    }

    private struct TermVariables: Encodable {
        let term: String
    }

    private struct SlugVariables: Encodable {
        let slug: String
    }

    private struct CompanyContentVariables: Encodable {
        struct Filter: Encodable {
            let types: [String]
        }

        let slug: String
        let after: String?
        let filter: Filter
    }

    private struct CompanySearchPayload: Decodable {
        let clients: Connection<CompanySummary>
        let danish: Connection<CompanySummary>
        let other: Connection<CompanySummary>
    }

    private struct CompanyPayload<Company: Decodable>: Decodable {
        let company: Company?
    }

    private struct CompanyFeed<Item: Decodable>: Decodable {
        let contentFeed: Connection<Item>
    }

    private struct FinancialsPayload: Decodable {
        struct Instrument: Decodable {
            let nonERCompanyNumberSet: [FinancialYear]?
        }

        let defaultInstrument: Instrument?
    }

    private struct IndexHistoryPayload: Decodable {
        struct Entry: Decodable {
            let symbol: String?
            let priceHistory: MarketIndex.History?
        }

        let marketIndexes: [Entry]
    }

    private struct HistoryPayload: Decodable {
        struct Instrument: Decodable {
            let marketHistoryData: [PricePoint]?
        }

        let defaultInstrument: Instrument?
    }

    private struct Response<Payload: Decodable>: Decodable {
        let data: Payload
    }

    private struct VideosPayload: Decodable {
        let videos: Connection<Presentation>
    }

    private struct FeedPayload<Item: Decodable>: Decodable {
        let feedContent: Connection<Item>
    }

    private struct ReportsPayload: Decodable {
        let companyReports: Connection<Report>
    }

    struct Connection<Item: Decodable>: Decodable {
        struct PageInfo: Decodable {
            let hasNextPage: Bool
            let endCursor: String?
        }

        struct Edge: Decodable {
            let node: Item
        }

        private struct LossyEdge: Decodable {
            let edge: Edge?
            let error: (any Error)?

            init(from decoder: any Decoder) throws {
                do {
                    edge = try Edge(from: decoder)
                    error = nil
                } catch {
                    edge = nil
                    self.error = error
                }
            }
        }

        private enum CodingKeys: String, CodingKey {
            case pageInfo, edges
        }

        let pageInfo: PageInfo?
        let edges: [Edge]

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            pageInfo = try container.decodeIfPresent(PageInfo.self, forKey: .pageInfo)
            let lossy = try container.decode([LossyEdge].self, forKey: .edges)
            edges = lossy.compactMap(\.edge)
            if edges.isEmpty, let error = lossy.first?.error {
                throw error
            }
        }

        var page: Page<Item> {
            Page(items: edges.map(\.node), nextCursor: pageInfo?.hasNextPage == true ? pageInfo?.endCursor : nil)
        }
    }
}
