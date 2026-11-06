import FoundationModels
import SwiftUI

struct MoveExplanation {
    enum Reason {
        case results, raised, lowered, guidance, announcement, exDividend, media(Int), sector, quiet

        var isQuiet: Bool {
            if case .quiet = self { true } else { false }
        }

        var symbol: String {
            switch self {
            case .results: "doc.text.magnifyingglass"
            case .raised: "arrow.up.right"
            case .lowered: "arrow.down.right"
            case .guidance: "scope"
            case .announcement: "megaphone.fill"
            case .exDividend: "banknote"
            case .media: "newspaper"
            case .sector: "square.grid.2x2"
            case .quiet: "questionmark.circle"
            }
        }

        var text: LocalizedStringResource {
            switch self {
            case .results: "After results"
            case .raised: "After raising its outlook"
            case .lowered: "After lowering its outlook"
            case .guidance: "After new guidance"
            case .announcement: "After a company announcement"
            case .exDividend: "Trades without dividend today"
            case .media(let count): "In \(count) articles today"
            case .sector: "Moves with its sector"
            case .quiet: "No news found"
            }
        }
    }

    let change: Double?
    let announcements: [Announcement]
    let headlines: [Headline]
    let posts: [Report]
    let events: [MarketEvent]
    let sectorChange: Double?
    let indexChange: Double?

    private static let telling: Set<AnnouncementKind> = [.results, .raised, .lowered, .guidance]
    private static let quietKinds: Set<AnnouncementKind> = [.buyback, .managers, .shareholder, .meeting]

    var outlets: [String] {
        var seen = Set<String>()
        return headlines.map(\.source).filter { seen.insert($0).inserted }
    }

    var reason: Reason? {
        if let kind = announcements.compactMap(\.kind).first(where: { Self.telling.contains($0) }) {
            switch kind {
            case .raised: return .raised
            case .lowered: return .lowered
            case .results: return .results
            default: return .guidance
            }
        }
        if !announcements.isEmpty {
            return .announcement
        }
        if events.contains(where: { $0.type?.hasSuffix("DIVIDEND") == true }) {
            return .exDividend
        }
        if headlines.count >= 2 {
            return .media(headlines.count)
        }
        if let change, let sectorChange, abs(sectorChange) >= 1, change * sectorChange > 0 {
            return .sector
        }
        if let change, abs(change) >= 3 {
            return .quiet
        }
        return nil
    }

    var isNotable: Bool {
        guard let change else { return false }
        return abs(change) >= 1.5 || announcements.contains { $0.kind.map { Self.telling.contains($0) } == true }
    }

    var signature: String {
        (announcements.map(\.id) + headlines.prefix(5).map(\.url.absoluteString) + posts.map(\.id)).joined(separator: "|")
    }

    static func make(slug: String, change: Double?, sector: String?, announcements: [Announcement] = [], desk: MarketDesk, news: NewsStore, now: Date = .now) -> MoveExplanation {
        let start = TradingDay.reasonStart(now: now)
        var seen = Set<String>()
        let own = (announcements + desk.announcements.filter { $0.report.companies?.contains { $0.slug == slug } == true })
            .filter { $0.report.createdAt > start && $0.kind.map { !quietKinds.contains($0) } != false && seen.insert($0.id).inserted }
            .sorted { $0.report.createdAt > $1.report.createdAt }
        let dayAgo = now.addingTimeInterval(-86_400)
        let headlines = news.danish.filter { $0.date > dayAgo && $0.companies.contains(slug) }.sorted { $0.date > $1.date }
        let posts = news.comments.items.filter { $0.createdAt > start && $0.companies?.contains { $0.slug == slug } == true }
        let events = desk.dayEvents.filter { $0.company?.slug == slug }
        var weighted = 0.0
        var total = 0.0
        var count = 0
        if let sector {
            for stock in desk.stocks where stock.sector == sector && stock.company?.slug != slug {
                guard let move = stock.priceData?.diff1dPercentage, let cap = stock.priceData?.marketCap, cap > 0 else { continue }
                weighted += move * cap
                total += cap
                count += 1
            }
        }
        return MoveExplanation(
            change: change,
            announcements: own,
            headlines: headlines,
            posts: posts,
            events: events,
            sectorChange: count >= 2 && total > 0 ? weighted / total : nil,
            indexChange: desk.indexes.first { $0.symbol == "OMXC25" }?.priceData?.diff1dprc
        )
    }

