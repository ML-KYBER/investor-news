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
        let list = ranking.sorted(segment.filter(desk.stocks))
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
                if !list.isEmpty {
                    DividedRows(items: Array(list.prefix(60))) { stock in
                        StockRow(stock: stock, value: ranking.value)
                    }
                    .panel()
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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let summary {
                    SectorTile(sector: summary)
                }
                if !members.isEmpty {
                    DividedRows(items: StockRanking.gainers.sorted(members)) { stock in
                        StockRow(stock: stock)
                    }
                    .panel()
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
                    DividedRows(items: desk.shorts) { stock in
                        ShortRow(stock: stock, scale: top)
                    }
                    .panel()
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
    let scale: Double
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
                VStack(alignment: .trailing, spacing: 5) {
                    Text(MarketFormat.percent(stock.shortInterest ?? 0, locale: locale))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                    Capsule()
                        .fill(.red.opacity(0.75))
                        .frame(width: max(6, 64 * (stock.shortInterest ?? 0) / scale), height: 4)
                }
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
            LazyVStack(alignment: .leading, spacing: 20) {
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
                    ForEach(days(feed.items), id: \.day) { group in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(title(for: group.day))
                                .font(.footnote.weight(.semibold))
                                .textCase(.uppercase)
                                .foregroundStyle(.secondary)
                                .padding(.leading, 4)
                            DividedRows(items: group.items) { announcement in
                                AnnouncementRow(announcement: announcement, showsDay: false)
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

    private func days(_ items: [Announcement]) -> [(day: Date, items: [Announcement])] {
        var groups: [(day: Date, items: [Announcement])] = []
        for item in items {
            let day = Calendar.current.startOfDay(for: item.report.createdAt)
            if groups.last?.day == day {
                groups[groups.count - 1].items.append(item)
            } else {
                groups.append((day, [item]))
            }
        }
        return groups
    }

    private func title(for day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) {
            return String(localized: LocalizedStringResource("Today", locale: locale))
        }
        if calendar.isDateInYesterday(day) {
            return String(localized: LocalizedStringResource("Yesterday", locale: locale))
        }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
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
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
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
                SectionTitle(title: title)
                DividedRows(items: quotes) { quote in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            quote.title
                                .font(.headline)
                            HStack(spacing: 6) {
                                Text(verbatim: quote.source)
                                quote.caption(locale: locale)
                            }
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(quote.formattedValue(locale: locale))
                                .font(.headline)
                                .monospacedDigit()
                            QuoteChange(quote: quote)
                                .font(.subheadline)
                        }
                    }
                }
                .panel()
            }
        }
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
                title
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

    private var title: Text {
        switch event.kind {
        case .ecb: Text("ECB rate decision")
        case .fed: Text("Fed rate decision")
        case .statistics(let title): Text(verbatim: title)
        }
    }
}

struct MacroCalendarView: View {
    @Environment(MarketDesk.self) private var desk
    @State private var showsAll = false

    var body: some View {
        let events = desk.macro.filter { showsAll || $0.isKey }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Picker("Releases", selection: $showsAll) {
                    Text("Key releases")
                        .tag(false)
                    Text("All releases")
                        .tag(true)
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
                if !events.isEmpty {
                    DividedRows(items: events) { event in
                        MacroRow(event: event)
                    }
                    .panel()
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
