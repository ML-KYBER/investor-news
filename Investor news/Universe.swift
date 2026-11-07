import SwiftUI

enum RadarProfile: String, CaseIterable, Identifiable {
    case investor, analyst, hca

    static let key = "radarProfile"

    var id: String { rawValue }

    static var current: RadarProfile {
        RadarProfile(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .investor
    }

    var title: LocalizedStringResource {
        switch self {
        case .investor: "Investor"
        case .analyst: "Analyst"
        case .hca: "HCA staff"
        }
    }

    var symbol: String {
        switch self {
        case .investor: "person.crop.circle"
        case .analyst: "chart.bar.doc.horizontal"
        case .hca: "building.2.crop.circle"
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .investor: "Your stocks first, in plain language: prices, reasons and what comes next."
        case .analyst: "Deeper: key figures, sector peers, short interest, transcripts and research summaries."
        case .hca: "HCA's clients on top of your stocks: who reports, who is in the media, who moved, and sign-ups for events."
        }
    }
}

nonisolated enum FactKind: String, Codable, CaseIterable, Sendable {
    case index, breadth, sector, move, turnover, announcement, mention, buzz, theme, hcaPost, hcaReport, webcast, morgenbors, insider, short, calendar, macro, quote, listing, figure

    var title: LocalizedStringResource {
        switch self {
        case .index: "Index"
        case .breadth: "Breadth"
        case .sector: "Sector"
        case .move: "Share price"
        case .turnover: "Turnover"
        case .announcement: "Company announcement"
        case .mention: "Media"
        case .buzz: "Media barometer"
        case .theme: "Theme"
        case .hcaPost: "HCA post"
        case .hcaReport: "HCA research"
        case .webcast: "HCA event"
        case .morgenbors: "Morgenbørs"
        case .insider: "Insider trade"
        case .short: "Short position"
        case .calendar: "Calendar"
        case .macro: "Macro"
        case .quote: "Rates and currencies"
        case .listing: "IPO"
        case .figure: "Key figures"
        }
    }

    var symbol: String {
        switch self {
        case .index: "chart.line.uptrend.xyaxis"
        case .breadth: "circle.lefthalf.filled"
        case .sector: "square.grid.2x2"
        case .move: "arrow.up.arrow.down"
        case .turnover: "arrow.left.arrow.right"
        case .announcement: "megaphone.fill"
        case .mention: "newspaper"
        case .buzz: "flame"
        case .theme: "tag"
        case .hcaPost: "text.bubble"
        case .hcaReport: "doc.text"
        case .webcast: "play.rectangle"
        case .morgenbors: "sunrise"
        case .insider: "person.badge.key"
        case .short: "chart.line.downtrend.xyaxis"
        case .calendar: "calendar"
        case .macro: "building.columns"
        case .quote: "percent"
        case .listing: "bell"
        case .figure: "number"
        }
    }
}

nonisolated enum FactRing: String, Codable, Sendable {
    case own, client, market
}

nonisolated struct FactMove: Codable, Hashable, Sendable {
    let text: String
    let value: Double
}

nonisolated struct FactRef: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let kind: FactKind
    let title: String
    let source: String
    let date: Date
    var url: URL?
    var contentID: String?
    var slug: String?
    var company: String?
}

nonisolated struct FactSnapshot: Sendable {
    let id: String
    let kind: FactKind
    let ring: FactRing
    let line: String
    let companies: [String]
    let names: [String]
    let date: Date
    let weight: Double
}

struct Fact: Identifiable {
    enum Payload {
        case headline(Headline)
        case report(Report)
        case announcement(Announcement)
        case presentation(Presentation)
        case company(Company)
        case event(MarketEvent)
        case headlines([Headline])
        case none
    }

    let ref: FactRef
    let line: String
    let companies: [String]
    let names: [String]
    let moves: [FactMove]
    let ring: FactRing
    let weight: Double
    let payload: Payload
    var detail: String?
    var detailSymbol: String?
    var value: String?
    var isTelling = false
    var isRoutine = false

    var id: String { ref.id }

    var styled: AttributedString {
        FactStyle.styled(line, names: names, moves: moves)
    }

    var snapshot: FactSnapshot {
        FactSnapshot(id: ref.id, kind: ref.kind, ring: ring, line: line, companies: companies, names: names, date: ref.date, weight: weight)
    }
}

enum FactStyle {
    static func styled(_ sentence: String, names: [String], moves: [FactMove]) -> AttributedString {
        var result = AttributedString(sentence)
        for name in names where name.count > 1 {
            var start = result.startIndex
            while start < result.endIndex, let range = result[start...].range(of: name) {
                result[range].inlinePresentationIntent = .stronglyEmphasized
                start = range.upperBound
            }
        }
        for move in moves where !move.text.isEmpty {
            var start = result.startIndex
            while start < result.endIndex, let range = result[start...].range(of: move.text) {
                result[range].foregroundColor = move.value >= 0 ? .green : .red
                result[range].inlinePresentationIntent = .stronglyEmphasized
                start = range.upperBound
            }
        }
        return result
    }
}

struct Localizer {
    let locale: Locale

    func callAsFunction(_ value: String.LocalizationValue) -> String {
        String(localized: LocalizedStringResource(value, locale: locale))
    }

    func resource(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }

    func lowered(_ text: String) -> String {
        guard let first = text.first, first.isUppercase, text.dropFirst().first?.isUppercase != true else { return text }
        return first.lowercased() + text.dropFirst()
    }

    func signed(_ percent: Double) -> String {
        MoveExplanation.signed(percent, locale: locale)
    }

    func percent(_ value: Double, digits: Int = 1) -> String {
        (value / 100).formatted(.percent.precision(.fractionLength(digits)).locale(locale))
    }

    func number(_ value: Double, digits: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
    }

    func money(_ value: Double, currency: String) -> String {
        CompanyFormat.compactMoney(value, currency: currency, locale: locale)
    }

    func day(_ date: Date) -> String {
        Browse.day(date, locale: locale)
    }

    func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute().locale(locale))
    }

    func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }
}

@Observable
final class Universe {
    static let shared = Universe()

    private(set) var facts: [Fact] = []
    private(set) var builtAt: Date?
    private(set) var loadedAt: Date?
    private(set) var loadedKey = ""
    private(set) var calendar: [MarketEvent] = []
    private(set) var signUps: [String: Int] = [:]
    private(set) var isLoading = false
    private(set) var profile = RadarProfile.current
    let reports = Feed(fetch: { cursor in try await InderesAPI.reports(after: cursor) })
    let morgenbors = Feed(fetch: { cursor in try await InderesAPI.morgenborsEpisodes(after: cursor) })
    private var index: [String: Fact] = [:]
    private var calendarAt: Date?
    private var signUpsAt: Date?