    static func reason(for stock: DanishStock, desk: MarketDesk, news: NewsStore) -> Reason? {
        guard let slug = stock.company?.slug else { return nil }
        return make(slug: slug, change: stock.priceData?.diff1dPercentage, sector: stock.sector, desk: desk, news: news).reason
    }

    func facts(locale: Locale) -> [String] {
        func text(_ value: String.LocalizationValue) -> String {
            String(localized: LocalizedStringResource(value, locale: locale))
        }
        var facts: [String] = []
        for announcement in announcements.prefix(2) {
            facts.append(text("Company announcement: \(announcement.report.title)"))
        }
        for headline in headlines.prefix(4) {
            facts.append("\(headline.source): \(headline.title)")
        }
        for post in posts.prefix(1) {
            facts.append("HC Andersen Capital: \(post.title)")
        }
        for event in events {
            facts.append(text("Today: \(event.event.title(locale: locale))"))
        }
        if let sectorChange {
            facts.append(text("Sector today: \(Self.signed(sectorChange, locale: locale))"))
        }
        if let indexChange {
            facts.append(text("C25 today: \(Self.signed(indexChange, locale: locale))"))
        }
        return facts
    }

    static func signed(_ percent: Double, locale: Locale) -> String {
        (percent / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(1)).locale(locale))
    }
}

struct MoveHint: View {
    let reason: MoveExplanation.Reason

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: reason.symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tint)
            Text(reason.text)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

struct MoveCard: View {
    let company: Company
    let change: Double?
    let sector: String?
    let announcements: [Announcement]
    @State private var desk = MarketDesk.shared
    @State private var news = NewsStore.shared
    @State private var summary: String?
    @Environment(\.locale) private var locale

