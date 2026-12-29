import FoundationModels
import SwiftUI

@Observable
final class EarningsStore {
    static let shared = EarningsStore()

    private(set) var reports: [String: EarningsReport] = [:]
    private(set) var writing: Set<String> = []
    @ObservationIgnored private var restored: Set<String> = []

    private static func file(_ slug: String) -> URL {
        URL.cachesDirectory.appending(path: "earnings").appending(path: slug + ".json")
    }

    func report(for slug: String?) -> EarningsReport? {
        guard let slug, let report = reports[slug], report.phase() != nil else { return nil }
        return report
    }

    func load(slugs: [String], language: String, force: Bool = false) async {
        let fresh = Date.now.addingTimeInterval(-3 * 3600)
        for slug in slugs where !restored.contains(slug) {
            restored.insert(slug)
            if reports[slug] == nil, let data = try? Data(contentsOf: Self.file(slug)), let report = try? JSONDecoder().decode(EarningsReport.self, from: data) {
                reports[slug] = report
            }
        }
        let stale = slugs.filter { force || (reports[$0]?.updatedAt ?? .distantPast) < fresh }
        guard !stale.isEmpty, let found = try? await InderesAPI.earnings(stale) else { return }
        let now = Date.now
        for slug in stale {
            guard let payload = found[slug] else { continue }
            var report = reports[slug] ?? EarningsReport(slug: slug, name: payload.name ?? slug)
            report.name = payload.name ?? report.name
            report.logo = payload.squareLogoUrl
            let instrument = payload.defaultInstrument
            let today = Calendar.current.startOfDay(for: now)
            let next = (instrument?.calendarEvents?.edges.map(\.node) ?? [])
                .filter { $0.type?.hasSuffix("REPORT") == true && ($0.day ?? .distantPast) >= today }
                .min { ($0.day ?? .distantFuture) < ($1.day ?? .distantFuture) }
            report.nextDate = next?.day
            report.nextPeriod = next?.period
            var announcements = (payload.contentFeed?.edges.map(\.node) ?? []).preferring(language).sorted { $0.report.createdAt > $1.report.createdAt }
            var cursor = payload.contentFeed?.pageInfo?.endCursor
            for _ in 0..<3 where !announcements.contains(where: { $0.kind == .results }) && cursor != nil {
                guard let page = try? await InderesAPI.companyAnnouncements(slug, language: language, after: cursor) else { break }
                announcements += page.items
                cursor = page.nextCursor
            }
            report.results = announcements.first { $0.kind == .results }
            let resultDates = announcements.filter { $0.kind == .results }.map(\.report.createdAt).sorted(by: >).prefix(5)
            if !resultDates.isEmpty {
                let history = ((try? await InderesAPI.priceHistory(slug)) ?? []).sorted { $0.date < $1.date }
                report.pastReactions = resultDates.compactMap { ResultReaction.following($0, history: history) }
            }
            report.guidanceSource = announcements.first { announcement in
                guard let kind = announcement.kind, [.results, .raised, .lowered, .guidance].contains(kind) else { return false }
                return (announcement.report.htmlBody?.count ?? 0) > 200
            }
            let rows = instrument?.nonERCompanyNumberSet ?? []
            report.quarters = rows.compactMap { row in
                guard let year = row.year, let quarter = row.quarter else { return nil }
                return EarningsQuarter(year: year, quarter: quarter, currency: row.currency, revenue: row.revenue, ebit: row.ebitReported, netIncome: row.netIncome, eps: row.epsReported)
            }
            .sorted { ($0.year, $0.quarter) < ($1.year, $1.quarter) }
            report.years = rows.compactMap { row in
                guard let year = row.year, row.quarter == nil else { return nil }
                return EarningsQuarter(year: year, quarter: 0, currency: row.currency, revenue: row.revenue, ebit: row.ebitReported, netIncome: row.netIncome, eps: row.epsReported)
            }
            .sorted { $0.year < $1.year }
            if let event = instrument?.recentEarningsEvent {
                report.lastReportDate = event.day
                report.lastReaction = event.marketReaction.map { $0 * 100 }
            }
            report.shortNow = instrument?.shortInterest
            let monthAgo = now.addingTimeInterval(-30 * 86_400)
            report.shortBefore = (instrument?.shortInterestHistory ?? [])
                .compactMap { point in CalendarEvent.day(from: point.date).map { ($0, point.totalShortPercent) } }
                .filter { $0.0 <= monthAgo }
                .max { $0.0 < $1.0 }?.1
            report.updatedAt = now
            reports[slug] = report
            save(report)
        }
    }