    func fact(_ id: String) -> Fact? {
        index[id]
    }

    func facts(for slug: String) -> [Fact] {
        facts.filter { $0.companies.contains(slug) }
    }

    func facts(in ring: FactRing) -> [Fact] {
        facts.filter { $0.ring == ring }
    }

    var sources: [String] {
        Array(Set(facts.map(\.ref.source))).sorted()
    }

    var snapshots: [FactSnapshot] {
        facts.map(\.snapshot)
    }

    func load(locale: Locale, profile: RadarProfile? = nil, force: Bool = false) async {
        let profile = profile ?? RadarProfile.current
        let language = locale.language.languageCode?.identifier ?? "da"
        let key = language + "\n" + profile.rawValue
        if !force, loadedKey == key, let loadedAt, loadedAt.timeIntervalSinceNow > -300 {
            if facts.isEmpty { rebuild(locale: locale, profile: profile) }
            return
        }
        while isLoading {
            try? await Task.sleep(for: .milliseconds(150))
            if !force, loadedKey == key, let loadedAt, loadedAt.timeIntervalSinceNow > -300 {
                return
            }
        }
        isLoading = true
        defer { isLoading = false }
        let desk = MarketDesk.shared
        let news = NewsStore.shared
        let radar = RadarStore.shared
        let watchlist = Watchlist.shared
        let reports = reports
        let morgenbors = morgenbors
        async let deskLoad: Void = { @MainActor in
            if !desk.hasLoaded {
                await desk.load(language: language)
            } else if force {
                await desk.refreshLive(language: language)
            }
        }()
        async let newsLoad: Void = { @MainActor in
            if force {
                await news.refresh(country: .denmark, hiddenSources: UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? "")
            } else {
                await news.refreshIfStale()
            }
        }()
        async let radarLoad: Void = { @MainActor in
            if force {
                await radar.load(watchlist.slugs)
            } else {
                await radar.loadIfStale(watchlist.slugs)
            }
        }()
        async let reportsLoad: Void = { @MainActor in
            if force || !reports.hasLoaded {
                await reports.reload()
            }
        }()
        async let morgenborsLoad: Void = { @MainActor in
            if force || !morgenbors.hasLoaded {
                await morgenbors.reload()
            }
        }()
        async let calendarLoad: Void = loadCalendar(force: force)
        _ = await (deskLoad, newsLoad, radarLoad, reportsLoad, morgenborsLoad, calendarLoad)
        if profile == .hca {
            await loadSignUps(desk.presentations, force: force)
        }
        rebuild(locale: locale, profile: profile)
        loadedAt = .now
        loadedKey = key
    }

    private func loadCalendar(force: Bool) async {
        if !force, let calendarAt, calendarAt.timeIntervalSinceNow > -600, !calendar.isEmpty {
            return
        }
        let today = Calendar.current.startOfDay(for: .now)
        let end = Calendar.current.date(byAdding: .day, value: 45, to: today) ?? today
        if let events = try? await InderesAPI.calendarEvents(from: today, through: end) {
            calendar = events
            calendarAt = .now
        }
    }

    private func loadSignUps(_ presentations: [Presentation], force: Bool) async {
        let account = VideosyncAccount.shared
        guard account.isLoggedIn else {
            signUps = [:]
            return
        }
        if !force, let signUpsAt, signUpsAt.timeIntervalSinceNow > -900 {
            return
        }
        let horizon = Date.now.addingTimeInterval(7 * 86_400)
        let upcoming = presentations.filter { $0.isLiveOrUpcoming && $0.liveTime < horizon && $0.videoEmbedUrl != nil }.prefix(6)
        var counts: [String: Int] = [:]
        await withTaskGroup(of: (String, Int)?.self) { group in
            for presentation in upcoming {
                group.addTask { @MainActor in
                    guard let url = presentation.videoEmbedUrl,
                          let event = try? await Videosync.event(from: url),
                          let token = try? await account.validToken(for: event.accountName),
                          let report = try? await VideosyncAdmin.registrations(eventID: event.id, token: token)
                    else { return nil }
                    return (presentation.id, report.registrants.count)
                }
            }
            for await result in group {
                if let (id, count) = result {
                    counts[id] = count
                }
            }
        }
        signUps = counts
        signUpsAt = .now
    }

    func rebuild(locale: Locale, profile: RadarProfile = RadarProfile.current, now: Date = .now) {
        self.profile = profile
        facts = builder(locale: locale, profile: profile, now: now).build()
        index = Dictionary(facts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        builtAt = now
    }

    func facts(for company: Company, locale: Locale) -> [Fact] {
        guard let slug = company.slug else { return [] }
        let existing = facts(for: slug)
        if existing.contains(where: { $0.ring != .market }) {
            return existing
        }
        let stock = MediaBarometer.stocks(MarketDesk.shared.stocks)[slug]
        let built = builder(locale: locale, profile: profile, now: .now).companyFacts(company, stock: stock, ring: .market)
        for fact in built where index[fact.id] == nil {
            index[fact.id] = fact
        }
        var seen = Set<String>()
        return (built + existing).filter { seen.insert($0.id).inserted }.sorted { $0.weight > $1.weight }
    }

    private func builder(locale: Locale, profile: RadarProfile, now: Date) -> UniverseBuilder {
        UniverseBuilder(
            locale: locale,
            now: now,
            profile: profile,
            desk: MarketDesk.shared,
            news: NewsStore.shared,
            radar: RadarStore.shared,
            watchlist: Watchlist.shared,
            calendar: calendar,
            reports: reports.items,
            morgenbors: morgenbors.items,
            signUps: signUps,
            themes: Themes.count(NewsStore.shared.danish, since: TradingDay.newsStart(now: now))
        )
    }
}

extension Announcement {
    var isTelling: Bool {
        kind.map { [.results, .raised, .lowered, .guidance].contains($0) } == true
    }

