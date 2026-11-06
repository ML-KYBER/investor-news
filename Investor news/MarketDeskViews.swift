import Charts
import SwiftUI

enum StockSegment: String, CaseIterable, Identifiable {
    case all, large, mid, small, firstNorth

    var id: String { rawValue }

    var title: Text {
        switch self {
        case .all: Text("All")
        case .large: Text("Large cap")
        case .mid: Text("Mid cap")
        case .small: Text("Small cap")
        case .firstNorth: Text(verbatim: "First North")
        }
    }

    func filter(_ stocks: [DanishStock]) -> [DanishStock] {
        switch self {
        case .all: stocks
        case .large: stocks.filter { $0.segment == "LARGE_CAP" }
        case .mid: stocks.filter { $0.segment == "MID_CAP" }
        case .small: stocks.filter { $0.segment == "SMALL_CAP" }
        case .firstNorth: stocks.filter(\.isFirstNorth)
        }
    }
}

enum StockValue {
    case change, turnover, marketCap, metric(ScreenerMetric)
}

enum StockRanking: String, CaseIterable, Identifiable {
    case gainers, losers, mostTraded, largest

    var id: String { rawValue }

    static let movers: [StockRanking] = [.gainers, .losers, .mostTraded]

    var title: LocalizedStringKey {
        switch self {
        case .gainers: "Gainers"
        case .losers: "Losers"
        case .mostTraded: "Most traded"
        case .largest: "Largest"
        }
    }

    var value: StockValue {
        switch self {
        case .gainers, .losers: .change
        case .mostTraded: .turnover
        case .largest: .marketCap
        }
    }

    func sorted(_ stocks: [DanishStock]) -> [DanishStock] {
        switch self {
        case .gainers:
            stocks.filter { $0.priceData?.diff1dPercentage != nil }.sorted { ($0.priceData?.diff1dPercentage ?? 0) > ($1.priceData?.diff1dPercentage ?? 0) }
        case .losers:
            stocks.filter { $0.priceData?.diff1dPercentage != nil }.sorted { ($0.priceData?.diff1dPercentage ?? 0) < ($1.priceData?.diff1dPercentage ?? 0) }
        case .mostTraded:
            stocks.filter { ($0.priceData?.dailyTurnover ?? 0) > 0 }.sorted { ($0.priceData?.dailyTurnover ?? 0) > ($1.priceData?.dailyTurnover ?? 0) }
        case .largest:
            stocks.sorted { ($0.priceData?.marketCap ?? 0) > ($1.priceData?.marketCap ?? 0) }
        }
    }
}

enum ScreenerMetric: String, CaseIterable, Identifiable {
    case marketCap, priceToEarnings, dividendYield, priceToSales, ebitMargin, today, month, year

    var id: String { rawValue }

    var title: Text {
        switch self {
        case .marketCap: Text("Market cap")
        case .priceToEarnings: Text(verbatim: "P/E")
        case .dividendYield: Text("Dividend yield")
        case .priceToSales: Text(verbatim: "P/S")
        case .ebitMargin: Text("EBIT margin")
        case .today: Text("Today")
        case .month: Text("1 month")
        case .year: Text("1 year")
        }
    }

    var startsDescending: Bool {
        switch self {
        case .priceToEarnings, .priceToSales: false
        default: true
        }
    }

    var isReturn: Bool {
        switch self {
        case .today, .month, .year: true
        default: false
        }
    }

    func value(_ stock: DanishStock) -> Double? {
        switch self {
        case .marketCap: stock.priceData?.marketCap
        case .priceToEarnings: stock.priceToEarnings
        case .dividendYield: stock.dividendYield
        case .priceToSales: stock.priceToSales
        case .ebitMargin: stock.ebitMargin
        case .today: stock.priceData?.diff1dPercentage
        case .month: stock.priceData?.diff1mPercentage
        case .year: stock.priceData?.diff1yPercentage
        }
    }

    func format(_ value: Double, locale: Locale) -> String {
        switch self {
        case .marketCap: MarketFormat.compact(value, locale: locale)
        case .priceToEarnings, .priceToSales: value.formatted(.number.precision(.fractionLength(1)).locale(locale))
        case .dividendYield, .ebitMargin: (value / 100).formatted(.percent.precision(.fractionLength(1)).locale(locale))
        case .today, .month, .year: (value / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(1)).locale(locale))
        }
    }
}

