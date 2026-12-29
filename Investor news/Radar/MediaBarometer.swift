import Charts
import SwiftUI

struct MediaBuzz: Identifiable {
    let slug: String
    let recent: [Headline]
    let week: [Headline]
    let average: Double

    var id: String {
        slug
    }

    var outlets: Int {
        Set(recent.map(\.source)).count
    }

    var isUnusual: Bool {
        recent.count >= 3 && Double(recent.count) >= 3 * max(average, 0.5)
    }
}

enum MediaBarometer {
    static func buzz(_ headlines: [Headline], now: Date = .now) -> [MediaBuzz] {
        let dayAgo = now.addingTimeInterval(-86_400)
        let weekAgo = now.addingTimeInterval(-7 * 86_400)
        var bySlug: [String: [Headline]] = [:]
        for headline in headlines where headline.date > weekAgo {
            for slug in headline.companies {
                bySlug[slug, default: []].append(headline)
            }
        }
        return bySlug.map { slug, items in
            let sorted = items.sorted { $0.date > $1.date }
            let recent = sorted.filter { $0.date > dayAgo }
            return MediaBuzz(slug: slug, recent: recent, week: sorted, average: Double(sorted.count - recent.count) / 6)
        }
        .sorted { ($0.recent.count, $0.week.count, $1.slug) > ($1.recent.count, $1.week.count, $0.slug) }
    }

    static func mentions(of slug: String, in headlines: [Headline]) -> [Headline] {
        headlines.filter { $0.companies.contains(slug) }.sorted { $0.date > $1.date }
    }

    static func stocks(_ stocks: [DanishStock]) -> [String: DanishStock] {
        var best: [String: DanishStock] = [:]
        for stock in stocks {
            guard let slug = stock.company?.slug else { continue }
            if let current = best[slug], (current.priceData?.dailyTurnover ?? 0) >= (stock.priceData?.dailyTurnover ?? 0) {
                continue
            }
            best[slug] = stock
        }
        return best
    }
}

struct MediaBarometerSection: View {
    @Environment(MarketDesk.self) private var desk
    @State private var news = NewsStore.shared

    var body: some View {
        let stocks = MediaBarometer.stocks(desk.stocks)
        let top = Array(MediaBarometer.buzz(news.danish).filter { !$0.recent.isEmpty && stocks[$0.slug] != nil }.prefix(5))
        if !top.isEmpty {
            let scale = Double(top.map(\.recent.count).max() ?? 1)
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Media barometer", isSample: news.isSample) {
                    MediaBarometerView()
                }
                BarRows(items: top) { buzz in
                    if let stock = stocks[buzz.slug] {
                        BuzzRow(buzz: buzz, stock: stock)
                            .modifier(DataBar(ratio: Double(buzz.recent.count) / scale, color: .accentColor))
                    }
                }
                Text("Articles about listed companies in your Danish news sources over the last 24 hours.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }
}

private struct BuzzRow: View {
    let buzz: MediaBuzz
    let stock: DanishStock
    var count: Int?

    var body: some View {
        NavigationLink {
            if let company = stock.company {
                CompanyView(company: company.summary.company)
            }
        } label: {
            HStack(spacing: 12) {
                CompanyAvatar(company: Company(name: stock.title, slug: stock.company?.slug, squareLogoUrl: stock.company?.squareLogoUrl), size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: stock.title)
                        .font(.headline)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        if let count {
                            Text("\(count) articles in 7 days")
                        } else {
                            Text("\(buzz.recent.count) articles from \(buzz.outlets) outlets")
                        }
                        if buzz.isUnusual && count == nil {
                            Image(systemName: "flame.fill")
                                .foregroundStyle(.orange)
                                .accessibilityLabel(Text("Unusually much coverage"))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                Spacer(minLength: 8)
                if let change = stock.priceData?.diff1dPercentage {
                    PercentChange(percent: change)
                        .font(.subheadline)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct MediaBarometerView: View {
    @State private var desk = MarketDesk.shared
    @State private var news = NewsStore.shared

    var body: some View {
        let stocks = MediaBarometer.stocks(desk.stocks)
        let ranked = MediaBarometer.buzz(news.danish).filter { stocks[$0.slug] != nil }
        let recent = ranked.filter { !$0.recent.isEmpty }
        let mentioned = Set(recent.map(\.slug))
        let silent = stocks.values.filter { stock in
            guard let change = stock.priceData?.diff1dPercentage, abs(change) >= 3, let slug = stock.company?.slug, (stock.priceData?.dailyTurnover ?? 0) >= 1_000_000 else { return false }
            return !mentioned.contains(slug) && desk.reason(for: stock) == nil
        }
        .sorted { abs($0.priceData?.diff1dPercentage ?? 0) > abs($1.priceData?.diff1dPercentage ?? 0) }
        let calm = recent.filter { buzz in buzz.recent.count >= 5 && abs(stocks[buzz.slug]?.priceData?.diff1dPercentage ?? 0) < 0.5 }
        let week = Array(ranked.sorted { $0.week.count > $1.week.count }.prefix(10))

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 36) {
                Text("How much the Danish media write about each listed company, counted in your news sources. Compare it with the share price to spot moves without news and news without moves.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                if !recent.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Coverage and share price", isSample: news.isSample)
                        BuzzChart(items: Array(recent.prefix(30)), stocks: stocks)
                            .panel()
                    }
                    rows("Most talked about", Array(recent.prefix(20)), stocks: stocks)
                }
                if !silent.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Moving without news")
                        BarRows(items: Array(silent.prefix(10))) { stock in
                            StockRow(stock: stock)
                                .padding(.vertical, 9)
                                .padding(.horizontal, 10)
                        }
                    }
                }
                if !calm.isEmpty {
                    rows("Much coverage, calm share price", calm, stocks: stocks)
                }
                if !week.isEmpty {
                    let scale = Double(week.first?.week.count ?? 1)
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Last 7 days")
                        BarRows(items: week) { buzz in
                            if let stock = stocks[buzz.slug] {
                                BuzzRow(buzz: buzz, stock: stock, count: buzz.week.count)
                                    .modifier(DataBar(ratio: Double(buzz.week.count) / scale, color: .accentColor))
                            }
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if ranked.isEmpty {
                ContentUnavailableView("No coverage yet", systemImage: "newspaper", description: Text("The barometer fills up as the news loads."))
            }
        }
        .pageTitle(Text("Media barometer"))
        .task {
            await news.refreshIfStale()
        }
    }

    private func rows(_ title: LocalizedStringKey, _ items: [MediaBuzz], stocks: [String: DanishStock]) -> some View {
        let scale = Double(items.map(\.recent.count).max() ?? 1)
        return VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: title)
            BarRows(items: items) { buzz in
                if let stock = stocks[buzz.slug] {
                    BuzzRow(buzz: buzz, stock: stock)
                        .modifier(DataBar(ratio: Double(buzz.recent.count) / scale, color: .accentColor))
                }
            }
        }
    }
}

private struct BuzzPoint: Identifiable {
    let id: String
    let name: String
    let count: Int
    let change: Double
    let isLabelled: Bool
}

private struct BuzzChart: View {
    let items: [MediaBuzz]
    let stocks: [String: DanishStock]
    @Environment(\.locale) private var locale

    var body: some View {
        let points = items.compactMap { buzz -> BuzzPoint? in
            guard let stock = stocks[buzz.slug], let change = stock.priceData?.diff1dPercentage else { return nil }
            return BuzzPoint(id: buzz.slug, name: stock.title, count: buzz.recent.count, change: change, isLabelled: false)
        }
        let labelled = Set(points.sorted { $0.count > $1.count }.prefix(4).map(\.id) + points.filter { abs($0.change) >= 3 }.map(\.id))
        Chart {
            RuleMark(y: .value("Zero", 0))
                .foregroundStyle(.secondary.opacity(0.4))
            ForEach(points) { point in
                PointMark(x: .value("Articles", point.count), y: .value("Today", point.change))
                    .foregroundStyle(point.change >= 0 ? Color.green : Color.red)
                    .symbolSize(70)
                    .annotation(position: .top, spacing: 4) {
                        if labelled.contains(point.id) {
                            Text(verbatim: point.name)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(maxWidth: 90)
                        }
                    }
            }
        }
        .chartXAxisLabel("Articles in the last 24 hours")
        .chartYAxisLabel("Share price today")
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(verbatim: (number / 100).formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                    }
                }
            }
        }
        .frame(height: 280)
    }
}