    var isRoutine: Bool {
        if let kind, [.buyback, .managers, .shareholder, .meeting].contains(kind) {
            return true
        }
        let title = report.title.lowercased()
        return ["invitation", "telekonference", "conference call", "finanskalender", "financial calendar", "webcast", "audiocast", "indkaldelse", "notice of", "transaktioner i uge", "aktietilbagekøb", "share buy-back", "share buyback", "ledende medarbejderes", "managers' transactions", "managers’ transactions"].contains { title.contains($0) }
    }
}

extension Report {
    var isRoundup: Bool {
        let title = title.lowercased()
        return title.hasPrefix("dagens aktienyheder") || title.hasPrefix("today's equity news") || title.hasPrefix("today’s equity news")
    }
}

struct UniverseBuilder {
    let locale: Locale
    let now: Date
    let profile: RadarProfile
    let desk: MarketDesk
    let news: NewsStore
    let radar: RadarStore
    let watchlist: Watchlist
    let calendar: [MarketEvent]
    let reports: [Report]
    let morgenbors: [Presentation]
    let signUps: [String: Int]
    let themes: [ThemeCount]

    private var L: Localizer { Localizer(locale: locale) }
    private var language: String { locale.language.languageCode?.identifier ?? "da" }
    private var today: Date { Calendar.current.startOfDay(for: now) }
    private var dayAgo: Date { now.addingTimeInterval(-86_400) }
    private var recent: Date { now.addingTimeInterval(-36 * 3600) }
    private var weekAgo: Date { now.addingTimeInterval(-7 * 86_400) }
    private var reasonStart: Date { TradingDay.reasonStart(now: now) }
    private static let inderes = "Inderes"
    private static let hca = "HC Andersen Capital"

    func build() -> [Fact] {
        let stocks = MediaBarometer.stocks(desk.stocks)
        var facts: [Fact] = []
        var covered = Set<String>()
        for company in watchlist.companies {
            guard let slug = company.slug, covered.insert(slug).inserted else { continue }
            facts += companyFacts(company, stock: stocks[slug], ring: .own)
        }
        if profile == .hca {
            for stock in desk.clients.sorted(by: { ($0.priceData?.marketCap ?? 0) > ($1.priceData?.marketCap ?? 0) }) {
                guard let summary = stock.company?.summary.company, let slug = summary.slug, covered.insert(slug).inserted else { continue }
                facts += companyFacts(summary, stock: stocks[slug], ring: .client)
            }
        }
        facts += marketFacts(stocks: stocks)
        facts += mediaFacts(stocks: stocks, covered: covered)
        facts += hcaFacts(covered: covered)
        facts += themeFacts()
        var seen = Set<String>()
        return facts.filter { seen.insert($0.id).inserted }.sorted { $0.weight > $1.weight }
    }

    private func make(id: String, kind: FactKind, title: String, line: String? = nil, source: String, date: Date, ring: FactRing, weight: Double, companies: [String] = [], names: [String] = [], moves: [FactMove] = [], url: URL? = nil, contentID: String? = nil, companyName: String? = nil, payload: Fact.Payload = .none, detail: String? = nil, detailSymbol: String? = nil, value: String? = nil, isTelling: Bool = false, isRoutine: Bool = false) -> Fact {
        let ref = FactRef(id: id, kind: kind, title: title, source: source, date: date, url: url, contentID: contentID, slug: companies.first, company: companyName)
        return Fact(ref: ref, line: line ?? title, companies: companies, names: names, moves: moves, ring: ring, weight: weight, payload: payload, detail: detail, detailSymbol: detailSymbol, value: value, isTelling: isTelling, isRoutine: isRoutine)
    }

    private func weight(_ base: Double, change: Double? = nil, date: Date? = nil, ring: FactRing, past: Bool = false) -> Double {
        var value = base
        if let change {
            value += min(abs(change) / 4, 1.5)
        }
        if let date {
            if Calendar.current.isDate(date, inSameDayAs: now) {
                value += 0.3
            } else if past {
                let age = now.timeIntervalSince(date)
                value += age < 36 * 3600 ? 0.1 : -min(0.6, 0.15 * age / 86_400)
            }
        }
        switch ring {
        case .own: value += 1
        case .client: value += 0.6
        case .market: break
        }
        return value
    }

    private func shownReason(_ reason: MoveExplanation.Reason?) -> MoveExplanation.Reason? {
        guard let reason, !reason.isQuiet else { return nil }
        return reason
    }

    private func reasonText(_ reason: MoveExplanation.Reason) -> String {
        L.lowered(L.resource(reason.text))
    }

