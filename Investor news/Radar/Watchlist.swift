import SwiftUI

@Observable
final class Watchlist {
    static let shared = Watchlist()
    static let storageKey = "radarCompanies"
    private static let importedKey = "radarFromInderes"
    private static let dismissedKey = "radarDismissedInderes"

    private(set) var companies: [Company]
    private(set) var fromInderes: Set<String>
    private var dismissed: Set<String>

    init() {
        companies = Self.stored()
        fromInderes = Set(UserDefaults.standard.stringArray(forKey: Self.importedKey) ?? [])
        dismissed = Set(UserDefaults.standard.stringArray(forKey: Self.dismissedKey) ?? [])
    }

    static func stored() -> [Company] {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return [] }
        return (try? JSONDecoder().decode([Company].self, from: data)) ?? []
    }

    var slugs: [String] {
        companies.compactMap(\.slug)
    }

    func contains(_ slug: String?) -> Bool {
        guard let slug else { return false }
        return companies.contains { $0.slug == slug }
    }

    func company(_ slug: String) -> Company? {
        companies.first { $0.slug == slug }
    }

    func toggle(_ company: Company) {
        guard let slug = company.slug else { return }
        if let index = companies.firstIndex(where: { $0.slug == slug }) {
            companies.remove(at: index)
            forget(slug)
            Holdings.shared.remove(slug)
        } else {
            companies.append(company)
            dismissed.remove(slug)
        }
        save()
    }

    func remove(atOffsets offsets: IndexSet) {
        for slug in offsets.compactMap({ companies[$0].slug }) {
            forget(slug)
            Holdings.shared.remove(slug)
        }
        companies.remove(atOffsets: offsets)
        save()
    }

    func sync(inderes following: [Company]) {
        let followed = Set(following.compactMap(\.slug))
        companies.removeAll { company in
            guard let slug = company.slug else { return false }
            return fromInderes.contains(slug) && !followed.contains(slug) && Holdings.shared.holding(slug) == nil
        }
        fromInderes.formIntersection(followed)
        dismissed.formIntersection(followed)
        for company in following {
            guard let slug = company.slug, !dismissed.contains(slug), !contains(slug) else { continue }
            companies.append(company)
            fromInderes.insert(slug)
        }
        save()
    }

    private func forget(_ slug: String) {
        if fromInderes.remove(slug) != nil {
            dismissed.insert(slug)
        }
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        companies.move(fromOffsets: source, toOffset: destination)
        save()
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(companies), forKey: Self.storageKey)
        UserDefaults.standard.set(Array(fromInderes), forKey: Self.importedKey)
        UserDefaults.standard.set(Array(dismissed), forKey: Self.dismissedKey)
        RadarShare.update()
    }
}

struct RadarCompany: Decodable {
    struct Instrument: Decodable {
        struct PriceData: Decodable {
            let lastPrice: Double?
            let livePrice: Double?
            let diff1dPercentage: Double?
            let tradeCurrency: String?
            let yearHighPrice: Double?
            let yearLowPrice: Double?
            let dayHighPrice: Double?
            let dayLowPrice: Double?
            let updatedAt: Date?
        }

        struct ShortHolder: Decodable {
            let positionHolder: String?
            let netShortPercent: Double?
            let positionDate: String?
        }

        let instrumentInsref: Int?
        let isin: String?
        let shortInterest: Double?
        let shortPositionJurisdiction: String?
        let currentShortPositions: [ShortHolder]?
        let priceData: PriceData?
    }

    let insiderTransactions: CompanyProfile.Insiders?
    let defaultInstrument: Instrument?
    let contentFeed: InderesAPI.Connection<Announcement>?

    var insiderTrades: [InsiderTrade] {
        (insiderTransactions?.edges ?? []).map(\.node)
    }

    func shortStock(_ company: Company) -> ShortedStock? {
        let positions = (defaultInstrument?.currentShortPositions ?? []).compactMap { holder -> ShortedStock.Position? in
            guard let name = holder.positionHolder, let percent = holder.netShortPercent else { return nil }
            return ShortedStock.Position(positionHolder: name, netShortPercent: percent, positionDate: holder.positionDate)
        }
        guard !positions.isEmpty, let slug = company.slug else { return nil }
        let listed = ListedCompany(id: slug, name: company.name, slug: slug, squareLogoUrl: company.squareLogoUrl, isCoveredBy: nil, followersCount: nil, sector: nil)
        return ShortedStock(id: defaultInstrument?.isin ?? slug, name: company.name, isin: defaultInstrument?.isin, shortInterest: defaultInstrument?.shortInterest, currentShortPositions: positions, company: listed, shortPositionJurisdiction: defaultInstrument?.shortPositionJurisdiction)
    }

    var announcements: [Announcement] {
        contentFeed?.edges.map(\.node) ?? []
    }
}

@Observable
final class RadarStore {
    static let shared = RadarStore()

    private(set) var details: [String: RadarCompany] = [:]
    private(set) var upcoming: [MarketEvent] = []
    private(set) var research: [Report] = []
    private(set) var webcasts: [Presentation] = []
    private(set) var loadedAt: Date?
    private(set) var detailsAt: Date?
    private(set) var contentAt: Date?
    private(set) var eventsAt: Date?
    private var loadedSlugs: [String] = []
    @ObservationIgnored private var pending: (slugs: [String], task: Task<Void, Never>)?