    func write(locale: Locale) async {
        guard OnDeviceAI.isAvailable(locale: locale) else { return }
        let language = locale.language.languageCode?.identifier ?? "da"
        for slug in reports.keys.sorted() {
            guard var report = reports[slug], let phase = report.phase() else { continue }
            if let source = report.guidanceSource, let html = source.report.htmlBody {
                let key = "\(source.id)-\(language)"
                if report.guidanceKey != key {
                    writing.insert(slug)
                    if let guidance = await EarningsWriter.guidance(from: html, locale: locale) {
                        report.guidance = guidance
                        report.guidanceKey = key
                        reports[slug] = report
                        save(report)
                    } else if !report.guidance.isEmpty, report.guidanceKey?.hasPrefix("\(source.id)-") != true {
                        report.guidance = []
                        report.guidanceKey = nil
                        reports[slug] = report
                        save(report)
                    }
                }
            }
            if phase == .scorecard, let results = report.results, let html = results.report.htmlBody {
                let key = "\(results.id)-\(language)"
                if report.figuresKey != key {
                    writing.insert(slug)
                    if let figures = await EarningsWriter.figures(from: html, title: results.report.title, locale: locale) {
                        report.figures = figures
                        report.figuresKey = key
                        reports[slug] = report
                        save(report)
                    } else if !report.figures.isEmpty, report.figuresKey?.hasPrefix("\(results.id)-") != true {
                        report.figures = []
                        report.figuresKey = nil
                        reports[slug] = report
                        save(report)
                    }
                }
            }
            writing.remove(slug)
        }
    }

    private func save(_ report: EarningsReport) {
        let file = Self.file(report.slug)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(report).write(to: file, options: .atomic)
    }
}

@Generable
nonisolated struct GuidanceDraft {
    @Guide(description: "The company's own expectations for the financial year, one entry per metric. Leave the list empty when the text gives none.", .count(0...4))
    var lines: [GuidanceLineDraft]
}

@Generable
nonisolated struct GuidanceLineDraft {
    @Guide(description: "The metric in the language of the text, for example revenue, EBIT, EBITDA or profit before tax.")
    var metric: String
    @Guide(description: "The expected figure or range with its unit and currency, copied exactly as written in the text.")
    var figure: String
    @Guide(description: "Whether the text says the expectation was raised, lowered or maintained; new when the text does not say.", .anyOf(["raised", "lowered", "kept", "new"]))
    var status: String
}

@Generable
nonisolated struct ResultsDraft {
    @Guide(description: "The headline figures for the period, one entry per metric: revenue, EBIT or operating profit, net profit, earnings per share. Leave out metrics the text does not give.", .count(1...4))
    var figures: [ResultsFigureDraft]
}

@Generable
nonisolated struct ResultsFigureDraft {
    @Guide(description: "The metric in the language of the text.")
    var metric: String
    @Guide(description: "The figure for the period with its unit and currency, copied exactly as written in the text.")
    var figure: String
    @Guide(description: "The change against the same period last year, copied exactly as written, or empty when the text gives none.")
    var change: String
}