    func companyFacts(_ company: Company, stock: DanishStock?, ring: FactRing) -> [Fact] {
        guard let slug = company.slug else { return [] }
        let name = company.name
        let detail = radar.details[slug]
        var facts: [Fact] = []

        let change = stock?.priceData?.diff1dPercentage ?? detail?.defaultInstrument?.priceData?.diff1dPercentage
        let explanation = MoveExplanation.make(slug: slug, change: change, sector: stock?.sector, announcements: detail?.announcements ?? [], desk: desk, news: news, language: language, now: now)
        let reason = shownReason(explanation.reason)
        if let change {
            let signed = L.signed(change)
            let closed = BriefingVariant.current(now: now).sinceClose
            let moveDate = closed ? TradingDay.lastClose(now: now) : now
            var line = closed ? L("\(name) \(signed) on the latest trading day") : L("\(name) \(signed) today")
            if let reason {
                line = closed ? L("\(name) \(signed) on the latest trading day (\(reasonText(reason)))") : L("\(name) \(signed) today (\(reasonText(reason)))")
            }
            var value: String?
            if let price = stock?.priceData?.lastPrice ?? detail?.defaultInstrument?.priceData?.lastPrice {
                value = CompanyFormat.price(price, locale: locale) + " " + (stock?.currency ?? detail?.defaultInstrument?.priceData?.tradeCurrency ?? "DKK")
                line += ", " + (value ?? "")
            }
            let telling: Bool
            switch reason {
            case .results?, .raised?, .lowered?, .guidance?: telling = true
            default: telling = false
            }
            facts.append(make(id: "move-\(slug)", kind: .move, title: line, source: Self.inderes, date: moveDate, ring: ring, weight: weight(0.4, change: change, date: moveDate, ring: ring), companies: [slug], names: [name], moves: [FactMove(text: signed, value: change)], companyName: name, payload: .company(company), detail: reason.map { L.resource($0.text) }, detailSymbol: reason?.symbol, value: value, isTelling: telling))
        }

        var seenAnnouncements = Set<String>()
        let announcements = ((detail?.announcements ?? []) + desk.announcements.filter { $0.report.companies?.contains { $0.slug == slug } == true })
            .preferring(language)
            .filter { $0.report.createdAt > weekAgo && seenAnnouncements.insert($0.id).inserted }
            .sorted { ($0.isRoutine ? 1 : 0, $1.report.createdAt) < ($1.isRoutine ? 1 : 0, $0.report.createdAt) }
        for announcement in announcements.prefix(3) {
            let kindTitle = announcement.kind.map { L.resource($0.title) } ?? L("Company announcement")
            let base = announcement.isRoutine ? 0.3 : announcement.isTelling ? 1.4 : 0.8
            let line = L("\(name), \(kindTitle) \(L.day(announcement.report.createdAt).lowercased()): \(announcement.report.title)")
            facts.append(make(id: "ann-\(announcement.id)", kind: .announcement, title: announcement.report.title, line: line, source: Self.inderes, date: announcement.report.createdAt, ring: ring, weight: weight(base, date: announcement.report.createdAt, ring: ring, past: true), companies: [slug], names: [name], url: announcement.report.reportUrl, contentID: announcement.id, companyName: name, payload: .announcement(announcement), isTelling: announcement.isTelling, isRoutine: announcement.isRoutine))
        }

        var stories = Set<Int>()
        let mentions = news.danish
            .filter { $0.date > weekAgo && $0.companies.contains(slug) }
            .sorted { $0.date > $1.date }
            .filter { headline in
                guard let story = headline.story else { return true }
                return stories.insert(story).inserted
            }
        for headline in mentions.prefix(3) {
            let outlets = max(headline.outlets.count, 1)
            var line = "\(headline.source), \(L.day(headline.date).lowercased()): \(headline.title)"
            if outlets > 1 {
                line += " " + L("(\(outlets) outlets)")
            }
            facts.append(make(id: "mention-\(slug)-\(headline.url.absoluteString)", kind: .mention, title: headline.title, line: line, source: headline.source, date: headline.date, ring: ring, weight: weight(0.3 + 0.1 * Double(outlets), date: headline.date, ring: ring, past: true), companies: [slug], names: [name], url: headline.url, companyName: name, payload: .headline(headline)))
        }

        for post in news.comments.items.filter({ $0.createdAt > weekAgo && !$0.isRoundup && $0.companies?.contains { $0.slug == slug } == true }).prefix(2) {
            facts.append(make(id: "post-\(post.id)", kind: .hcaPost, title: post.title, line: L("HCA wrote \(L.day(post.createdAt).lowercased()): \(post.title)"), source: Self.hca, date: post.createdAt, ring: ring, weight: weight(0.8, date: post.createdAt, ring: ring, past: true), companies: [slug], names: [name], contentID: post.id, companyName: name, payload: .report(post)))
        }
        for report in reports.filter({ $0.createdAt > now.addingTimeInterval(-30 * 86_400) && $0.companies?.contains { $0.slug == slug } == true }).prefix(1) {
            facts.append(make(id: "report-\(report.id)", kind: .hcaReport, title: report.title, line: L("HCA research \(L.shortDate(report.createdAt)): \(report.title)"), source: Self.hca, date: report.createdAt, ring: ring, weight: weight(0.7, date: report.createdAt, ring: ring, past: true), companies: [slug], names: [name], url: report.reportUrl, contentID: report.id, companyName: name, payload: .report(report)))
        }
        for presentation in desk.presentations.filter({ $0.companies?.contains { $0.slug == slug } == true && ($0.isLiveOrUpcoming ? $0.liveTime < now.addingTimeInterval(30 * 86_400) : $0.liveTime > weekAgo) }).prefix(1) {
            facts.append(webcastFact(presentation, ring: ring, companies: [slug], names: [name]))
        }

        var trades = Set<String>()
        let insiders = (detail?.insiderTrades ?? []).filter { trade in
            guard (trade.day ?? .distantPast) > now.addingTimeInterval(-14 * 86_400) else { return false }
            return trades.insert("\(trade.date ?? "")|\(trade.volume ?? 0)|\(trade.price ?? 0)").inserted
        }
        for trade in insiders.prefix(2) {
            let who = trade.role.map { L.resource($0) } ?? trade.insider ?? L("Insider")
            let volume = L.number(trade.volume ?? 0)
            var line = L("\(name), insider trade \(L.shortDate(trade.day ?? now)): \(who) \(L.lowered(L.resource(trade.kind))) \(volume) shares")
            if let value = trade.value {
                line += " (" + L.money(value, currency: stock?.currency ?? "DKK") + ")"
            }
            facts.append(make(id: "insider-\(trade.id)", kind: .insider, title: line, source: Self.inderes, date: trade.day ?? now, ring: ring, weight: weight(0.7, date: trade.day, ring: ring, past: true), companies: [slug], names: [name], companyName: name, payload: .company(company)))
        }

        if let shorted = desk.shorts.first(where: { $0.company?.slug == slug }) {
            for position in shorted.positions.filter({ ($0.day ?? .distantPast) > now.addingTimeInterval(-14 * 86_400) }).prefix(2) {
                let percent = L.percent(position.netShortPercent, digits: 2)
                let line = L("\(name), short position \(L.shortDate(position.day ?? now)): \(position.positionHolder) holds \(percent)")
                facts.append(make(id: "short-\(slug)-\(position.id)", kind: .short, title: line, source: "Finanstilsynet", date: position.day ?? now, ring: ring, weight: weight(0.6, date: position.day, ring: ring, past: true), companies: [slug], names: [name], companyName: name, payload: .company(company)))
            }
            if let interest = shorted.shortInterest, profile == .analyst || interest >= 2 {
                let line = L("\(name): \(L.percent(interest, digits: 2)) of the shares are sold short by \(shorted.positions.count) holders")
                facts.append(make(id: "shortlevel-\(slug)", kind: .short, title: line, source: "Finanstilsynet", date: now, ring: ring, weight: weight(0.4, ring: ring), companies: [slug], names: [name], companyName: name, payload: .company(company)))
            }
        }

        var days = Set<String>()
        let events = calendar
            .filter { $0.company?.slug == slug && ($0.event.day ?? .distantPast) >= today }
            .sorted { ($0.event.day ?? .distantFuture) < ($1.event.day ?? .distantFuture) }
            .filter { days.insert($0.date + ($0.type ?? "")).inserted }
        for event in events.prefix(2) {
            guard let day = event.event.day else { continue }
            let distance = Calendar.current.dateComponents([.day], from: today, to: day).day ?? 0
            var line = L("\(name): \(event.event.title(locale: locale)) \(L.day(day).lowercased())")
            if let dividend = event.dividend {
                line += " (" + CompanyFormat.money(dividend, currency: event.instrument?.priceData?.tradeCurrency ?? "DKK", locale: locale) + ")"
            }
            facts.append(make(id: "cal-\(slug)-\(event.date)-\(event.type ?? "")", kind: .calendar, title: line, source: Self.inderes, date: day, ring: ring, weight: weight(distance == 0 ? 0.9 : max(0.2, 0.6 - Double(distance) * 0.05), date: day, ring: ring), companies: [slug], names: [name], companyName: name, payload: .event(event)))
        }

        if profile == .analyst, let stock {
            var parts: [String] = []
            if let pe = stock.priceToEarnings {
                parts.append("P/E " + CompanyFormat.ratio(pe, locale: locale))
            } else if stock.fundamentalData?.eps != nil {
                parts.append(L("loss-making"))
            }
            if let yield = stock.dividendYield {
                parts.append(L("dividend yield \(L.percent(yield))"))
            }
            if let margin = stock.ebitMargin {
                parts.append(L("EBIT margin \(L.percent(margin))"))
            }
            if let cap = stock.priceData?.marketCap {
                parts.append(L("market value \(L.money(cap, currency: stock.currency))"))
            }
            if let month = stock.priceData?.diff1mPercentage {
                parts.append(L("1 month \(L.signed(month))"))
            }
            if let year = stock.priceData?.diff1yPercentage {
                parts.append(L("1 year \(L.signed(year))"))
            }
            if !parts.isEmpty {
                let line = "\(name): " + parts.joined(separator: ", ")
                facts.append(make(id: "figure-\(slug)", kind: .figure, title: line, source: Self.inderes, date: now, ring: ring, weight: weight(0.3, ring: ring), companies: [slug], names: [name], companyName: name, payload: .company(company)))
            }
            if let sector = stock.sector, let summary = SectorSummary.make(from: desk.stocks).first(where: { $0.name == sector }) {
                let line = L("\(name) is in \(L(String.LocalizationValue(sector))), which is \(L.signed(summary.change)) today")
                facts.append(make(id: "sector-\(slug)", kind: .sector, title: line, source: Self.inderes, date: now, ring: ring, weight: weight(0.25, change: summary.change, ring: ring), companies: [slug], names: [name], moves: [FactMove(text: L.signed(summary.change), value: summary.change)], companyName: name, payload: .company(company)))
            }
        }
        return facts
    }