struct CompanyMediaSection: View {
    let company: Company
    @State private var news = NewsStore.shared

    var body: some View {
        if let slug = company.slug {
            let mentions = MediaBarometer.mentions(of: slug, in: news.danish)
            if !mentions.isEmpty {
                let recent = mentions.filter { $0.date.timeIntervalSinceNow > -86_400 }
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "In the media", isSample: news.isSample) {
                        MediaMentionsPage(company: company, mentions: mentions)
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .bottom, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(recent.count) articles from \(Set(recent.map(\.source)).count) outlets")
                                    .font(.headline)
                                Text("Last 24 hours, with the past week beside it")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            MediaDays(mentions: mentions)
                                .frame(width: 112, height: 44)
                        }
                        Divider()
                        DividedRows(items: Array(mentions.prefix(3))) { headline in
                            MentionRow(headline: headline)
                        }
                    }
                    .panel()
                }
            }
        }
    }
}

struct MediaDays: View {
    let mentions: [Headline]

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let days = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        let counts = Dictionary(grouping: mentions) { calendar.startOfDay(for: $0.date) }.mapValues(\.count)
        Chart(days, id: \.self) { day in
            BarMark(x: .value("Day", day, unit: .day), y: .value("Articles", counts[day] ?? 0))
                .foregroundStyle(day == today ? Color.accentColor : Color.secondary.opacity(0.35))
                .cornerRadius(3)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityHidden(true)
    }
}

struct MentionRow: View {
    let headline: Headline
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            ArticleView(headline: headline)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                if let source = NewsSource.named(headline.source) {
                    LogoTile(name: source.name, color: source.color)
                        .frame(width: 30, height: 30)
                        .clipShape(.rect(cornerRadius: 8))
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: headline.source)
                            .fontWeight(.semibold)
                        Text(verbatim: time)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    Text(verbatim: headline.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var time: String {
        let style: Date.FormatStyle = Calendar.current.isDateInToday(headline.date) ? .dateTime.hour().minute() : .dateTime.weekday(.abbreviated).hour().minute()
        return headline.date.formatted(style.locale(locale))
    }
}

struct MediaMentionsPage: View {
    let company: Company
    let mentions: [Headline]
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                CompanyContextHeader(company: company)
                if mentions.contains(where: \.isSample) {
                    DemoBadge()
                }
                ForEach(Browse.groups(mentions, by: .day, date: \.date), id: \.start) { group in
                    VStack(alignment: .leading, spacing: 14) {
                        GroupHeading(title: Text(verbatim: Browse.day(group.start, locale: locale)))
                        DividedRows(items: group.items) { headline in
                            MentionRow(headline: headline)
                        }
                        .panel()
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("In the media"))
    }
}