    func load(_ slugs: [String]) async {
        guard !slugs.isEmpty else {
            details = [:]
            self.upcoming = []
            research = []
            webcasts = []
            loadedSlugs = []
            loadedAt = .now
            detailsAt = nil
            contentAt = nil
            eventsAt = nil
            guard !Task.isCancelled else { return }
            await CalendarSync.shared.syncIfOn(radarLoaded: true)
            return
        }
        let today = Calendar.current.startOfDay(for: .now)
        let end = Calendar.current.date(byAdding: .day, value: 45, to: today) ?? today
        async let details = try? InderesAPI.radar(slugs)
        async let upcoming = try? InderesAPI.calendarEvents(from: today, through: end)
        async let research = try? InderesAPI.reports(after: nil)
        async let next = try? InderesAPI.presentations(upcoming: true, after: nil)
        async let recent = try? InderesAPI.presentations(upcoming: false, after: nil)
        if let value = await details {
            self.details = value
            detailsAt = .now
        }
        let reports = await research
        if let reports {
            self.research = reports.items
        }
        let (ahead, past) = await (next, recent)
        if ahead != nil || past != nil {
            webcasts = (ahead?.items ?? []) + (past?.items ?? [])
        }
        if reports != nil, ahead != nil, past != nil {
            contentAt = .now
        }
        var eventsLoaded = false
        if let value = await upcoming {
            self.upcoming = value
            eventsLoaded = true
            eventsAt = .now
        }
        loadedSlugs = slugs
        loadedAt = .now
        guard !Task.isCancelled else { return }
        await CalendarSync.shared.syncIfOn(radarLoaded: eventsLoaded)
    }

    func loadIfStale(_ slugs: [String]) async {
        if slugs == loadedSlugs, let loadedAt, loadedAt.timeIntervalSinceNow > -300 {
            return
        }
        if let pending, pending.slugs == slugs {
            await pending.task.value
            return
        }
        let task = Task {
            await load(slugs)
        }
        pending = (slugs, task)
        await task.value
        if pending?.task == task {
            pending = nil
        }
    }
}

extension InderesAPI {
    static func radar(_ slugs: [String], bodies: Bool = true) async throws -> [String: RadarCompany] {
        guard !slugs.isEmpty else { return [:] }
        let content = "... on Content { id title createdAt imgUrl lang \(bodies ? "htmlBody " : "")authors { name } publishers { name } } ... on StockExchangeRelease { reportUrl category guidanceDirection } ... on PressRelease { reportUrl }"
        let fields = "insiderTransactions { edges { node { id insider position type volume price date } } } defaultInstrument { instrumentInsref isin shortInterest shortPositionJurisdiction currentShortPositions { positionHolder netShortPercent positionDate } priceData { lastPrice livePrice diff1dPercentage tradeCurrency yearHighPrice yearLowPrice dayHighPrice dayLowPrice updatedAt } } contentFeed(first: 8, filter: $filter) { edges { node { \(content) } } }"
        let declarations = (["$filter: ContentFeedFilter"] + slugs.indices.map { "$s\($0): String" }).joined(separator: ", ")
        let body = slugs.indices.map { "c\($0): company(companySlug: $s\($0)) { \(fields) }" }.joined(separator: " ")
        let payload: [String: RadarCompany?] = try await send(query: "query(\(declarations)) { \(body) }", variables: RadarVariables(slugs: slugs))
        var result: [String: RadarCompany] = [:]
        for (index, slug) in slugs.enumerated() {
            if let company = payload["c\(index)"] ?? nil {
                result[slug] = company
            }
        }
        return result
    }
}

private struct RadarVariables: Encodable {
    struct Key: CodingKey {
        let stringValue: String

        init(_ value: String) {
            stringValue = value
        }

        init?(stringValue: String) {
            self.stringValue = stringValue
        }

        var intValue: Int? {
            nil
        }

        init?(intValue: Int) {
            nil
        }
    }

    struct Filter: Encodable {
        let types: [String]
    }

    let slugs: [String]

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        try container.encode(Filter(types: ["STOCK_EXCHANGE_RELEASE", "PRESS_RELEASE"]), forKey: Key("filter"))
        for (index, slug) in slugs.enumerated() {
            try container.encode(slug, forKey: Key("s\(index)"))
        }
    }
}

extension Array where Element == Announcement {
    func preferring(_ language: String) -> [Announcement] {
        let key = { (item: Announcement) in item.report.createdAt.timeIntervalSince1970 }
        let preferred = Set(filter { $0.report.lang == language }.map(key))
        var seen = Set<String>()
        return filter { ($0.report.lang == language || !preferred.contains(key($0))) && seen.insert($0.id).inserted }
    }
}

struct FollowButton: View {
    let company: Company
    @State private var watchlist = Watchlist.shared

    var body: some View {
        let isFollowing = watchlist.contains(company.slug)
        let title: LocalizedStringKey = isFollowing ? "Following" : "Follow"
        Button {
            withAnimation(.snappy) {
                watchlist.toggle(company)
            }
        } label: {
            Label(title, systemImage: isFollowing ? "checkmark" : "plus")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .foregroundStyle(isFollowing ? AnyShapeStyle(.tint) : AnyShapeStyle(.white))
                .background(isFollowing ? AnyShapeStyle(.tint.opacity(0.12)) : AnyShapeStyle(.tint), in: .capsule)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .fixedSize()
        .sensoryFeedback(.selection, trigger: isFollowing)
        .disabled(company.slug == nil)
    }
}