    private func webcastFact(_ presentation: Presentation, ring: FactRing, companies: [String], names: [String]) -> Fact {
        let when = presentation.isLive == true ? L("live now") : L.day(presentation.liveTime).lowercased() + " " + L.time(presentation.liveTime)
        var line = presentation.liveTime > now || presentation.isLive == true
            ? L("HCA event \(when): \(presentation.title)")
            : L("HCA event held \(L.day(presentation.liveTime).lowercased()): \(presentation.title)")
        if let count = signUps[presentation.id] {
            line += " " + L("(\(count) signed up)")
        }
        if SignUps.shared.isUpcoming(presentation) {
            line += " " + L("(you are signed up)")
        }
        let base = presentation.isLive == true ? 1.5 : 0.7
        return make(id: "webcast-\(presentation.id)", kind: .webcast, title: presentation.title, line: line, source: Self.hca, date: presentation.liveTime, ring: ring, weight: weight(base, date: presentation.liveTime, ring: ring), companies: companies, names: names, url: presentation.shareURL, contentID: presentation.id, companyName: names.first, payload: .presentation(presentation))
    }

    private func marketFacts(stocks: [String: DanishStock]) -> [Fact] {
        var facts: [Fact] = []
        let ring = FactRing.market

        if let index = desk.indexes.first(where: { $0.symbol == "OMXC25" }), let change = index.priceData?.diff1dprc {
            var line = L("C25 \(L.signed(change)) on the latest trading day")
            var moves = [FactMove(text: L.signed(change), value: change)]
            if let ytd = index.returns?.ytd {
                line += ", " + L("\(L.signed(ytd)) this year")
                moves.append(FactMove(text: L.signed(ytd), value: ytd))
            }
            facts.append(make(id: "index-c25", kind: .index, title: line, source: Self.inderes, date: now, ring: ring, weight: weight(1.3, change: change, date: now, ring: ring), names: ["C25"], moves: moves))
        }
        if profile == .analyst {
            let others = desk.indexes.filter { ["OMXS30", "OMXH25", "OMXO20PI"].contains($0.symbol ?? "") }.compactMap { index -> (String, Double)? in
                guard let change = index.priceData?.diff1dprc else { return nil }
                return (index.shortName, change)
            }
            if !others.isEmpty {
                let line = L("Nordic indices:") + " " + others.map { "\($0.0) \(L.signed($0.1))" }.joined(separator: ", ")
                facts.append(make(id: "index-nordic", kind: .index, title: line, source: Self.inderes, date: now, ring: ring, weight: weight(0.4, ring: ring), names: others.map(\.0), moves: others.map { FactMove(text: L.signed($0.1), value: $0.1) }))
            }
        }

        let changes = desk.stocks.compactMap { $0.priceData?.diff1dPercentage }
        if !changes.isEmpty {
            let up = changes.filter { $0 > 0 }.count
            let down = changes.filter { $0 < 0 }.count
            let total = changes.count
            let line: String
            if Double(up) >= Double(total) * 0.6 {
                line = L("Broad rally: \(up) of \(total) Danish stocks up")
            } else if Double(down) >= Double(total) * 0.6 {
                line = L("Broad sell-off: \(down) of \(total) Danish stocks down")
            } else {
                line = L("Mixed market: \(up) stocks up and \(down) down")
            }
            facts.append(make(id: "breadth", kind: .breadth, title: line, source: Self.inderes, date: now, ring: ring, weight: weight(0.8, ring: ring)))
        }

        let sectors = SectorSummary.make(from: desk.stocks).filter { $0.count >= 3 }
        if let strongest = sectors.max(by: { $0.change < $1.change }), let weakest = sectors.min(by: { $0.change < $1.change }), strongest.name != weakest.name {
            let strong = L(String.LocalizationValue(strongest.name))
            let weak = L(String.LocalizationValue(weakest.name))
            let line = L("Strongest sector is \(strong) at \(L.signed(strongest.change)), weakest \(weak) at \(L.signed(weakest.change))")
            facts.append(make(id: "sectors", kind: .sector, title: line, source: Self.inderes, date: now, ring: ring, weight: weight(0.6, change: max(abs(strongest.change), abs(weakest.change)), ring: ring), names: [strong, weak], moves: [FactMove(text: L.signed(strongest.change), value: strongest.change), FactMove(text: L.signed(weakest.change), value: weakest.change)]))
        }
        if profile == .analyst {
            for sector in sectors where abs(sector.change) >= 0.5 {
                let title = L(String.LocalizationValue(sector.name))
                let line = L("\(title) \(L.signed(sector.change)) today (\(sector.count) stocks)")
                facts.append(make(id: "sector-\(sector.name)", kind: .sector, title: line, source: Self.inderes, date: now, ring: ring, weight: weight(0.2, change: sector.change, ring: ring), names: [title], moves: [FactMove(text: L.signed(sector.change), value: sector.change)]))
            }
        }

        let liquid = desk.stocks.filter { ($0.priceData?.dailyTurnover ?? 0) >= 1_000_000 && $0.priceData?.diff1dPercentage != nil }
        var moverSlugs = Set<String>()
        func mover(_ stock: DanishStock, id: String, base: Double) -> Fact? {
            guard let change = stock.priceData?.diff1dPercentage, let company = stock.company, let slug = company.slug, moverSlugs.insert(slug).inserted else { return nil }
            let signed = L.signed(change)
            var line = "\(stock.title) \(signed)"
            let reason = shownReason(MoveExplanation.reason(for: stock, desk: desk, news: news, language: language))
            if let reason {
                line += " (\(reasonText(reason)))"
            }
            let value = stock.priceData?.lastPrice.map { CompanyFormat.price($0, locale: locale) + " " + stock.currency }
            return make(id: id, kind: .move, title: line, source: Self.inderes, date: now, ring: ring, weight: weight(base, change: change, ring: ring), companies: [slug], names: [stock.title], moves: [FactMove(text: signed, value: change)], companyName: stock.title, payload: .company(company.summary.company), detail: reason.map { L.resource($0.text) }, detailSymbol: reason?.symbol, value: value)
        }
        let gainers = liquid.sorted { ($0.priceData?.diff1dPercentage ?? 0) > ($1.priceData?.diff1dPercentage ?? 0) }.prefix(4)
        let losers = liquid.sorted { ($0.priceData?.diff1dPercentage ?? 0) < ($1.priceData?.diff1dPercentage ?? 0) }.prefix(4)
        for stock in gainers where (stock.priceData?.diff1dPercentage ?? 0) > 0 {
            if let fact = mover(stock, id: "gain-\(stock.id)", base: 0.4) { facts.append(fact) }
        }
        for stock in losers where (stock.priceData?.diff1dPercentage ?? 0) < 0 {
            if let fact = mover(stock, id: "loss-\(stock.id)", base: 0.4) { facts.append(fact) }
        }

        let traded = desk.stocks.filter { ($0.priceData?.dailyTurnover ?? 0) > 0 }.sorted { ($0.priceData?.dailyTurnover ?? 0) > ($1.priceData?.dailyTurnover ?? 0) }.prefix(3)
        if !traded.isEmpty {
            let line = L("Most traded:") + " " + traded.map { "\($0.title) (\(L.money($0.priceData?.dailyTurnover ?? 0, currency: $0.currency)))" }.joined(separator: ", ")
            facts.append(make(id: "turnover", kind: .turnover, title: line, source: Self.inderes, date: now, ring: ring, weight: weight(0.3, ring: ring), names: traded.map(\.title)))
        }

        let marketAnnouncements = desk.announcements.filter { $0.report.createdAt > TradingDay.recentStart(now: now) && $0.isTelling }.prefix(6)
        for announcement in marketAnnouncements {
            guard let company = announcement.report.companies?.first else { continue }
            let kindTitle = announcement.kind.map { L.resource($0.title) } ?? L("Company announcement")
            let line = L("\(company.name), \(kindTitle) \(L.day(announcement.report.createdAt).lowercased()): \(announcement.report.title)")
            facts.append(make(id: "ann-\(announcement.id)", kind: .announcement, title: announcement.report.title, line: line, source: Self.inderes, date: announcement.report.createdAt, ring: ring, weight: weight(0.9, date: announcement.report.createdAt, ring: ring, past: true), companies: company.slug.map { [$0] } ?? [], names: [company.name], url: announcement.report.reportUrl, contentID: announcement.id, companyName: company.name, payload: .announcement(announcement), isTelling: true))
        }

        let recentShorts = desk.shorts.flatMap { shorted in
            shorted.positions.compactMap { position -> (ShortedStock, ShortedStock.Position, Date)? in
                guard let day = position.day, day > now.addingTimeInterval(-2 * 86_400) else { return nil }
                return (shorted, position, day)
            }
        }
        .sorted { $0.1.netShortPercent > $1.1.netShortPercent }
        .prefix(4)
        for (shorted, position, day) in recentShorts {
            let line = L("New short position in \(shorted.title): \(position.positionHolder) holds \(L.percent(position.netShortPercent, digits: 2)) (\(L.shortDate(day)))")
            facts.append(make(id: "short-\(shorted.id)-\(position.id)", kind: .short, title: line, source: "Finanstilsynet", date: day, ring: ring, weight: weight(0.5, date: day, ring: ring, past: true), companies: shorted.company?.slug.map { [$0] } ?? [], names: [shorted.title], companyName: shorted.title, payload: shorted.company.map { .company($0.summary.company) } ?? .none))
        }
        if profile == .analyst {
            let largest = desk.shorts.sorted { ($0.shortInterest ?? 0) > ($1.shortInterest ?? 0) }.prefix(3)
            if !largest.isEmpty {
                let line = L("Most shorted:") + " " + largest.map { "\($0.title) \(L.percent($0.shortInterest ?? 0, digits: 1))" }.joined(separator: ", ")
                facts.append(make(id: "shorts-top", kind: .short, title: line, source: "Finanstilsynet", date: now, ring: ring, weight: weight(0.35, ring: ring), names: largest.map(\.title)))
            }
        }

        let wanted = ["USDDKK", "EURUSD", "BRENT", "BTC", "US10Y", "EU10Y", "DKPOLICY"]
        for quote in desk.quotes where wanted.contains(quote.id) {
            let name = quote.localizedName.map { L.resource($0) } ?? quote.name
            let line: String
            var moves: [FactMove] = []
            switch quote.kind {
            case .rate:
                var text = "\(name) \(L.number(quote.value, digits: 2)) %"
                if let change = quote.change {
                    let points = change.formatted(.number.sign(strategy: .always()).precision(.fractionLength(0)).locale(locale))
                    text += " (\(points) bp)"
                    moves.append(FactMove(text: "\(points) bp", value: change))
                }
                line = text
            case .currency:
                var text = "\(name) \(L.number(quote.value, digits: quote.value < 10 ? 3 : 2))"
                if let change = quote.change {
                    text += " (\(L.signed(change)))"
                    moves.append(FactMove(text: L.signed(change), value: change))
                }
                line = text
            case .price(let unit):
                var text = "\(name) \(L.number(quote.value, digits: quote.value > 1000 ? 0 : 1)) \(unit)"
                if let change = quote.change {
                    text += " (\(L.signed(change)))"
                    moves.append(FactMove(text: L.signed(change), value: change))
                }
                line = text
            }
            facts.append(make(id: "quote-\(quote.id)", kind: .quote, title: line, source: quote.source, date: quote.date ?? now, ring: ring, weight: weight(0.2, change: quote.change.map { quote.kind.isRate ? $0 / 8 : $0 }, ring: ring), names: [name], moves: moves))
        }

        for event in desk.macro.filter({ $0.date >= today && $0.date < today.addingTimeInterval(4 * 86_400) && ($0.isKey || !$0.isStatistics) }).prefix(5) {
            let title: String
            switch event.kind {
            case .ecb: title = L("ECB rate decision")
            case .fed: title = L("Fed rate decision")
            case .statistics(let name): title = L("Statistics Denmark: \(name)") + (event.period.map { " (\($0))" } ?? "")
            }
            let line = "\(title) " + L.day(event.date).lowercased() + " " + L.time(event.date)
            facts.append(make(id: "macro-\(event.id)", kind: .macro, title: line, source: event.source, date: event.date, ring: ring, weight: weight(event.isStatistics ? 0.4 : 0.9, date: event.date, ring: ring)))
        }

        let reportsToday = desk.dayEvents.clientsFirst.filter { $0.company != nil && EventGroup(type: $0.type) == .reports }.prefix(8)
        for event in reportsToday {
            guard let company = event.company else { continue }
            let line = L("\(company.name) reports today: \(event.event.title(locale: locale))")
            let slug = company.slug
            facts.append(make(id: "cal-\(slug ?? company.id)-\(event.date)-\(event.type ?? "")", kind: .calendar, title: line, source: Self.inderes, date: event.event.day ?? now, ring: ring, weight: weight(company.isClient ? 0.9 : 0.6, date: now, ring: ring), companies: slug.map { [$0] } ?? [], names: [company.name], companyName: company.name, payload: .event(event)))
        }
        let horizon = today.addingTimeInterval(8 * 86_400)
        let ahead = calendar.filter { event in
            guard let day = event.event.day, day > today, day < horizon, EventGroup(type: event.type) == .reports, let company = event.company else { return false }
            let cap = company.slug.flatMap { stocks[$0]?.priceData?.marketCap } ?? 0
            return company.isClient || cap >= 10_000_000_000
        }
        .sorted { ($0.event.day ?? now) < ($1.event.day ?? now) }
        .prefix(8)
        for event in ahead {
            guard let company = event.company, let day = event.event.day else { continue }
            let line = L("\(company.name) reports \(L.day(day).lowercased()): \(event.event.title(locale: locale))")
            facts.append(make(id: "cal-\(company.slug ?? company.id)-\(event.date)-\(event.type ?? "")", kind: .calendar, title: line, source: Self.inderes, date: day, ring: ring, weight: weight(company.isClient ? 0.5 : 0.3, ring: ring), companies: company.slug.map { [$0] } ?? [], names: [company.name], companyName: company.name, payload: .event(event)))
        }

        for listing in desk.listings.prefix(2) {
            guard let company = listing.company, let day = listing.tradingStartDate.flatMap({ CalendarEvent.day(from: $0) }), day >= today else { continue }
            let line = L("IPO: \(company.name) starts trading \(L.day(day).lowercased())") + (listing.market.map { " (\($0))" } ?? "")
            facts.append(make(id: "ipo-\(listing.id)", kind: .listing, title: line, source: Self.inderes, date: day, ring: ring, weight: weight(0.5, date: day, ring: ring), names: [company.name], companyName: company.name))
        }
        return facts
    }

