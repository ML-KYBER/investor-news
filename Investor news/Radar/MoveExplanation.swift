import FoundationModels
import SwiftUI

struct MoveExplanation {
    enum Reason: Equatable {
        case results, raised, lowered, guidance, announcement, exDividend, resultsDay, after(AnnouncementKind), media(Int), sector, quiet

        var isQuiet: Bool {
            self == .quiet
        }

        var symbol: String {
            switch self {
            case .results: "doc.text.magnifyingglass"
            case .raised: "arrow.up.right"
            case .lowered: "arrow.down.right"
            case .guidance: "scope"
            case .announcement: "megaphone.fill"
            case .exDividend: "banknote"
            case .resultsDay: "calendar"
            case .after(let kind): kind.symbol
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
            case .resultsDay: "Results day"
            case .after(.raised): "Day after raising its outlook"
            case .after(.lowered): "Day after lowering its outlook"
            case .after(.guidance): "Day after new guidance"
            case .after: "Day after results"
            case .media(let count): "In \(count) articles today"
            case .sector: "Moves with its sector"
            case .quiet: "Nothing new found"
            }
        }
    }

    let change: Double?
    let announcements: [Announcement]
    let earlier: [Announcement]
    let headlines: [Headline]
    let posts: [Report]
    let events: [MarketEvent]
    let sectorName: String?
    let sectorChange: Double?
    let indexChange: Double?
    let price: Double?
    let turnover: Double?
    let currency: String
    let isForeign: Bool

    private static let quietKinds: Set<AnnouncementKind> = [.buyback, .managers, .shareholder, .meeting]
    private static let tellingOrder: [AnnouncementKind] = [.raised, .lowered, .results, .guidance]

    var outlets: [String] {
        var seen = Set<String>()
        return headlines.map(\.source).filter { seen.insert($0).inserted }
    }