    var body: some View {
        if let slug = company.slug {
            let explanation = MoveExplanation.make(slug: slug, change: change, sector: sector, announcements: announcements, desk: desk, news: news)
            if explanation.isNotable, let change {
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "Why is the stock moving?")
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 12) {
                            PercentChange(percent: change)
                                .font(.title3)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background((change >= 0 ? Color.green : Color.red).opacity(0.12), in: .capsule)
                            if let reason = explanation.reason {
                                Text(reason.text)
                                    .font(.headline)
                                    .lineLimit(2)
                            }
                        }
                        if let summary {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Image(systemName: "apple.intelligence")
                                    .foregroundStyle(.tint)
                                Text(verbatim: summary)
                                    .font(.subheadline)
                            }
                            .transition(.opacity)
                        }
                        ForEach(explanation.announcements.prefix(2)) { announcement in
                            NavigationLink {
                                ReportDetailView(report: announcement.report, showsImage: false)
                            } label: {
                                Evidence(symbol: announcement.kind?.symbol ?? "megaphone.fill", label: Text("Company announcement"), time: announcement.report.createdAt, title: announcement.report.title)
                            }
                            .buttonStyle(.plain)
                        }
                        if !explanation.headlines.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 8) {
                                    OutletLogos(names: explanation.outlets)
                                    Text("\(explanation.headlines.count) articles from \(explanation.outlets.count) outlets")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                                ForEach(explanation.headlines.prefix(2)) { headline in
                                    NavigationLink {
                                        ArticleView(headline: headline)
                                    } label: {
                                        Evidence(symbol: "newspaper", label: Text(verbatim: headline.source), time: headline.date, title: headline.title)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if let post = explanation.posts.first {
                            NavigationLink {
                                ReportDetailView(report: post, showsImage: false)
                            } label: {
                                Evidence(symbol: "text.bubble", label: Text(verbatim: "HCA"), time: post.createdAt, title: post.title)
                            }
                            .buttonStyle(.plain)
                        }
                        ForEach(explanation.events) { event in
                            Evidence(symbol: event.type?.hasSuffix("DIVIDEND") == true ? "banknote" : "calendar", label: Text("Today"), time: nil, title: event.event.title(locale: locale))
                        }
                        if explanation.sectorChange != nil || explanation.indexChange != nil {
                            Divider()
                            HStack(spacing: 24) {
                                if let sectorChange = explanation.sectorChange {
                                    Comparison(title: Text("Sector"), percent: sectorChange)
                                }
                                if let indexChange = explanation.indexChange {
                                    Comparison(title: Text(verbatim: "C25"), percent: indexChange)
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .panel()
                    .animation(.smooth, value: summary)
                }
                .task(id: explanation.signature) {
                    summary = await OnDeviceAI.explainMove(company: company.name, change: MoveExplanation.signed(change, locale: locale), facts: explanation.facts(locale: locale), locale: locale)
                }
            }
        }
    }
}

private struct Evidence: View {
    let symbol: String
    let label: Text
    let time: Date?
    let title: String
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 30, height: 30)
                .background(.tint.opacity(0.12), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    label
                    if let time {
                        Text(verbatim: time.formatted(.dateTime.hour().minute().locale(locale)))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                Text(verbatim: title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}

private struct Comparison: View {
    let title: Text
    let percent: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            title
                .font(.caption)
                .foregroundStyle(.secondary)
            PercentChange(percent: percent)
                .font(.subheadline)
        }
    }
}

struct OutletLogos: View {
    let names: [String]

    var body: some View {
        HStack(spacing: -6) {
            ForEach(names.prefix(4).compactMap(NewsSource.named)) { source in
                LogoTile(logo: source.logo, color: source.color)
                    .frame(width: 22, height: 22)
                    .clipShape(.circle)
                    .overlay(Circle().strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 1.5))
            }
        }
    }
}

@Generable
struct MoveSummaryDraft {
    @Guide(description: "One or two short sentences that explain the share price move, using only the given facts.")
    var text: String
}

enum OnDeviceAI {
    private static var moves: [String: String] = [:]

    static func isAvailable(locale: Locale) -> Bool {
        let model = SystemLanguageModel.default
        guard case .available = model.availability else { return false }
        return model.supportsLocale(locale)
    }

    static func explainMove(company: String, change: String, facts: [String], locale: Locale) async -> String? {
        guard facts.count > 1, isAvailable(locale: locale) else { return nil }
        let key = company + change + facts.joined()
        if let cached = moves[key] {
            return cached
        }
        let danish = locale.language.languageCode?.identifier == "da"
        let instructions = danish
            ? "Du forklarer kort, hvorfor en aktie bevæger sig. Brug kun de fakta, du får. Gæt ikke på årsager, der ikke står i faktaene. Skriv på dansk i en til to korte sætninger uden tankestreger."
            : "You briefly explain why a share price is moving. Use only the facts you are given. Do not guess at causes that are not in the facts. Write in English in one or two short sentences without dashes."
        let prompt = (danish ? "Selskab: \(company)\nKursudvikling i dag: \(change)\nFakta:\n" : "Company: \(company)\nShare price today: \(change)\nFacts:\n") + facts.map { "- " + $0 }.joined(separator: "\n")
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
        guard let response = try? await session.respond(to: prompt, generating: MoveSummaryDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.2)) else { return nil }
        let text = clean(response.content.text)
        moves[key] = text
        return text.isEmpty ? nil : text
    }

    static func clean(_ text: String) -> String {
        var text = text.replacingOccurrences(of: " \u{2014} ", with: ", ")
            .replacingOccurrences(of: "\u{2014}", with: ", ")
            .replacingOccurrences(of: " \u{2013} ", with: ", ")
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["- ", "• ", "* ", "# "] where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count))
        }
        return text
    }
}
