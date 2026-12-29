import Foundation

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

    static func make(slug: String, change: Double?, sector: String?, announcements: [Announcement], headlines: [Headline], posts: [Report], events: [MarketEvent], stocks: [DanishStock], indexChange: Double?, priceData: CompanyProfile.Instrument.PriceData? = nil, language: String, now: Date = .now) -> MoveExplanation {
        let start = TradingDay.reasonStart(now: now)
        let earlierStart = TradingDay.earlierReasonStart(now: now)
        var seen = Set<String>()
        let all = announcements
            .filter { $0.report.createdAt > earlierStart && seen.insert($0.id).inserted }
            .preferring(language)
            .sorted { $0.report.createdAt > $1.report.createdAt }
        let own = all.filter { $0.report.createdAt > start && $0.kind.map { !quietKinds.contains($0) } != false }
        let earlier = all.filter { $0.report.createdAt <= start && $0.isTelling }
        let dayAgo = now.addingTimeInterval(-86_400)
        let headlines = headlines.filter { $0.date > dayAgo && $0.companies.contains(slug) }.sorted { $0.date > $1.date }
        let posts = posts.filter { $0.createdAt > start && $0.companies?.contains { $0.slug == slug } == true }
        let events = events.filter { $0.company?.slug == slug }
        let stock = MediaBarometer.stocks(stocks)[slug]
        let isForeign = !stocks.isEmpty && stock == nil
        var weighted = 0.0
        var total = 0.0
        var count = 0
        if let sector, !isForeign {
            for other in stocks where other.sector == sector && other.company?.slug != slug {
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
            indexChange: isForeign ? nil : indexChange,
            price: priceData?.lastPrice ?? stock?.priceData?.lastPrice,
            turnover: isForeign ? nil : priceData?.dailyTurnover ?? stock?.priceData?.dailyTurnover,
            currency: priceData?.tradeCurrency ?? stock?.currency ?? "DKK",
            isForeign: isForeign
        )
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