    private func mediaFacts(stocks: [String: DanishStock], covered: Set<String>) -> [Fact] {
        var facts: [Fact] = []
        let ring = FactRing.market
        let hidden = UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? ""
        let start = TradingDay.newsStart(now: now)
        let items = news.items(for: .denmark).filter { $0.date > start }
        let general = NewsItem.visible(items, hiddenSources: hidden, hiddenTopics: "")
        let stock = NewsItem.visible(items, hiddenSources: hidden, hiddenTopics: "", stocksOnly: true).filter { !$0.isHCA }
        var seen = Set<String>()
        let top = (NewsItem.topStories(stock, count: 6) + NewsItem.topStories(general, count: 4)).filter { seen.insert($0.id).inserted }
        for (position, item) in top.enumerated() {
            guard case .external(let headline) = item, headline.date > start else { continue }
            let companies = headline.companies.filter { stocks[$0] != nil }
            guard !companies.contains(where: covered.contains) else { continue }
            let outlets = max(headline.outlets.count, 1)
            var line = "\(headline.source): \(headline.title)"
            if outlets > 1 {
                line += " " + L("(\(outlets) outlets)")
            }
            let names = companies.compactMap { stocks[$0]?.title }
            facts.append(make(id: "story-\(headline.url.absoluteString)", kind: .mention, title: headline.title, line: line, source: headline.source, date: headline.date, ring: ring, weight: weight(0.5 + 0.1 * Double(outlets) - Double(position) * 0.03 + (headline.isStock ? 0.2 : 0), date: headline.date, ring: ring), companies: companies, names: names, url: headline.url, companyName: names.first, payload: .headline(headline)))
        }

        for buzz in MediaBarometer.buzz(news.danish, now: now).filter({ $0.recent.count >= 2 && stocks[$0.slug] != nil }).prefix(5) {
            guard let stock = stocks[buzz.slug] else { continue }
            var line = L("\(stock.title) is mentioned in \(buzz.recent.count) articles from \(buzz.outlets) outlets in the last 24 hours")
            if buzz.isUnusual {
                line += " " + L("(unusually much)")
            }
            if let change = stock.priceData?.diff1dPercentage {
                line += ", " + L("the share is \(L.signed(change))")
            }
            let buzzRing = ringFor([buzz.slug], covered: covered)
            facts.append(make(id: "buzz-\(buzz.slug)", kind: .buzz, title: line, source: L("Media barometer"), date: now, ring: buzzRing, weight: weight(0.6 + (buzz.isUnusual ? 0.5 : 0), ring: buzzRing), companies: [buzz.slug], names: [stock.title], moves: stock.priceData?.diff1dPercentage.map { [FactMove(text: L.signed($0), value: $0)] } ?? [], companyName: stock.title, payload: stock.company.map { .company($0.summary.company) } ?? .none))
        }
        return facts
    }