enum MarketFormat {
    static func compact(_ value: Double, locale: Locale) -> String {
        value.formatted(.currency(code: "DKK").notation(.compactName).precision(.significantDigits(3)).locale(locale))
    }

    static func percent(_ value: Double, locale: Locale, digits: Int = 2) -> String {
        (value / 100).formatted(.percent.precision(.fractionLength(digits)).locale(locale))
    }

    static func moment(_ date: Date, locale: Locale) -> String {
        if Calendar.current.isDateInToday(date) {
            return date.formatted(.dateTime.hour().minute().locale(locale))
        }
        return date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(locale))
    }
}

struct SectorSummary: Identifiable {
    let name: String
    let change: Double
    let count: Int
    let marketCap: Double

    var id: String { name }

    static func make(from stocks: [DanishStock]) -> [SectorSummary] {
        Dictionary(grouping: stocks.filter { $0.sector != nil }) { $0.sector ?? "" }
            .map { name, members in
                let weighted = members.compactMap { stock -> (Double, Double)? in
                    guard let cap = stock.priceData?.marketCap, let change = stock.priceData?.diff1dPercentage else { return nil }
                    return (cap, change)
                }
                let total = weighted.reduce(0) { $0 + $1.0 }
                let change = total > 0 ? weighted.reduce(0) { $0 + $1.0 * $1.1 } / total : 0
                return SectorSummary(name: name, change: change, count: members.count, marketCap: total)
            }
            .sorted { $0.marketCap > $1.marketCap }
    }
}

