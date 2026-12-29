import FoundationModels
import SwiftUI

enum RadarPeriod: String, CaseIterable, Identifiable {
    case today, week, month, year

    var id: String { rawValue }

    var label: LocalizedStringResource {
        switch self {
        case .today: "Today"
        case .week: "Week"
        case .month: "Month"
        case .year: "Year"
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .today: "Today"
        case .week: "The week"
        case .month: "The month"
        case .year: "The year"
        }
    }

    var span: LocalizedStringResource {
        switch self {
        case .today, .week: "over the past week"
        case .month: "over the past month"
        case .year: "over the past year"
        }
    }

    var loading: LocalizedStringResource {
        switch self {
        case .today, .week: "Fetching the week's announcements, research and prices"
        case .month: "Fetching the month's announcements, research and prices"
        case .year: "Fetching a year of announcements, research and prices"
        }
    }

    var ahead: Double {
        switch self {
        case .today: 1
        case .week: 7
        case .month: 30
        case .year: 60
        }
    }

    var digests: Int {
        switch self {
        case .today, .week: 1
        case .month: 2
        case .year: 6
        }
    }

    func start(now: Date) -> Date {
        let calendar = Calendar.current
        switch self {
        case .today: return calendar.startOfDay(for: now)
        case .week: return calendar.date(byAdding: .day, value: -7, to: now) ?? now
        case .month: return calendar.date(byAdding: .month, value: -1, to: now) ?? now
        case .year: return calendar.date(byAdding: .year, value: -1, to: now) ?? now
        }
    }
}

struct PeriodPrice: Codable {
    let date: Date
    let price: Double
}

struct PeriodHistory: Codable {
    var slug: String
    var announcements: [Announcement] = []
    var comments: [Report] = []
    var reports: [Report] = []
    var webcasts: [Presentation] = []
    var prices: [PeriodPrice] = []
    var reach = Date.distantFuture
    var updatedAt = Date.distantPast

    static func file(_ slug: String) -> URL {
        URL.cachesDirectory.appending(path: "period").appending(path: slug + ".json")
    }
}

struct ArchivedMention: Codable, Equatable {
    let url: URL
    let title: String
    let source: String
    let date: Date
    let imageURL: URL?
    let topic: NewsTopic
    let companies: [String]
    let outlets: [String]

    var headline: Headline {
        var headline = Headline(source: source, title: title, url: url, date: date, imageURL: imageURL, topic: topic)
        headline.companies = companies
        headline.outlets = outlets
        headline.isStock = true
        return headline
    }
}

final class MentionArchive {
    static let shared = MentionArchive()

    private struct Store: Codable {
        var since: Date
        var items: [ArchivedMention]
    }

    private(set) var since: Date?
    private var items: [URL: ArchivedMention] = [:]
    private var loaded = false
    private static var file: URL {
        URL.applicationSupportDirectory.appending(path: Demo.isOn ? "mentions-sample.json" : "mentions.json")
    }

    func reset() {
        since = nil
        items = [:]
        loaded = false
    }

    func record(_ headlines: [Headline], now: Date = .now) {
        restore()
        let followed = Set(Watchlist.shared.companies.compactMap(\.slug))
        guard !followed.isEmpty else { return }
        var stories = Set<Int>()
        var changed = false
        for headline in headlines.sorted(by: { $0.outlets.count > $1.outlets.count }) {
            let companies = headline.companies.filter(followed.contains)
            guard !companies.isEmpty else { continue }
            if let story = headline.story, !stories.insert(story).inserted {
                continue
            }
            let mention = ArchivedMention(url: headline.url, title: headline.title, source: headline.source, date: headline.date, imageURL: headline.imageURL, topic: headline.topic, companies: companies, outlets: headline.outlets)
            if items[headline.url] != mention {
                items[headline.url] = mention
                changed = true
            }
        }
        let cutoff = now.addingTimeInterval(-400 * 86_400)
        let count = items.count
        items = items.filter { $0.value.date > cutoff }
        if items.count > 12_000 {
            let kept = items.values.sorted { $0.date > $1.date }.prefix(12_000)
            items = Dictionary(kept.map { ($0.url, $0) }, uniquingKeysWith: { first, _ in first })
        }
        if since == nil, let earliest = items.values.map(\.date).min() {
            since = earliest
            changed = true
        }
        guard changed || items.count != count else { return }
        save()
    }