    private func ringFor(_ companies: [String], covered: Set<String>) -> FactRing {
        if companies.contains(where: { watchlist.contains($0) }) {
            return .own
        }
        return companies.contains(where: covered.contains) ? .client : .market
    }

    private func hcaFacts(covered: Set<String>) -> [Fact] {
        var facts: [Fact] = []
        let ring = FactRing.market
        for post in news.comments.items.filter({ $0.createdAt > recent }).prefix(6) {
            let companies = post.isRoundup ? [] : post.companies?.compactMap(\.slug) ?? []
            guard !companies.contains(where: covered.contains) else { continue }
            let name = post.isRoundup ? nil : post.company?.name ?? post.companies?.first?.name
            let line = L("HCA wrote \(L.day(post.createdAt).lowercased()): \(post.title)") + (name.map { " (\($0))" } ?? "")
            facts.append(make(id: "post-\(post.id)", kind: .hcaPost, title: post.title, line: line, source: Self.hca, date: post.createdAt, ring: ring, weight: weight(post.isRoundup ? 0.9 : 0.6, date: post.createdAt, ring: ring, past: true), companies: companies, names: name.map { [$0] } ?? [], contentID: post.id, companyName: name, payload: .report(post)))
        }
        for report in reports.filter({ $0.createdAt > now.addingTimeInterval(-3 * 86_400) }).prefix(3) {
            let companies = report.companies?.compactMap(\.slug) ?? []
            guard !companies.contains(where: covered.contains) else { continue }
            let name = report.company?.name ?? report.companies?.first?.name
            let line = L("HCA research \(L.day(report.createdAt).lowercased()): \(report.title)") + (name.map { " (\($0))" } ?? "")
            facts.append(make(id: "report-\(report.id)", kind: .hcaReport, title: report.title, line: line, source: Self.hca, date: report.createdAt, ring: ring, weight: weight(0.6, date: report.createdAt, ring: ring, past: true), companies: companies, names: name.map { [$0] } ?? [], url: report.reportUrl, contentID: report.id, companyName: name, payload: .report(report)))
        }
        let horizon = now.addingTimeInterval(7 * 86_400)
        for presentation in desk.presentations.filter({ ($0.isLiveOrUpcoming && $0.liveTime < horizon) || $0.liveTime > dayAgo }).sorted(by: { $0.liveTime < $1.liveTime }).prefix(5) {
            let companies = presentation.companies?.compactMap(\.slug) ?? []
            guard !companies.contains(where: covered.contains) else { continue }
            facts.append(webcastFact(presentation, ring: ring, companies: companies, names: presentation.company.map { [$0.name] } ?? []))
        }
        if let episode = morgenbors.first {
            if Calendar.current.isDate(episode.liveTime, inSameDayAs: now) || episode.isLive == true {
                let line = episode.isLive == true ? L("Morgenbørs is live now: \(episode.title)") : L("Today's Morgenbørs: \(episode.title)")
                facts.append(make(id: "morgenbors-\(episode.id)", kind: .morgenbors, title: episode.title, line: line, source: Self.hca, date: episode.liveTime, ring: ring, weight: weight(episode.isLive == true ? 1.5 : 0.7, date: episode.liveTime, ring: ring), url: episode.shareURL, contentID: episode.id, payload: .presentation(episode)))
            }
        }
        return facts
    }