    var reason: Reason? {
        if let kind = Self.telling(in: announcements) {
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
        if let change, change < 0, events.contains(where: \.event.isDividend) {
            return .exDividend
        }
        if events.contains(where: { $0.type?.hasSuffix("REPORT") == true }) {
            return .resultsDay
        }
        if !headlines.isEmpty {
            return .media(headlines.count)
        }
        if let kind = Self.telling(in: earlier) {
            return .after(kind)
        }
        if let change, let sectorChange, abs(sectorChange) >= 1, change * sectorChange > 0, abs(change) <= 2.5 * abs(sectorChange) {
            return .sector
        }
        if let change, abs(change) >= 3, !isForeign {
            return .quiet
        }
        return nil
    }

    var cardReason: Reason {
        reason ?? .quiet
    }

    var isNotable: Bool {
        guard let change, !isForeign || reason != nil else { return false }
        return abs(change) >= 1.5 || announcements.contains(where: \.isTelling)
    }

    var source: Announcement? {
        announcements.first ?? earlier.first
    }

    private static func telling(in announcements: [Announcement]) -> AnnouncementKind? {
        let kinds = Set(announcements.compactMap(\.kind))
        return tellingOrder.first(where: kinds.contains)
    }

    static func make(slug: String, change: Double?, sector: String?, announcements: [Announcement] = [], priceData: CompanyProfile.Instrument.PriceData? = nil, desk: MarketDesk, news: NewsStore, language: String, now: Date = .now) -> MoveExplanation {
        let start = TradingDay.reasonStart(now: now)
        let earlierStart = TradingDay.earlierReasonStart(now: now)
        var seen = Set<String>()
        let all = (announcements + desk.announcements.filter { $0.report.companies?.contains { $0.slug == slug } == true })
            .filter { $0.report.createdAt > earlierStart && seen.insert($0.id).inserted }
            .preferring(language)
            .sorted { $0.report.createdAt > $1.report.createdAt }
        let own = all.filter { $0.report.createdAt > start && $0.kind.map { !quietKinds.contains($0) } != false }
        let earlier = all.filter { $0.report.createdAt <= start && $0.isTelling }
        let dayAgo = now.addingTimeInterval(-86_400)
        let headlines = news.danish.filter { $0.date > dayAgo && $0.companies.contains(slug) }.sorted { $0.date > $1.date }
        let posts = news.comments.items.filter { $0.createdAt > start && $0.companies?.contains { $0.slug == slug } == true }
        let events = desk.dayEvents.filter { $0.company?.slug == slug }
        let stock = MediaBarometer.stocks(desk.stocks)[slug]
        let isForeign = !desk.stocks.isEmpty && stock == nil
        var weighted = 0.0
        var total = 0.0
        var count = 0
        if let sector, !isForeign {
            for other in desk.stocks where other.sector == sector && other.company?.slug != slug {
                guard let move = other.priceData?.diff1dPercentage, let cap = other.priceData?.marketCap, cap > 0 else { continue }
                weighted += move * cap
                total += cap
                count += 1
            }
        }
        return MoveExplanation(
            change: change,
            announcements: own,
            earlier: earlier,
            headlines: headlines,
            posts: posts,
            events: events,
            sectorName: sector,
            sectorChange: count >= 2 && total > 0 ? weighted / total : nil,
            indexChange: isForeign ? nil : desk.indexes.first { $0.symbol == "OMXC25" }?.priceData?.diff1dprc,
            price: priceData?.lastPrice ?? stock?.priceData?.lastPrice,
            turnover: isForeign ? nil : priceData?.dailyTurnover ?? stock?.priceData?.dailyTurnover,
            currency: priceData?.tradeCurrency ?? stock?.currency ?? "DKK",
            isForeign: isForeign
        )
    }

    static func reason(for stock: DanishStock, desk: MarketDesk, news: NewsStore, language: String) -> Reason? {
        guard let slug = stock.company?.slug else { return nil }
        return make(slug: slug, change: stock.priceData?.diff1dPercentage, sector: stock.sector, desk: desk, news: news, language: language).reason
    }

    func context(name: String, locale: Locale) -> String? {
        let L = Localizer(locale: locale)
        switch cardReason {
        case .results, .raised, .lowered, .guidance, .announcement, .sector:
            return nil
        case .exDividend:
            guard let dividend = events.first(where: \.event.isDividend)?.dividend, dividend > 0, let price, price > 0 else { return relation(locale: locale) }
            let share = CompanyFormat.percent(dividend / (price + dividend) * 100, locale: locale)
            return L("The dividend of \(CompanyFormat.money(dividend, currency: currency, locale: locale)) is \(share) of the share price.")
        case .resultsDay:
            return L("\(name) reports today. The announcement is not in the feed yet.")
        case .quiet:
            return [L("No announcements, articles or HCA posts on \(name) that explain the move."), relation(locale: locale)].compactMap { $0 }.joined(separator: " ")
        case .after, .media:
            return relation(locale: locale)
        }
    }

    private func relation(locale: Locale) -> String? {
        guard let change, abs(change) >= 0.3 else { return nil }
        let L = Localizer(locale: locale)
        var refs: [(isSector: Bool, value: Double)] = []
        if let sectorChange {
            refs.append((true, sectorChange))
        }
        if let indexChange {
            refs.append((false, indexChange))
        }
        let moving = refs.filter { abs($0.value) >= 0.3 }
        guard !moving.isEmpty else { return nil }
        let sector = moving.contains { $0.isSector }
        let index = moving.contains { !$0.isSector }
        let against = moving.allSatisfy { $0.value * change < 0 }
        let with = moving.allSatisfy { $0.value * change > 0 }
        let farLess = with && moving.allSatisfy { abs(change) >= 2.5 * abs($0.value) }
        switch (against, with, farLess, sector, index) {
        case (true, _, _, true, true): return L("The share moves against its sector and C25.")
        case (true, _, _, true, false): return L("The share moves against its sector.")
        case (true, _, _, false, true): return L("The share moves against C25.")
        case (_, true, true, true, true): return L("The sector and C25 move the same way, but far less.")
        case (_, true, true, true, false): return L("The sector moves the same way, but far less.")
        case (_, true, true, false, true): return L("C25 moves the same way, but far less.")
        case (_, true, false, true, true): return L("The share moves with its sector and C25.")
        case (_, true, false, true, false): return L("The share moves with its sector.")
        case (_, true, false, false, true): return L("The share moves with C25.")
        default: return nil
        }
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
    var priceData: CompanyProfile.Instrument.PriceData?
    @State private var desk = MarketDesk.shared
    @State private var news = NewsStore.shared
    @State private var points: [String]?
    @State private var isWriting = false
    @Environment(\.locale) private var locale

    var body: some View {
        if let slug = company.slug {
            let explanation = MoveExplanation.make(slug: slug, change: change, sector: sector, announcements: announcements, priceData: priceData, desk: desk, news: news, language: locale.language.languageCode?.identifier ?? "da")
            if explanation.isNotable, let change {
                let reason = explanation.cardReason
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "Why is the stock moving?")
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 12) {
                            PercentChange(percent: change)
                                .font(.title3)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background((change >= 0 ? Color.green : Color.red).opacity(0.12), in: .capsule)
                            Text(reason.text)
                                .font(.headline)
                                .lineLimit(2)
                        }
                        if let context = explanation.context(name: company.name, locale: locale) {
                            Text(verbatim: context)
                                .font(.subheadline)
                        }
                        if isWriting, points == nil {
                            AIProgress(step: 1, steps: 1)
                                .font(.caption)
                        }
                        if let points, !points.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 6) {
                                    Image(systemName: "apple.intelligence")
                                        .foregroundStyle(.tint)
                                    Text("In short")
                                        .fontWeight(.semibold)
                                }
                                .font(.caption)
                                ForEach(points.prefix(2), id: \.self) { point in
                                    HStack(alignment: .top, spacing: 10) {
                                        Circle()
                                            .fill(.tint)
                                            .frame(width: 5, height: 5)
                                            .padding(.top, 7)
                                        Text(verbatim: point)
                                            .font(.subheadline)
                                    }
                                }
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
                        if explanation.announcements.isEmpty, let announcement = explanation.earlier.first {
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
                                    if explanation.headlines.contains(where: \.isSample) {
                                        Spacer(minLength: 0)
                                        DemoBadge()
                                    }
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
                            Evidence(symbol: event.event.isDividend ? "banknote" : "calendar", label: Text("Today"), time: nil, title: event.event.title(locale: locale))
                        }
                        if explanation.sectorChange != nil || explanation.indexChange != nil || explanation.turnover != nil {
                            Divider()
                            HStack(alignment: .top, spacing: 24) {
                                if let sectorChange = explanation.sectorChange {
                                    Comparison(title: explanation.sectorName.map { Text(LocalizedStringResource(String.LocalizationValue($0))) } ?? Text("Sector"), percent: sectorChange)
                                }
                                if let indexChange = explanation.indexChange {
                                    Comparison(title: Text(verbatim: "C25"), percent: indexChange)
                                }
                                if let turnover = explanation.turnover, turnover > 0 {
                                    Figure(title: Text("Turnover"), value: CompanyFormat.compactMoney(turnover, currency: explanation.currency, locale: locale))
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .panel()
                    .animation(.smooth, value: points)
                }
                .task(id: explanation.source?.id) {
                    points = nil
                    guard let announcement = explanation.source, let html = announcement.report.htmlBody, OnDeviceAI.isAvailable(locale: locale) else { return }
                    isWriting = TextSummary.cachedKeyPoints(id: "digest-" + announcement.id, locale: locale) == nil
                    points = await TextSummary.keyPoints(id: "digest-" + announcement.id, title: announcement.report.title, text: html.htmlPlainText, locale: locale)
                    isWriting = false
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
                        Text(verbatim: BriefingFormat.when(time, locale: locale))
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
                .lineLimit(1)
            PercentChange(percent: percent)
                .font(.subheadline)
        }
    }
}

private struct Figure: View {
    let title: Text
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            title
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(verbatim: value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
    }
}

struct OutletLogos: View {
    let names: [String]

    var body: some View {
        HStack(spacing: -6) {
            ForEach(names.prefix(4).compactMap(NewsSource.named)) { source in
                LogoTile(name: source.name, color: source.color)
                    .frame(width: 22, height: 22)
                    .clipShape(.circle)
                    .overlay(Circle().strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 1.5))
            }
        }
    }
}

enum OnDeviceAI {
    static func isAvailable(locale: Locale) -> Bool {
        let model = SystemLanguageModel.default
        guard case .available = model.availability else { return false }
        return model.supportsLocale(locale)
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