extension EarningsWriter {
    static func guidance(from html: String, locale: Locale) async -> [GuidanceLine]? {
        guard let text = guidanceText(from: html) else { return [] }
        let instructions = "You read a Danish listed company's announcement and extract the company's own expectations for the financial year. Expectations are forward-looking statements (expects, outlook, guidance); figures already achieved in a past period are not expectations. Use only the text. Copy every figure exactly as it is written, with its unit and currency. Write the metric names in the language of the text. Leave the list empty when the text gives no expectations."
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
        guard let response = try? await session.respond(to: "Text:\n" + text + "\n\nExtract the company's expectations for the financial year.", generating: GuidanceDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.1, maximumResponseTokens: 240)) else { return nil }
        return guidanceLines(response.content.lines.map { ($0.metric, $0.figure, $0.status) }, text: text)
    }

    static func figures(from html: String, title: String, locale: Locale) async -> [ResultsFigure]? {
        let text = String(html.htmlPlainText.prefix(4500))
        let instructions = "You read a Danish listed company's results announcement and extract the headline figures for the period. Use only the text. Copy each figure exactly as it is written, with its unit and currency, and the change against the same period last year exactly as written when the text gives it. Write the metric names in the language of the text."
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
        guard let response = try? await session.respond(to: "Title: \(title)\nText:\n" + text + "\n\nExtract the headline figures for the period.", generating: ResultsDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.1, maximumResponseTokens: 240)) else { return nil }
        return figures(response.content.figures.map { ($0.metric, $0.figure, $0.change) }, text: text)
    }
}

struct EarningsPayload: Decodable {
    struct Event: Decodable {
        let date: String
        let type: String?
        let period: String?
        let marketReaction: Double?

        var day: Date? {
            CalendarEvent.day(from: date)
        }
    }

    struct Instrument: Decodable {
        let isin: String?
        let shortInterest: Double?
        let shortInterestHistory: [ShortPoint]?
        let recentEarningsEvent: Event?
        let nonERCompanyNumberSet: [FinancialYear]?
        let calendarEvents: InderesAPI.Connection<Event>?
    }

    let name: String?
    let squareLogoUrl: URL?
    let defaultInstrument: Instrument?
    let contentFeed: InderesAPI.Connection<Announcement>?
}

extension InderesAPI {
    static func earnings(_ slugs: [String]) async throws -> [String: EarningsPayload] {
        guard !slugs.isEmpty else { return [:] }
        let content = "... on Content { id title createdAt imgUrl lang htmlBody authors { name } publishers { name } } ... on StockExchangeRelease { reportUrl category guidanceDirection }"
        let instrument = "defaultInstrument { isin shortInterest shortInterestHistory { date totalShortPercent } recentEarningsEvent { date type period marketReaction } nonERCompanyNumberSet(first: 14, includeQuarters: true) { year quarter currency revenue ebitReported netIncome epsReported } calendarEvents(first: 6) { edges { node { date type period } } } }"
        let fields = "name squareLogoUrl \(instrument) contentFeed(first: 30, filter: $filter) { pageInfo { hasNextPage endCursor } edges { node { \(content) } } }"
        let declarations = (["$filter: ContentFeedFilter"] + slugs.indices.map { "$s\($0): String" }).joined(separator: ", ")
        let body = slugs.indices.map { "c\($0): company(companySlug: $s\($0)) { \(fields) }" }.joined(separator: " ")
        let payload: [String: EarningsPayload?] = try await send(query: "query(\(declarations)) { \(body) }", variables: EarningsVariables(slugs: slugs))
        var result: [String: EarningsPayload] = [:]
        for (index, slug) in slugs.enumerated() {
            if let company = payload["c\(index)"] ?? nil {
                result[slug] = company
            }
        }
        return result
    }
}

private struct EarningsVariables: Encodable {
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
        try container.encode(Filter(types: ["STOCK_EXCHANGE_RELEASE"]), forKey: Key("filter"))
        for (index, slug) in slugs.enumerated() {
            try container.encode(slug, forKey: Key("s\(index)"))
        }
    }
}