    private func themeFacts() -> [Fact] {
        themes.prefix(5).filter { $0.count >= 3 }.map { theme in
            let title = L.resource(theme.theme.title)
            let example = theme.headlines.first
            let variant = BriefingVariant.current(now: now)
            let lead = variant.sinceClose ? (TradingDay.lastCloseWasFriday(now: now) ? L("Theme in the media since Friday's close: \(title) (\(theme.count) articles)") : L("Theme in the media since yesterday's close: \(title) (\(theme.count) articles)")) : L("Theme in the media today: \(title) (\(theme.count) articles)")
            let line = lead + (example.map { ", " + L("for example") + " \($0.source): \($0.title)" } ?? "")
            return make(id: "theme-\(theme.theme.rawValue)", kind: .theme, title: line, source: L("Media barometer"), date: now, ring: .market, weight: weight(min(0.9, 0.3 + 0.03 * Double(theme.count)), ring: .market), names: [title], url: example?.url, payload: .headlines(theme.headlines), detail: example?.title, detailSymbol: theme.theme.symbol, value: "\(theme.count)")
        }
    }
}

private extension MarketQuote.Kind {
    var isRate: Bool {
        if case .rate = self { true } else { false }
    }
}

private extension MacroEvent {
    var isStatistics: Bool {
        if case .statistics = kind { true } else { false }
    }
}

struct UniverseDataPage: View {
    @State private var universe = Universe.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let facts = universe.facts
        let bySource = Dictionary(grouping: facts, by: \.ref.source).map { (source: $0.key, count: $0.value.count) }.sorted { $0.count > $1.count }
        let byKind = Dictionary(grouping: facts, by: \.ref.kind).map { (kind: $0.key, count: $0.value.count) }.sorted { $0.count > $1.count }
        let rings: [(FactRing, LocalizedStringKey)] = [(.own, "Your companies"), (.client, "HCA clients"), (.market, "The market")]
        List {
            Section {
                LabeledContent("Facts", value: "\(facts.count)")
                LabeledContent("Sources", value: "\(bySource.count)")
                if let builtAt = universe.builtAt {
                    LabeledContent("Built", value: builtAt.formatted(.dateTime.hour().minute().second().locale(locale)))
                }
                ForEach(rings, id: \.0.rawValue) { ring, title in
                    LabeledContent(title, value: "\(facts.filter { $0.ring == ring }.count)")
                }
            } footer: {
                Text("Everything the briefing, the company status and Ask Radar can use right now. The model never sees anything that is not on this page.")
            }
            Section("By source") {
                ForEach(bySource, id: \.source) { entry in
                    LabeledContent(entry.source, value: "\(entry.count)")
                }
            }
            Section("By kind") {
                ForEach(byKind, id: \.kind) { entry in
                    LabeledContent {
                        Text("\(entry.count)")
                    } label: {
                        Label(entry.kind.title, systemImage: entry.kind.symbol)
                    }
                }
            }
            Section("Facts") {
                ForEach(facts) { fact in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(fact.styled)
                            .font(.subheadline)
                        Text(verbatim: "\(fact.ref.source), \(fact.ring.rawValue), \(fact.weight.formatted(.number.precision(.fractionLength(2))))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(Text("Data basis"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task {
                        await universe.load(locale: locale, force: true)
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(universe.isLoading)
            }
        }
        .task {
            await universe.load(locale: locale)
        }
    }
}