struct SegmentChips: View {
    @Binding var segment: StockSegment

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(StockSegment.allCases) { entry in
                    Chip(title: entry.title, isOn: segment == entry) {
                        withAnimation(.snappy) {
                            segment = entry
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

struct StockRow: View {
    let stock: DanishStock
    var value: StockValue = .change
    @Environment(\.locale) private var locale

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
                    if let price = stock.priceData?.lastPrice {
                        Text(price.formatted(.currency(code: stock.currency).locale(locale)))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                trailing
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(stock.company?.slug == nil)
    }

    @ViewBuilder
    private var trailing: some View {
        switch value {
        case .change:
            if let change = stock.priceData?.diff1dPercentage {
                PercentChange(percent: change)
                    .font(.subheadline)
            }
        case .turnover:
            figure(stock.priceData?.dailyTurnover)
        case .marketCap:
            figure(stock.priceData?.marketCap)
        case .metric(let metric):
            if let number = metric.value(stock) {
                if metric.isReturn {
                    PercentChange(percent: number)
                        .font(.subheadline)
                } else {
                    Text(metric.format(number, locale: locale))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
            }
        }
    }

    private func figure(_ amount: Double?) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            if let amount {
                Text(MarketFormat.compact(amount, locale: locale))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            if let change = stock.priceData?.diff1dPercentage {
                PercentChange(percent: change)
                    .font(.caption)
            }
        }
    }
}

struct Sparkline: View {
    let points: [MarketIndex.Point]
    let isUp: Bool

    var body: some View {
        let values = points.map(\.value)
        if points.count > 1, let low = values.min(), let high = values.max() {
            let color: Color = isUp ? .green : .red
            Chart(points) { point in
                AreaMark(x: .value("Time", point.date), yStart: .value("Value", low), yEnd: .value("Value", point.value))
                    .foregroundStyle(LinearGradient(colors: [color.opacity(0.22), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Time", point.date), y: .value("Value", point.value))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .chartYScale(domain: low...max(high, low + 0.001))
            .accessibilityHidden(true)
        } else {
            Color.clear
        }
    }
}

struct SectorTile: View {
    let sector: SectorSummary
    @Environment(\.locale) private var locale

    var body: some View {
        let strength = min(abs(sector.change) / 2.5, 1)
        let tint: Color = sector.change >= 0 ? .green : .red
        VStack(alignment: .leading, spacing: 6) {
            Text(LocalizedStringKey(sector.name))
                .font(.subheadline.weight(.semibold))
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
            HStack(alignment: .firstTextBaseline) {
                Text((sector.change / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale)))
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(tint)
                Spacer(minLength: 4)
                Text("\(sector.count) stocks")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.06 + 0.22 * strength), in: .rect(cornerRadius: 20))
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
        .contentShape(.rect)
    }
}

struct MoversView: View {
    @State var ranking: StockRanking
    @State var segment: StockSegment
    @Environment(MarketDesk.self) private var desk

    var body: some View {
        let pool = segment.filter(desk.stocks)
        let list = Array(ranking.sorted(pool).prefix(60))
        let scale = list.map { ranking.magnitude($0) }.max() ?? 0
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Movers", selection: $ranking) {
                    ForEach(StockRanking.allCases) { entry in
                        Text(entry.title)
                            .tag(entry)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
                SegmentChips(segment: $segment)
                BreadthBar(stocks: pool)
                if !list.isEmpty {
                    BarRows(items: list) { stock in
                        StockRow(stock: stock, value: ranking.value)
                            .modifier(DataBar(ratio: scale > 0 ? ranking.magnitude(stock) / scale : 0, color: ranking.barColor(stock)))
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if desk.stocks.isEmpty {
                ProgressView()
            }
        }
        .pageTitle(Text("Today's movers"))
        .refreshable {
            await desk.reloadStocks()
        }
        .task {
            if desk.stocks.isEmpty {
                await desk.reloadStocks()
            }
        }
    }
}

struct SectorView: View {
    let sector: String
    @Environment(MarketDesk.self) private var desk

    var body: some View {
        let members = desk.stocks.filter { $0.sector == sector }
        let summary = SectorSummary.make(from: members).first
        let mapped = members
            .filter { ($0.priceData?.marketCap ?? 0) > 0 }
            .sorted { ($0.priceData?.marketCap ?? 0) > ($1.priceData?.marketCap ?? 0) }
        let ranked = StockRanking.gainers.sorted(members)
        let scale = ranked.map { abs($0.priceData?.diff1dPercentage ?? 0) }.max() ?? 0
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let summary {
                    SectorTile(sector: summary)
                }
                if !mapped.isEmpty {
                    StockMap(stocks: mapped)
                        .frame(height: mapped.count > 1 ? 340 : 140)
                }
                if !ranked.isEmpty {
                    GroupHeading(title: Text("Stocks"))
                        .padding(.top, 12)
                    BarRows(items: ranked) { stock in
                        let change = stock.priceData?.diff1dPercentage ?? 0
                        StockRow(stock: stock)
                            .modifier(DataBar(ratio: scale > 0 ? abs(change) / scale : 0, color: change >= 0 ? .green : .red))
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text(LocalizedStringKey(sector)))
        .refreshable {
            await desk.reloadStocks()
        }
    }
}

struct ScreenerView: View {
    @Environment(MarketDesk.self) private var desk
    @State private var metric = ScreenerMetric.marketCap
    @State private var isDescending = true
    @State private var segment = StockSegment.all
    @State private var sector: String?

    var body: some View {
        let sectors = Array(Set(desk.stocks.compactMap(\.sector))).sorted()
        let ranked = segment.filter(desk.stocks)
            .filter { sector == nil || $0.sector == sector }
            .compactMap { stock in metric.value(stock).map { (stock, $0) } }
            .sorted { isDescending ? $0.1 > $1.1 : $0.1 < $1.1 }
            .map { $0.0 }
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                filter("Sort by") {
                    ForEach(ScreenerMetric.allCases) { entry in
                        Chip(title: entry.title, symbol: metric == entry ? (isDescending ? "arrow.down" : "arrow.up") : nil, isOn: metric == entry) {
                            withAnimation(.snappy) {
                                if metric == entry {
                                    isDescending.toggle()
                                } else {
                                    metric = entry
                                    isDescending = entry.startsDescending
                                }
                            }
                        }
                    }
                }
                filter("Segment") {
                    ForEach(StockSegment.allCases) { entry in
                        Chip(title: entry.title, isOn: segment == entry) {
                            withAnimation(.snappy) {
                                segment = entry
                            }
                        }
                    }
                }
                filter("Sector") {
                    Chip(title: Text("All sectors"), isOn: sector == nil) {
                        withAnimation(.snappy) {
                            sector = nil
                        }
                    }
                    ForEach(sectors, id: \.self) { entry in
                        Chip(title: Text(LocalizedStringKey(entry)), isOn: sector == entry) {
                            withAnimation(.snappy) {
                                sector = entry
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(ranked.count) stocks")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                    if !ranked.isEmpty {
                        DividedRows(items: ranked) { stock in
                            StockRow(stock: stock, value: .metric(metric))
                        }
                        .panel()
                    }
                }
                Text("Key figures from the latest reported year via Inderes. P/E, P/S and dividend yield use today's price.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if desk.stocks.isEmpty {
                ProgressView()
            }
        }
        .pageTitle(Text("Screener"))
        .refreshable {
            await desk.reloadStocks()
        }
        .task {
            if desk.stocks.isEmpty {
                await desk.reloadStocks()
            }
        }
    }

    private func filter<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    content()
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }
}

struct ShortsView: View {
    @Environment(MarketDesk.self) private var desk

    var body: some View {
        let top = desk.shorts.compactMap(\.shortInterest).max() ?? 1
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Disclosed net short positions of 0.5 % or more, reported to the Danish FSA.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                if !desk.shorts.isEmpty {
                    BarRows(items: desk.shorts) { stock in
                        ShortRow(stock: stock)
                            .modifier(DataBar(ratio: (stock.shortInterest ?? 0) / top, color: .red))
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if desk.shorts.isEmpty {
                ProgressView()
            }
        }
        .pageTitle(Text("Short positions"))
        .refreshable {
            await desk.reloadShorts()
        }
        .task {
            if desk.shorts.isEmpty {
                await desk.reloadShorts()
            }
        }
    }
}

private struct ShortRow: View {
    let stock: ShortedStock
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            ShortDetailView(stock: stock)
        } label: {
            HStack(spacing: 12) {
                CompanyAvatar(company: Company(name: stock.title, slug: stock.company?.slug, squareLogoUrl: stock.company?.squareLogoUrl), size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: stock.title)
                        .font(.headline)
                        .lineLimit(1)
                    Text("\(stock.positions.count) position holders")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(MarketFormat.percent(stock.shortInterest ?? 0, locale: locale))
                    .font(.headline)
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct ShortDetailView: View {
    let stock: ShortedStock
    @State private var history: [ShortPoint] = []
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(spacing: 16) {
                    CompanyAvatar(company: Company(name: stock.title, slug: stock.company?.slug, squareLogoUrl: stock.company?.squareLogoUrl), size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(MarketFormat.percent(stock.shortInterest ?? 0, locale: locale))
                            .font(.largeTitle.weight(.bold))
                            .monospacedDigit()
                        Text("Shorted in disclosed positions")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 4)

                let points = history.filter { $0.day != nil }
                if points.count > 1 {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Last 12 months")
                        Chart(points) { point in
                            AreaMark(x: .value("Date", point.day ?? .now), y: .value("Short", point.totalShortPercent))
                                .interpolationMethod(.stepEnd)
                                .foregroundStyle(LinearGradient(colors: [Color.red.opacity(0.2), Color.red.opacity(0)], startPoint: .top, endPoint: .bottom))
                            LineMark(x: .value("Date", point.day ?? .now), y: .value("Short", point.totalShortPercent))
                                .interpolationMethod(.stepEnd)
                                .foregroundStyle(.red)
                                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        }
                        .chartYAxis {
                            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                                AxisGridLine()
                                    .foregroundStyle(.secondary.opacity(0.2))
                                AxisValueLabel {
                                    if let number = value.as(Double.self) {
                                        Text(MarketFormat.percent(number, locale: locale, digits: 1))
                                    }
                                }
                            }
                        }
                        .frame(height: 190)
                        .panel()
                    }
                }

                if !stock.positions.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Position holders")
                        DividedRows(items: stock.positions) { position in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: position.positionHolder)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(2)
                                    if let day = position.day {
                                        Text(day.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 8)
                                Text(MarketFormat.percent(position.netShortPercent, locale: locale))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                            }
                        }
                        .panel()
                    }
                }

                if let company = stock.company {
                    VStack(alignment: .leading, spacing: 14) {
                        CompanyRow(summary: company.summary) {
                            Text("Company page")
                        }
                    }
                    .panel()
                }

                Text("Source: Danish FSA via Inderes")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text(verbatim: stock.title))
        .task {
            guard history.isEmpty, let isin = stock.isin else { return }
            let cutoff = Date.now.addingTimeInterval(-365 * 86_400)
            history = ((try? await InderesAPI.shortHistory(isin: isin)) ?? []).filter { ($0.day ?? .distantPast) >= cutoff }
        }
    }
}

struct KindTag: View {
    let kind: AnnouncementKind

    var body: some View {
        Label {
            Text(kind.title)
        } icon: {
            Image(systemName: kind.symbol)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(color.opacity(0.12), in: .capsule)
    }

    private var color: Color {
        switch kind {
        case .raised: .green
        case .lowered: .red
        default: .accentColor
        }
    }
}

struct AnnouncementRow: View {
    let announcement: Announcement
    var showsDay = true
    @Environment(\.locale) private var locale

    var body: some View {
        let report = announcement.report
        let company = report.company ?? report.companies?.first
        NavigationLink {
            ReportDetailView(report: report, showsImage: false)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                CompanyAvatar(company: company ?? Company(name: report.title, slug: nil, squareLogoUrl: nil), size: 36)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if let company {
                            Text(verbatim: company.name)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                                .lineLimit(1)
                        }
                        Text(verbatim: showsDay ? MarketFormat.moment(report.createdAt, locale: locale) : report.createdAt.formatted(.dateTime.hour().minute().locale(locale)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                    Text(verbatim: report.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if let kind = announcement.kind {
                        KindTag(kind: kind)
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct AnnouncementsView: View {
    @Environment(\.locale) private var locale
    @State private var kind: AnnouncementKind?
    @State private var feed: Feed<Announcement>?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        Chip(title: Text("All"), isOn: kind == nil) {
                            kind = nil
                        }
                        ForEach(AnnouncementKind.filters) { entry in
                            Chip(title: Text(entry.title), symbol: entry.symbol, isOn: kind == entry) {
                                kind = entry
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()

                if let feed {
                    ForEach(Browse.groups(feed.items, by: .day, date: { $0.report.createdAt }), id: \.start) { group in
                        VStack(alignment: .leading, spacing: 14) {
                            GroupHeading(title: Text(verbatim: Browse.day(group.start, locale: locale)))
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(group.items.enumerated()), id: \.element.id) { index, announcement in
                                    AnnouncementEntry(announcement: announcement, isLast: index == group.items.count - 1)
                                }
                            }
                            .panel()
                        }
                    }
                    if feed.canLoadMore {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .task(id: feed.items.count) {
                                await feed.loadMore()
                            }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if feed?.items.isEmpty ?? true {
                if let error = feed?.error {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error.localizedDescription))
                } else if feed?.hasLoaded == true {
                    ContentUnavailableView("No announcements", systemImage: "megaphone")
                } else {
                    ProgressView()
                }
            }
        }
        .pageTitle(Text("Company announcements"))
        .refreshable {
            await feed?.reload()
        }
        .task(id: kind?.id ?? "all") {
            let language = locale.language.languageCode?.identifier ?? "da"
            let kind = kind
            let feed = Feed<Announcement> { cursor in
                try await InderesAPI.announcements(kind, language: language, after: cursor)
            }
            self.feed = feed
            await feed.reload()
        }
    }
}

struct QuoteChange: View {
    let quote: MarketQuote

    var body: some View {
        if let change = quote.change {
            switch quote.kind {
            case .rate:
                let points = Int(change.rounded())
                Text(verbatim: (points > 0 ? "+" : "") + "\(points) bp")
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            default:
                PercentChange(percent: change)
            }
        }
    }
}

extension MarketQuote {
    var title: Text {
        localizedName.map { Text($0) } ?? Text(verbatim: name)
    }

    func formattedValue(locale: Locale) -> String {
        switch kind {
        case .currency: value.formatted(.number.precision(.fractionLength(4)).locale(locale))
        case .rate: MarketFormat.percent(value, locale: locale)
        case .price(let code): value.formatted(.currency(code: code).precision(.fractionLength(value >= 1000 ? 0 : 2)).locale(locale))
        }
    }

    func caption(locale: Locale) -> Text {
        if id == "BTC" {
            return Text("24 hours")
        }
        return Text(verbatim: date?.formatted(.dateTime.day().month(.abbreviated).locale(locale)) ?? "")
    }
}

struct RatesView: View {
    @Environment(MarketDesk.self) private var desk

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                section("Currencies", group: .currencies)
                section("Interest rates", group: .rates)
                section("Commodities and crypto", group: .commodities)
                Text("Daily reference rates from the ECB, Statistics Denmark and the US Treasury. Brent from the US EIA via FRED, Bitcoin live from Coinbase.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if desk.quotes.isEmpty {
                ProgressView()
            }
        }
        .pageTitle(Text("FX and rates"))
        .refreshable {
            await desk.reloadQuotes()
        }
        .task {
            if desk.quotes.isEmpty {
                await desk.reloadQuotes()
            }
        }
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, group: MarketQuote.Group) -> some View {
        let quotes = desk.quotes.filter { $0.group == group }
        if !quotes.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                GroupHeading(title: Text(title))
                LazyVGrid(columns: Browse.columns, spacing: 12) {
                    ForEach(quotes) { quote in
                        QuoteCard(quote: quote, showsSource: true)
                    }
                }
            }
        }
    }
}

struct QuoteCard: View {
    let quote: MarketQuote
    var showsSource = false
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            quote.title
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(quote.formattedValue(locale: locale))
                .font(showsSource ? .title3.weight(.bold) : .headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(spacing: 6) {
                QuoteChange(quote: quote)
                Spacer(minLength: 0)
                quote.caption(locale: locale)
                    .foregroundStyle(.tertiary)
            }
            .font(.caption)
            if showsSource {
                Text(verbatim: quote.source)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
        .contentShape(.rect)
    }
}

extension MacroEvent {
    var title: Text {
        switch kind {
        case .ecb: Text("ECB rate decision")
        case .fed: Text("Fed rate decision")
        case .statistics(let title): Text(verbatim: title)
        }
    }

    var isRelease: Bool {
        if case .statistics = kind {
            return true
        }
        return false
    }
}

struct MacroRow: View {
    let event: MacroEvent
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(event.date.formatted(.dateTime.day().locale(locale)))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                Text(event.date.formatted(.dateTime.month(.abbreviated).locale(locale)))
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 48, height: 48)
            .background(.tint.opacity(0.1), in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                event.title
                    .font(.headline)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Text(event.date.formatted(.dateTime.hour().minute().locale(locale)))
                    Text(verbatim: event.period ?? event.source)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}

struct MacroCalendarView: View {
    @Environment(MarketDesk.self) private var desk
    @State private var showsAll = false

    var body: some View {
        let days = Browse.agenda(desk.macro.filter { showsAll || $0.isKey }, day: { $0.date })
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    HStack(spacing: 8) {
                        Chip(title: Text("Key releases"), isOn: !showsAll) {
                            withAnimation(.snappy) {
                                showsAll = false
                            }
                        }
                        Chip(title: Text("All releases"), isOn: showsAll) {
                            withAnimation(.snappy) {
                                showsAll = true
                            }
                        }
                    }
                    if days.count > 1 {
                        DayStrip(days: days.map { StripDay(day: $0.start, count: $0.items.count) }) { selected in
                            withAnimation(.snappy) {
                                proxy.scrollTo(selected, anchor: .top)
                            }
                        }
                    }
                    ForEach(days, id: \.start) { group in
                        AgendaDay(day: group.start) {
                            MacroDay(events: group.items)
                        }
                        .id(group.start)
                    }
                    Text("Rate decisions from the ECB and Federal Reserve websites. Danish figures from Statistics Denmark's release calendar, published at 08.00.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(Color(.canvas))
        }
        .overlay {
            if desk.macro.isEmpty {
                ProgressView()
            }
        }
        .pageTitle(Text("Macro calendar"))
        .refreshable {
            await desk.reloadMacro()
        }
        .task {
            if desk.macro.isEmpty {
                await desk.reloadMacro()
            }
        }
    }
}

private struct MacroDay: View {
    let events: [MacroEvent]

    var body: some View {
        let releases = events.filter(\.isRelease)
        VStack(alignment: .leading, spacing: 12) {
            ForEach(events.filter { !$0.isRelease }) { event in
                BankDecisionCard(event: event)
            }
            if !releases.isEmpty {
                DividedRows(items: releases) { event in
                    ReleaseRow(event: event)
                }
                .panel()
            }
        }
    }
}

private struct BankDecisionCard: View {
    let event: MacroEvent
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "building.columns.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(.tint, in: .rect(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 2) {
                event.title
                    .font(.headline)
                HStack(spacing: 6) {
                    Text(verbatim: event.date.formatted(.dateTime.hour().minute().locale(locale)))
                        .monospacedDigit()
                    Text(verbatim: event.source)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.tint.opacity(0.1), in: .rect(cornerRadius: 24))
    }
}

private struct ReleaseRow: View {
    let event: MacroEvent
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(event.isKey ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                .frame(width: 8, height: 8)
                .padding(.top, 7)
            VStack(alignment: .leading, spacing: 2) {
                event.title
                    .font(event.isKey ? .headline : .subheadline.weight(.semibold))
                    .lineLimit(2)
                if let period = event.period {
                    Text(verbatim: period)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(verbatim: event.date.formatted(.dateTime.hour().minute().locale(locale)))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }
}

private struct AnnouncementEntry: View {
    let announcement: Announcement
    let isLast: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let report = announcement.report
        let company = report.company ?? report.companies?.first
        NavigationLink {
            ReportDetailView(report: report, showsImage: false)
        } label: {
            TimelineEntry(isLast: isLast) {
                CompanyAvatar(company: company ?? Company(name: report.title, slug: nil, squareLogoUrl: nil), size: 30)
            } content: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(verbatim: report.createdAt.formatted(.dateTime.hour().minute().locale(locale)))
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        if let company {
                            Text(verbatim: company.name)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                                .lineLimit(1)
                        }
                    }
                    Text(verbatim: report.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if let kind = announcement.kind {
                        KindTag(kind: kind)
                            .padding(.top, 2)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}

extension StockRanking {
    func magnitude(_ stock: DanishStock) -> Double {
        switch self {
        case .gainers, .losers: abs(stock.priceData?.diff1dPercentage ?? 0)
        case .mostTraded: stock.priceData?.dailyTurnover ?? 0
        case .largest: stock.priceData?.marketCap ?? 0
        }
    }

    func barColor(_ stock: DanishStock) -> Color {
        switch self {
        case .gainers, .losers: (stock.priceData?.diff1dPercentage ?? 0) >= 0 ? .green : .red
        case .mostTraded, .largest: .accentColor
        }
    }
}

struct DataBar: ViewModifier {
    let ratio: Double
    let color: Color

    func body(content: Content) -> some View {
        content
            .padding(.vertical, 9)
            .padding(.horizontal, 10)
            .background(alignment: .leading) {
                GeometryReader { proxy in
                    RoundedRectangle(cornerRadius: 14)
                        .fill(color.opacity(0.14))
                        .frame(width: max(14, proxy.size.width * min(max(ratio, 0), 1)))
                }
            }
    }
}

struct BarRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(items) { item in
                row(item)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
    }
}

struct BreadthBar: View {
    let stocks: [DanishStock]

    var body: some View {
        let changes = stocks.compactMap { $0.priceData?.diff1dPercentage }
        let up = changes.filter { $0 > 0 }.count
        let down = changes.filter { $0 < 0 }.count
        let flat = changes.count - up - down
        if !changes.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Market breadth")
                        .font(.headline)
                    Spacer(minLength: 8)
                    Text("\(flat) unchanged")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                GeometryReader { proxy in
                    let total = Double(changes.count)
                    let width = max(proxy.size.width - 4, 0)
                    HStack(spacing: 2) {
                        Capsule()
                            .fill(.green)
                            .frame(width: width * Double(up) / total)
                        Capsule()
                            .fill(.quaternary)
                            .frame(width: width * Double(flat) / total)
                        Capsule()
                            .fill(.red)
                            .frame(width: width * Double(down) / total)
                    }
                }
                .frame(height: 10)
                HStack {
                    Label {
                        Text("\(up) rising")
                    } icon: {
                        Image(systemName: "arrow.up")
                    }
                    .foregroundStyle(.green)
                    Spacer(minLength: 8)
                    Label {
                        Text("\(down) falling")
                    } icon: {
                        Image(systemName: "arrow.down")
                    }
                    .foregroundStyle(.red)
                }
                .font(.subheadline.weight(.semibold))
            }
            .panel()
        }
    }
}

struct StockMap: View {
    let stocks: [DanishStock]

    var body: some View {
        let caps = stocks.map { $0.priceData?.marketCap ?? 0 }
        let floor = caps.reduce(0, +) * 0.015
        TreemapLayout(weights: caps.map { max($0, floor) }) {
            ForEach(stocks) { stock in
                StockMapTile(stock: stock)
            }
        }
    }
}

private struct StockMapTile: View {
    let stock: DanishStock
    @Environment(\.locale) private var locale

    var body: some View {
        let change = stock.priceData?.diff1dPercentage ?? 0
        let strength = min(abs(change) / 3, 1)
        let percent = (change / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(1)).locale(locale))
        NavigationLink {
            if let company = stock.company {
                CompanyView(company: company.summary.company)
            }
        } label: {
            RoundedRectangle(cornerRadius: 10)
                .fill((change >= 0 ? Color.green : Color.red).opacity(0.18 + 0.62 * strength))
                .overlay {
                    ViewThatFits {
                        VStack(spacing: 2) {
                            Text(verbatim: stock.title)
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                            Text(verbatim: percent)
                                .font(.caption2.weight(.semibold))
                                .monospacedDigit()
                        }
                        Text(verbatim: percent)
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                        Color.clear
                    }
                    .foregroundStyle(strength > 0.45 ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .padding(4)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(stock.company?.slug == nil)
        .accessibilityLabel(Text(verbatim: stock.title + " " + percent))
    }
}

private struct TreemapLayout: Layout {
    let weights: [Double]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 320, height: proposal.height ?? 320)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = Treemap.frames(for: weights, in: bounds)
        for (index, subview) in subviews.enumerated() {
            let frame = index < frames.count ? frames[index] : CGRect(origin: bounds.origin, size: .zero)
            let tile = frame.width > 4 && frame.height > 4 ? frame.insetBy(dx: 2, dy: 2) : CGRect(origin: frame.origin, size: .zero)
            subview.place(at: tile.origin, proposal: ProposedViewSize(width: tile.width, height: tile.height))
        }
    }
}

private enum Treemap {
    static func frames(for weights: [Double], in rect: CGRect) -> [CGRect] {
        let total = weights.reduce(0, +)
        guard total > 0, rect.width > 0, rect.height > 0 else {
            return weights.map { _ in CGRect(origin: rect.origin, size: .zero) }
        }
        let scale = Double(rect.width * rect.height) / total
        var frames: [CGRect] = []
        var remaining = rect
        var row: [Double] = []
        for area in weights.map({ $0 * scale }) {
            let side = Double(min(remaining.width, remaining.height))
            if row.isEmpty || worst(row + [area], side: side) <= worst(row, side: side) {
                row.append(area)
            } else {
                remaining = place(row, in: remaining, into: &frames)
                row = [area]
            }
        }
        if !row.isEmpty {
            _ = place(row, in: remaining, into: &frames)
        }
        return frames
    }

    private static func worst(_ row: [Double], side: Double) -> Double {
        let sum = row.reduce(0, +)
        guard sum > 0, side > 0, let largest = row.max(), let smallest = row.min(), smallest > 0 else { return .infinity }
        return max(side * side * largest / (sum * sum), sum * sum / (side * side * smallest))
    }

    private static func place(_ row: [Double], in rect: CGRect, into frames: inout [CGRect]) -> CGRect {
        let sum = CGFloat(row.reduce(0, +))
        if rect.width >= rect.height {
            let width = rect.height > 0 ? sum / rect.height : 0
            var y = rect.minY
            for area in row {
                let height = width > 0 ? CGFloat(area) / width : 0
                frames.append(CGRect(x: rect.minX, y: y, width: width, height: height))
                y += height
            }
            return CGRect(x: rect.minX + width, y: rect.minY, width: max(rect.width - width, 0), height: rect.height)
        }
        let height = rect.width > 0 ? sum / rect.width : 0
        var x = rect.minX
        for area in row {
            let width = height > 0 ? CGFloat(area) / height : 0
            frames.append(CGRect(x: x, y: rect.minY, width: width, height: height))
            x += width
        }
        return CGRect(x: rect.minX, y: rect.minY + height, width: rect.width, height: max(rect.height - height, 0))
    }
}