    func mentions(_ slug: String, from start: Date) -> [Headline] {
        restore()
        return items.values.filter { $0.date >= start && $0.companies.contains(slug) }.map(\.headline)
    }

    var start: Date? {
        restore()
        return since
    }

    private func restore() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: Self.file), let store = try? JSONDecoder().decode(Store.self, from: data) else { return }
        since = store.since
        items = Dictionary(store.items.map { ($0.url, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private func save() {
        let store = Store(since: since ?? .now, items: Array(items.values))
        guard let data = try? JSONEncoder().encode(store) else { return }
        try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
    }
}

struct PeriodMove {
    let date: Date
    let change: Double
}

struct PeriodCount: Identifiable {
    let title: String
    let count: Int

    var id: String { title }
}

struct PeriodTarget: Identifiable {
    let id: String
    let slug: String
    let title: String
    let date: Date
    let text: String
    let kind: AnnouncementKind?
    let report: Report

    var ref: FactRef {
        FactRef(id: id, kind: kind == nil ? .hcaReport : .announcement, title: title, source: kind == nil ? "HC Andersen Capital" : "Inderes", date: date, url: report.reportUrl, contentID: report.id, slug: slug)
    }
}

struct CompanyPeriod: Identifiable {
    let company: Company
    let slug: String
    let change: Double?
    let ytd: Double?
    let line: [MarketIndex.Point]
    let high: PeriodPrice?
    let low: PeriodPrice?
    let biggest: PeriodMove?
    let announcements: [Announcement]
    let routine: [PeriodCount]
    let research: [Report]
    let webcasts: [Presentation]
    let mentions: [Headline]
    let targets: [PeriodTarget]

    var id: String { slug }

    var routineCount: Int {
        routine.reduce(0) { $0 + $1.count }
    }

    var score: Double {
        Double(announcements.filter(\.isTelling).count) * 3 + Double(research.count) + Double(min(mentions.count, 10)) * 0.2 + abs(change ?? 0) / 2
    }
}

struct PeriodReport {
    let period: RadarPeriod
    let start: Date
    let companies: [CompanyPeriod]
    let headline: String
    let points: [Briefing.Point]
    let average: Double?
    let averageYTD: Double?
    let index: Double?
    let indexYTD: Double?
    let portfolioLine: [MarketIndex.Point]
    let indexLine: [MarketIndex.Point]
    let weighted: Bool
    let up: Int
    let down: Int
    let announcements: Int
    let research: Int
    let mentions: Int
    let covered: Bool
    let reach: Date?
    let archiveSince: Date?

    var hasSamples: Bool {
        companies.contains { $0.mentions.contains(where: \.isSample) }
    }

    var targets: [PeriodTarget] {
        companies.flatMap(\.targets)
    }

    var hasData: Bool {
        companies.contains { $0.change != nil || !$0.announcements.isEmpty || $0.routineCount > 0 || !$0.research.isEmpty || !$0.mentions.isEmpty }
    }

    func isWritten(_ points: [String: [String]]) -> Bool {
        targets.contains { points[$0.id] != nil }
    }
}

struct PeriodPlanner {
    let period: RadarPeriod
    let now: Date
    let locale: Locale
    let companies: [Company]
    let histories: [String: PeriodHistory]
    let index: [MarketIndex.Point]
    let points: [String: [String]]
    let text: (Report) -> String?

    func report() -> PeriodReport {
        let calendar = Calendar.current
        let start = period.start(now: now)
        let yearStart = calendar.date(from: calendar.dateComponents([.year], from: now)) ?? start
        var seen = Set<String>()
        let rows = companies.compactMap { company -> CompanyPeriod? in
            guard let slug = company.slug, seen.insert(slug).inserted else { return nil }
            return row(company, slug: slug, start: start, yearStart: yearStart)
        }
        let changes = rows.compactMap(\.change)
        let ytds = rows.compactMap(\.ytd)
        let average = changes.isEmpty ? nil : changes.reduce(0, +) / Double(changes.count)
        let averageYTD = ytds.isEmpty ? nil : ytds.reduce(0, +) / Double(ytds.count)
        let indexBase = index.last { $0.date <= start } ?? index.first
        let indexChange = Self.change(from: indexBase?.value, to: index.last?.value)
        let indexYTD = Self.change(from: index.last { $0.date <= yearStart }?.value, to: index.last?.value)
        let indexPoints = (indexBase.map { [$0] } ?? []) + index.filter { $0.date > start }
        let indexLine = indexBase.map { base in indexPoints.map { MarketIndex.Point(date: $0.date, value: $0.value / base.value * 100) } } ?? []
        let (portfolioLine, weighted) = portfolio(rows: rows, start: start, dates: indexPoints.map(\.date))
        let shownAverage = weighted ? (portfolioLine.last.map { $0.value - 100 } ?? average) : average
        let reaches = rows.map { histories[$0.slug]?.reach ?? .distantFuture }
        return PeriodReport(
            period: period,
            start: start,
            companies: rows,
            headline: headline(average: shownAverage, index: indexChange),
            points: overview(rows),
            average: shownAverage,
            averageYTD: averageYTD,
            index: indexChange,
            indexYTD: indexYTD,
            portfolioLine: portfolioLine,
            indexLine: indexLine,
            weighted: weighted,
            up: changes.filter { $0 > 0 }.count,
            down: changes.filter { $0 < 0 }.count,
            announcements: rows.reduce(0) { $0 + $1.announcements.count + $1.routineCount },
            research: rows.reduce(0) { $0 + $1.research.count },
            mentions: rows.reduce(0) { $0 + $1.mentions.count },
            covered: !rows.isEmpty && reaches.allSatisfy { $0 <= start },
            reach: reaches.max(),
            archiveSince: MentionArchive.shared.start
        )
    }

    static func change(from start: Double?, to end: Double?) -> Double? {
        guard let start, let end, start > 0 else { return nil }
        return (end / start - 1) * 100
    }

    static func base(_ prices: [PeriodPrice], before date: Date) -> PeriodPrice? {
        prices.last { $0.date <= date } ?? prices.first
    }

    private func row(_ company: Company, slug: String, start: Date, yearStart: Date) -> CompanyPeriod {
        let L = Localizer(locale: locale)
        let history = histories[slug]
        let prices = history?.prices ?? []
        let base = Self.base(prices, before: start)
        let inside = prices.filter { $0.date > start }
        var biggest: PeriodMove?
        var previous = base
        for point in inside {
            if let previous, previous.price > 0 {
                let move = (point.price / previous.price - 1) * 100
                if abs(move) > abs(biggest?.change ?? 0) {
                    biggest = PeriodMove(date: point.date, change: move)
                }
            }
            previous = point
        }
        let all = (history?.announcements ?? []).filter { $0.report.createdAt >= start }.sorted { $0.report.createdAt > $1.report.createdAt }
        let routine = Dictionary(grouping: all.filter(\.isRoutine)) { announcement in
            announcement.kind.map { L.resource($0.title) } ?? L("Company announcement")
        }
        .map { PeriodCount(title: $0.key, count: $0.value.count) }
        .sorted { ($0.count, $1.title) > ($1.count, $0.title) }
        let announcements = all.filter { !$0.isRoutine }
        var ids = Set<String>()
        let research = ((history?.reports ?? []) + (history?.comments ?? []))
            .filter { $0.createdAt >= start && ids.insert($0.id).inserted }
            .sorted { $0.createdAt > $1.createdAt }
        let webcasts = (history?.webcasts ?? []).filter { $0.liveTime >= start && $0.liveTime <= now }.sorted { $0.liveTime > $1.liveTime }
        return CompanyPeriod(
            company: company,
            slug: slug,
            change: Self.change(from: base?.price, to: prices.last?.price),
            ytd: Self.change(from: Self.base(prices, before: yearStart)?.price, to: prices.last?.price),
            line: ((base.map { [$0] } ?? []) + inside).map { MarketIndex.Point(date: $0.date, value: $0.price) },
            high: inside.max { $0.price < $1.price },
            low: inside.min { $0.price < $1.price },
            biggest: biggest,
            announcements: announcements,
            routine: routine,
            research: research,
            webcasts: webcasts,
            mentions: mentions(slug, start: start),
            targets: targets(slug: slug, announcements: announcements, research: research)
        )
    }

    private func portfolio(rows: [CompanyPeriod], start: Date, dates: [Date]) -> (line: [MarketIndex.Point], weighted: Bool) {
        let holdings = Holdings.shared
        let held = rows.filter { holdings.holding($0.slug) != nil }
        let weighted = !held.isEmpty
        let series = (weighted ? held : rows).compactMap { row -> (base: Double, weight: Double, prices: [PeriodPrice])? in
            guard let prices = histories[row.slug]?.prices, let base = Self.base(prices, before: start), base.price > 0 else { return nil }
            return (base.price, weighted ? (holdings.holding(row.slug)?.shares ?? 0) * base.price : 1, prices)
        }
        let totalWeight = series.reduce(0) { $0 + $1.weight }
        guard !series.isEmpty, totalWeight > 0 else { return ([], weighted) }
        let grid = dates.isEmpty ? (series[0].prices.filter { $0.date > start }.map(\.date)) : dates
        var cursors = Array(repeating: 0, count: series.count)
        var line: [MarketIndex.Point] = []
        for date in grid {
            var total = 0.0
            for (position, item) in series.enumerated() {
                var cursor = cursors[position]
                while cursor + 1 < item.prices.count, item.prices[cursor + 1].date <= date {
                    cursor += 1
                }
                cursors[position] = cursor
                let price = item.prices[cursor].date <= date ? item.prices[cursor].price : item.base
                total += price / item.base * item.weight
            }
            line.append(MarketIndex.Point(date: date, value: total / totalWeight * 100))
        }
        return (line, weighted)
    }

    private func mentions(_ slug: String, start: Date) -> [Headline] {
        var urls = Set<URL>()
        var stories = Set<Int>()
        let live = NewsStore.shared.danish.filter { $0.date >= start && $0.companies.contains(slug) }
        return (live + MentionArchive.shared.mentions(slug, from: start))
            .sorted { ($0.outlets.count, $0.date) > ($1.outlets.count, $1.date) }
            .filter { headline in
                guard urls.insert(headline.url).inserted else { return false }
                guard let story = headline.story else { return true }
                return stories.insert(story).inserted
            }
    }

    private func targets(slug: String, announcements: [Announcement], research: [Report]) -> [PeriodTarget] {
        var result: [PeriodTarget] = []
        func add(_ report: Report, kind: AnnouncementKind?, limit: Int) {
            guard result.count < limit, !result.contains(where: { $0.report.id == report.id }), let body = text(report), body.count >= 600 else { return }
            result.append(PeriodTarget(id: "digest-" + report.id, slug: slug, title: report.title, date: report.createdAt, text: body, kind: kind, report: report))
        }
        let telling = announcements.filter(\.isTelling)
        if period == .year {
            for announcement in telling {
                add(announcement.report, kind: announcement.kind, limit: 5)
            }
            let limit = result.count + 1
            for report in research where result.count < limit {
                add(report, kind: nil, limit: limit)
            }
            return result
        }
        for announcement in telling {
            add(announcement.report, kind: announcement.kind, limit: period.digests)
        }
        for report in research {
            add(report, kind: nil, limit: period.digests)
        }
        for announcement in announcements where !announcement.isTelling {
            add(announcement.report, kind: announcement.kind, limit: period.digests)
        }
        return result
    }

    private func headline(average: Double?, index: Double?) -> String {
        let L = Localizer(locale: locale)
        guard let average else {
            return L("No prices for the period yet")
        }
        var text = BriefingPlanner.phrase(L("The portfolio"), change: average, variant: .evening, locale: locale) + " " + L.resource(period.span)
        if let index {
            text += ". " + BriefingPlanner.phrase("C25", change: index, variant: .evening, locale: locale)
        }
        return text
    }

    private func overview(_ rows: [CompanyPeriod]) -> [Briefing.Point] {
        let L = Localizer(locale: locale)
        var result: [Briefing.Point] = []
        let priced = rows.filter { $0.change != nil }.sorted { ($0.change ?? 0) > ($1.change ?? 0) }
        if let best = priced.first {
            result.append(Briefing.Point(id: "best", label: L("Best"), text: summary(best), sources: [], isWritten: written(best)))
        }
        if priced.count > 1, let worst = priced.last {
            result.append(Briefing.Point(id: "worst", label: L("Weakest"), text: summary(worst), sources: [], isWritten: written(worst)))
        }
        let all = rows.flatMap(\.announcements)
        let results = all.filter { $0.kind == .results }.count
        let raised = all.filter { $0.kind == .raised }.count
        let lowered = all.filter { $0.kind == .lowered }.count
        let research = rows.reduce(0) { $0 + $1.research.count }
        let total = all.count + rows.reduce(0) { $0 + $1.routineCount }
        var parts: [String] = []
        if results > 0 {
            parts.append(L("\(results) results reports"))
        }
        if raised > 0 {
            parts.append(L("\(raised) guidance upgrades"))
        }
        if lowered > 0 {
            parts.append(L("\(lowered) guidance downgrades"))
        }
        if research > 0 {
            parts.append(L("\(research) HCA analyses"))
        }
        if total > 0 || !parts.isEmpty {
            let formatter = ListFormatter()
            formatter.locale = locale
            let list = parts.isEmpty ? "" : (formatter.string(from: parts) ?? parts.joined(separator: ", ")) + ". "
            result.append(Briefing.Point(id: "news", label: L("Announcements"), text: list + L("\(total) announcements in total"), sources: [], isWritten: false))
        } else if let covered = rows.max(by: { $0.mentions.count < $1.mentions.count }), !covered.mentions.isEmpty {
            result.append(Briefing.Point(id: "media", label: L("The media"), text: L("Most covered: \(covered.company.name) (\(covered.mentions.count) articles)"), sources: [], isWritten: false))
        }
        return result
    }

    private func summary(_ row: CompanyPeriod) -> String {
        var text = BriefingPlanner.phrase(row.company.name, change: row.change ?? 0, variant: .evening, locale: locale) + "."
        if let target = row.targets.first, let first = points[target.id]?.first {
            text += " " + first
        } else if let announcement = row.announcements.first(where: \.isTelling) ?? row.announcements.first {
            text += " " + announcement.report.title
        } else if let mention = row.mentions.first {
            text += " \(mention.source): \(mention.title)"
        }
        return text
    }

    private func written(_ row: CompanyPeriod) -> Bool {
        row.targets.first.map { points[$0.id] != nil } == true
    }
}

@Observable
final class PeriodStore {
    static let shared = PeriodStore()

    enum Phase: Equatable {
        case idle, loading, writing
    }

    private(set) var histories: [String: PeriodHistory] = [:]
    private(set) var index: [MarketIndex.Point] = []
    private(set) var reports: [RadarPeriod: PeriodReport] = [:]
    private(set) var points: [String: [String]] = [:]
    private(set) var phase = Phase.idle
    private(set) var period: RadarPeriod?
    private(set) var done = 0
    private(set) var total = 0
    private(set) var finished: Set<String> = []
    private(set) var step = 0
    private(set) var steps = 0
    private(set) var note: LocalizedStringResource?
    @ObservationIgnored private var indexLoadedAt = Date.distantPast
    @ObservationIgnored private var plain: [String: String] = [:]
    @ObservationIgnored private var language = ""
    @ObservationIgnored private var restored = false
    @ObservationIgnored private var work: Task<Void, Never>?

    func isBusy(_ period: RadarPeriod) -> Bool {
        self.period == period && phase != .idle
    }

    func start(_ period: RadarPeriod, locale: Locale, force: Bool = false) {
        guard period != .today else { return }
        if !force, self.period == period, work != nil {
            return
        }
        work?.cancel()
        self.period = period
        work = Task {
            await run(period, locale: locale, force: force)
        }
    }

    private func run(_ period: RadarPeriod, locale: Locale, force: Bool) async {
        restore()
        let now = Date.now
        let need = period.start(now: now)
        let language = locale.language.languageCode?.identifier ?? "da"
        if language != self.language {
            self.language = language
            points = [:]
        }
        let fresh = now.addingTimeInterval(-15 * 60)
        note = nil
        rebuild(period, locale: locale)
        let stale = Watchlist.shared.companies.filter { company in
            guard let slug = company.slug else { return false }
            guard let history = histories[slug] else { return true }
            return force || history.reach > need || history.updatedAt < fresh
        }
        if !stale.isEmpty {
            phase = .loading
            total = stale.count
            done = 0
            finished = []
        }
        if force || index.isEmpty || indexLoadedAt < fresh {
            await loadIndex(now: now)
            rebuild(period, locale: locale)
        }
        if !stale.isEmpty {
            var pending = stale[...]
            await withTaskGroup(of: PeriodHistory?.self) { group in
                for _ in 0..<min(4, pending.count) {
                    let company = pending.removeFirst()
                    group.addTask { @MainActor in
                        await self.fetch(company, language: language, need: need)
                    }
                }
                while let result = await group.next() {
                    if let history = result {
                        histories[history.slug] = history
                        finished.insert(history.slug)
                        Self.save(history)
                    }
                    done += 1
                    rebuild(period, locale: locale)
                    if !Task.isCancelled, !pending.isEmpty {
                        let company = pending.removeFirst()
                        group.addTask { @MainActor in
                            await self.fetch(company, language: language, need: need)
                        }
                    }
                }
            }
        }
        guard !Task.isCancelled else { return }
        await write(period, locale: locale)
        guard !Task.isCancelled else { return }
        phase = .idle
        work = nil
    }

    private func loadIndex(now: Date) async {
        let from = Calendar.current.date(byAdding: .month, value: -13, to: now) ?? now
        guard let points = try? await InderesAPI.indexHistory("OMXC25", weekly: false, from: from), !points.isEmpty else { return }
        index = points.sorted { $0.date < $1.date }
        indexLoadedAt = now
    }

    private func fetch(_ company: Company, language: String, need: Date) async -> PeriodHistory? {
        guard let slug = company.slug else { return nil }
        var history = histories[slug] ?? PeriodHistory(slug: slug)
        let keep = Calendar.current.date(byAdding: .month, value: -13, to: .now) ?? need
        let reach = history.reach
        let existing = history
        let announcements = Task { @MainActor in
            await Self.collect(existing.announcements, reach: reach, need: need, limit: 12, date: { $0.report.createdAt }) { cursor in
                try await InderesAPI.companyAnnouncements(slug, language: language, after: cursor)
            }
        }
        let comments = Task { @MainActor in
            await Self.collect(existing.comments, reach: reach, need: need, limit: 4, date: { $0.createdAt }) { cursor in
                try await InderesAPI.companyComments(slug, after: cursor)
            }
        }
        let reports = Task { @MainActor in
            await Self.collect(existing.reports, reach: reach, need: need, limit: 3, date: { $0.createdAt }) { cursor in
                try await InderesAPI.companyReports(slug, after: cursor)
            }
        }
        let webcasts = Task { @MainActor in
            await Self.collect(existing.webcasts, reach: reach, need: need, limit: 3, date: { $0.liveTime }) { cursor in
                try await InderesAPI.companyPresentations(slug, after: cursor)
            }
        }
        let prices = Task { @MainActor in
            try? await InderesAPI.priceHistory(slug)
        }
        let loadedAnnouncements = await announcements.value
        let loadedComments = await comments.value
        let loadedReports = await reports.value
        let loadedWebcasts = await webcasts.value
        history.announcements = loadedAnnouncements.items.filter { $0.report.createdAt > keep }
        history.comments = loadedComments.items.filter { $0.createdAt > keep }
        history.reports = loadedReports.items.filter { $0.createdAt > keep }
        history.webcasts = loadedWebcasts.items.filter { $0.liveTime > keep }
        if let points = await prices.value, !points.isEmpty {
            history.prices = points.filter { $0.date > keep }.map { PeriodPrice(date: $0.date, price: $0.price) }.sorted { $0.date < $1.date }
        }
        history.reach = max(loadedAnnouncements.reach, loadedComments.reach, loadedReports.reach, loadedWebcasts.reach)
        history.updatedAt = .now
        return history
    }

    private static func collect<Item: Identifiable>(_ existing: [Item], reach: Date, need: Date, limit: Int, date: (Item) -> Date, fetch: (String?) async throws -> Page<Item>) async -> (items: [Item], reach: Date) where Item.ID == String {
        var items = existing
        var seen = Set(existing.map(\.id))
        let known = seen
        var cursor: String?
        var oldest: Date?
        for _ in 0..<limit {
            guard let page = try? await fetch(cursor) else {
                return (items, oldest ?? reach)
            }
            for item in page.items where seen.insert(item.id).inserted {
                items.append(item)
            }
            if let last = page.items.map(date).min() {
                oldest = min(oldest ?? last, last)
            }
            guard let next = page.nextCursor else {
                return (items, .distantPast)
            }
            if reach <= need, page.items.contains(where: { known.contains($0.id) }) {
                return (items, reach)
            }
            if let oldest, oldest < need {
                return (items, oldest)
            }
            cursor = next
        }
        return (items, oldest ?? min(reach, need))
    }

    private func write(_ period: RadarPeriod, locale: Locale) async {
        guard let report = reports[period] else { return }
        var todo: [PeriodTarget] = []
        for target in report.targets where points[target.id] == nil {
            if let cached = TextSummary.cachedKeyPoints(id: target.id, locale: locale) {
                points[target.id] = cached
            } else {
                todo.append(target)
            }
        }
        rebuild(period, locale: locale)
        guard !todo.isEmpty else { return }
        let model = SystemLanguageModel.default
        guard case .available = model.availability, model.supportsLocale(locale) else {
            note = "Apple Intelligence isn't available, so the overview is put together from the data."
            return
        }
        phase = .writing
        steps = todo.count
        for (position, target) in todo.enumerated() {
            guard !Task.isCancelled else { return }
            step = position + 1
            if let result = await TextSummary.keyPoints(id: target.id, title: target.title, text: target.text, locale: locale) {
                points[target.id] = result
                rebuild(period, locale: locale)
            }
        }
        step = 0
        steps = 0
    }

    private func rebuild(_ period: RadarPeriod, locale: Locale) {
        let planner = PeriodPlanner(period: period, now: .now, locale: locale, companies: Watchlist.shared.companies, histories: histories, index: index, points: points) { [unowned self] report in
            self.plainText(report)
        }
        reports[period] = planner.report()
    }

    private func plainText(_ report: Report) -> String? {
        if let cached = plain[report.id] {
            return cached
        }
        guard let html = report.htmlBody else { return nil }
        let text = html.htmlPlainText
        plain[report.id] = text
        return text
    }

    private func restore() {
        guard !restored else { return }
        restored = true
        let decoder = JSONDecoder()
        for company in Watchlist.shared.companies {
            guard let slug = company.slug, histories[slug] == nil, let data = try? Data(contentsOf: PeriodHistory.file(slug)), let history = try? decoder.decode(PeriodHistory.self, from: data) else { continue }
            histories[slug] = history
        }
    }

    private static func save(_ history: PeriodHistory) {
        let file = PeriodHistory.file(history.slug)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(history) else { return }
        try? data.write(to: file, options: .atomic)
    }
}
