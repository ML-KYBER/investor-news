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
    var note: RowNote?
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
                    if let note {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Image(systemName: note.symbol)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                            note.text
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    } else if let price = stock.priceData?.lastPrice {
                        Text(price.formatted(.currency(code: stock.currency).locale(locale)))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if note != nil, case .change = value {
                    VStack(alignment: .trailing, spacing: 2) {
                        trailing
                        if let price = stock.priceData?.lastPrice {
                            Text(price.formatted(.currency(code: stock.currency).locale(locale)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                    }
                } else {
                    trailing
                }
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
                Text(CompanyFormat.compactMoney(amount, currency: stock.currency, locale: locale))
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
        } else if points.count == 1 {
            Circle()
                .fill(isUp ? Color.green : .red)
                .frame(width: 6, height: 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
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
        .card(cornerRadius: 20)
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
                        MoverEntry(stock: stock, value: ranking.value, reason: desk.reason(for: stock), ratio: scale > 0 ? ranking.magnitude(stock) / scale : 0, color: ranking.barColor(stock))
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

struct SectorsPage: View {
    @Environment(MarketDesk.self) private var desk

    var body: some View {
        let sectors = SectorSummary.make(from: desk.stocks).sorted { $0.change > $1.change }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !sectors.isEmpty {
                    SectorBars(sectors: sectors)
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
        .pageTitle(Text("Sectors today"))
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
