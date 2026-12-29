import Charts
import SwiftUI

extension MarketIndex {
    var region: String? {
        guard let symbol else { return nil }
        if symbol.hasPrefix("OMXC") { return "DENMARK" }
        if symbol.hasPrefix("OMXS") { return "SWEDEN" }
        if symbol.hasPrefix("OMXH") { return "FINLAND" }
        if symbol.hasPrefix("OMXO") { return "NORWAY" }
        return nil
    }
}

enum IndexRange: CaseIterable, Identifiable {
    case day, week, month, quarter, ytd, year, fiveYears, tenYears

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .day: "1D"
        case .week: "1W"
        case .month: "1M"
        case .quarter: "3M"
        case .ytd: "YTD"
        case .year: "1Y"
        case .fiveYears: "5Y"
        case .tenYears: "10Y"
        }
    }

    var summary: LocalizedStringKey {
        switch self {
        case .day: "Today"
        case .week: "Past week"
        case .month: "Past month"
        case .quarter: "Past 3 months"
        case .ytd: "This year"
        case .year: "Past year"
        case .fiveYears: "Past 5 years"
        case .tenYears: "Past 10 years"
        }
    }

    var scale: InderesAPI.IndexScale {
        switch self {
        case .day, .week, .month, .quarter, .ytd, .year: .day
        case .fiveYears: .week
        case .tenYears: .month
        }
    }

    func start(from now: Date) -> Date {
        let calendar = Calendar.current
        let date: Date? = switch self {
        case .day: calendar.date(byAdding: .day, value: -5, to: now)
        case .week: calendar.date(byAdding: .day, value: -6, to: now)
        case .month: calendar.date(byAdding: .month, value: -1, to: now)
        case .quarter: calendar.date(byAdding: .month, value: -3, to: now)
        case .ytd: calendar.dateInterval(of: .year, for: now)?.start
        case .year: calendar.date(byAdding: .year, value: -1, to: now)
        case .fiveYears: calendar.date(byAdding: .year, value: -5, to: now)
        case .tenYears: calendar.date(byAdding: .year, value: -10, to: now)
        }
        return date ?? now
    }

    func change(_ returns: MarketIndex.Returns?) -> Double? {
        switch self {
        case .day: nil
        case .week: returns?.week
        case .month: returns?.month
        case .quarter: returns?.threeMonths
        case .ytd: returns?.ytd
        case .year: returns?.year
        case .fiveYears: returns?.fiveYears
        case .tenYears: returns?.tenYears
        }
    }

    var tickFormat: Date.FormatStyle {
        switch self {
        case .day: .dateTime.hour()
        case .week: .dateTime.weekday(.abbreviated)
        case .month, .quarter: .dateTime.day().month(.abbreviated)
        case .ytd, .year: .dateTime.month(.abbreviated)
        case .fiveYears, .tenYears: .dateTime.year()
        }
    }

    var pointFormat: Date.FormatStyle {
        switch self {
        case .day: .dateTime.hour().minute()
        case .week: .dateTime.weekday(.abbreviated).hour().minute()
        case .tenYears: .dateTime.month(.abbreviated).year()
        default: .dateTime.day().month(.abbreviated).year()
        }
    }
}

struct IndexOverview: View {
    @State private var index: MarketIndex
    @State private var range = IndexRange.day
    @State private var histories: [IndexRange: [MarketIndex.Point]] = [:]
    @State private var loadingRange: IndexRange?
    @State private var stocks: [DanishStock] = []
    @State private var hasLoadedStocks = false
    @State private var order = StockOrder.largest
    @State private var segment = StockSegment.all
    @Environment(\.scenePhase) private var scenePhase

    init(index: MarketIndex) {
        _index = State(initialValue: index)
    }

    var body: some View {
        let points = range == .day ? index.session : histories[range] ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    ExchangeStatusView(index: index)
                    IndexPanel(index: index, range: $range, points: points, isLoading: loadingRange == range)
                }
                IndexFigures(index: index, year: histories[.year] ?? [], stocks: stocks)
                IndexReturns(returns: index.returns)
                if index.region != nil {
                    IndexStocks(stocks: stocks, isLoading: !hasLoadedStocks, order: $order, segment: $segment)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text(verbatim: index.shortName))
        .refreshable {
            await load()
            await loadRange(force: true)
        }
        .task {
            await load()
        }
        .task(id: range) {
            await loadRange(force: false)
        }
        .task(id: scenePhase != .background) {
            guard scenePhase != .background else { return }
            await follow()
        }
    }

    private func load() async {
        guard let symbol = index.symbol else { return }
        if stocks.isEmpty, index.region == "DENMARK" {
            stocks = MarketDesk.shared.stocks
        }
        async let fresh = try? InderesAPI.marketIndex(symbol)
        async let year = try? InderesAPI.indexHistory(symbol, scale: .day, from: IndexRange.year.start(from: .now))
        async let list = loadStocks()
        if let value = await fresh {
            index = value
        }
        if let value = await year {
            histories[.year] = value
        }
        if let value = await list {
            stocks = value
        }
        hasLoadedStocks = true
    }

    private func loadStocks() async -> [DanishStock]? {
        guard let region = index.region else { return nil }
        return try? await InderesAPI.stocks(in: region)
    }

    private func loadRange(force: Bool) async {
        guard range != .day, let symbol = index.symbol, force || histories[range] == nil else { return }
        let current = range
        loadingRange = current
        let points = (try? await InderesAPI.indexHistory(symbol, scale: current.scale, from: current.start(from: .now))) ?? []
        if !points.isEmpty || histories[current] == nil {
            histories[current] = points
        }
        if loadingRange == current {
            loadingRange = nil
        }
    }

    private func follow() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled, let symbol = index.symbol, ExchangeState(index: index, now: .now).isOpen else { continue }
            if let value = try? await InderesAPI.marketIndex(symbol) {
                index = value
            }
        }
    }
}

private struct IndexPanel: View {
    let index: MarketIndex
    @Binding var range: IndexRange
    let points: [MarketIndex.Point]
    let isLoading: Bool
    @State private var selection: Double?
    @State private var measure: ClosedRange<Double>?
    @State private var tools = ChartTools.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let layout = IndexChartLayout(points: points, range: range, index: index, locale: locale)
        let selected = selection.flatMap(layout.nearest)
        let series = ChartSeries(dates: points.map(\.date), values: points.map(\.value))
        let measured: (Int, Int)? = tools.isOn ? measure.flatMap { bounds in
            guard let a = layout.nearest(to: bounds.lowerBound), let b = layout.nearest(to: bounds.upperBound) else { return nil }
            return (a, b)
        } : nil
        let format: (Double) -> String = { $0.formatted(.number.precision(.fractionLength(2)).locale(locale)) }
        let today = index.priceData?.diff1dprc
        let change = range == .day ? today : range.change(index.returns) ?? computedChange
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: index.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let price = index.priceData?.livePrice {
                    Text(verbatim: price.formatted(.number.precision(.fractionLength(2)).locale(locale)))
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText(value: price))
                        .animation(.snappy, value: price)
                }
                HStack(spacing: 8) {
                    if let today {
                        ChangePill(percent: today)
                        Text(verbatim: TradingDay.moveLabel(index.priceData?.updatedAt, locale: locale))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if let updated = index.priceData?.updatedAt {
                        Text(verbatim: CompanyFormat.when(updated, locale: locale))
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    if let measured, let change = series.change(from: measured.0, to: measured.1) {
                        MeasureReadout(measure: change, format: format)
                    } else if let selected {
                        Text(verbatim: points[selected].value.formatted(.number.precision(.fractionLength(2)).locale(locale)))
                            .fontWeight(.semibold)
                            .monospacedDigit()
                        Text(verbatim: points[selected].date.formatted(range.pointFormat.locale(locale)))
                            .foregroundStyle(.secondary)
                    } else {
                        if let change {
                            PercentChange(percent: change)
                        }
                        Text(range.summary)
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
                .frame(height: 20)
                ZStack {
                    if !points.isEmpty {
                        IndexChart(points: points, series: series, layout: layout, baseline: baseline, isUp: (change ?? 0) >= 0, selected: selected, measure: measured, selection: $selection, measureRange: $measure, format: format)
                    } else if isLoading {
                        ProgressView()
                    }
                }
                .frame(height: 220)
                if tools.isOn, points.count > 1, range != .day {
                    IndicatorPanels(series: series, x: { layout.positions[$0] }, domain: layout.domain)
                }
                IndexRangePicker(selection: $range)
                if tools.isOn, points.count > 1 {
                    ChartToolbar(allowsIndicators: range != .day)
                    ChartStats(series: series, format: format)
                }
            }
        }
        .panel()
        .overlay(alignment: .topTrailing) {
            ChartToolsButton()
                .padding(12)
        }
        .onChange(of: range) {
            selection = nil
            measure = nil
        }
        .onChange(of: tools.isOn) {
            selection = nil
            measure = nil
        }
    }

    private var baseline: Double? {
        if range == .day {
            guard let price = index.priceData?.livePrice, let change = index.priceData?.diff1dprc else { return nil }
            return price / (1 + change / 100)
        }
        return points.first?.value
    }

    private var computedChange: Double? {
        guard let first = points.first?.value, let last = points.last?.value, first > 0 else { return nil }
        return (last / first - 1) * 100
    }
}

private struct IndexChartLayout {
    let positions: [Double]
    let domain: ClosedRange<Double>
    let ticks: [Double]
    let labels: [Double: String]

    init(points: [MarketIndex.Point], range: IndexRange, index: MarketIndex, locale: Locale) {
        var ticks: [Double] = []
        var labels: [Double: String] = [:]
        if range == .day, let first = points.first, let last = points.last {
            let start = min(Self.time(index.marketOpen, on: first.date) ?? first.date, first.date)
            let end = max(Self.time(index.marketClose, on: first.date) ?? last.date, last.date)
            positions = points.map { $0.date.timeIntervalSince(start) / 60 }
            domain = 0...max(end.timeIntervalSince(start) / 60, 1)
            let calendar = Calendar.current
            var hour = calendar.nextDate(after: start, matching: DateComponents(minute: 0, second: 0), matchingPolicy: .nextTime) ?? start
            while hour < end {
                if calendar.component(.hour, from: hour) % 2 == 0 {
                    let position = hour.timeIntervalSince(start) / 60
                    ticks.append(position)
                    labels[position] = hour.formatted(range.tickFormat.locale(locale))
                }
                hour = hour.addingTimeInterval(3600)
            }
        } else {
            positions = points.indices.map(Double.init)
            domain = 0...Double(max(points.count - 1, 1))
            if range == .week {
                for offset in points.indices where offset == 0 || !Calendar.current.isDate(points[offset].date, inSameDayAs: points[offset - 1].date) {
                    let position = Double(offset)
                    ticks.append(position)
                    labels[position] = points[offset].date.formatted(range.tickFormat.locale(locale))
                }
            } else if points.count > 3 {
                for step in [1.0, 3.0, 5.0, 7.0] {
                    let offset = Int((Double(points.count - 1) * step / 8).rounded())
                    let position = Double(offset)
                    ticks.append(position)
                    labels[position] = points[offset].date.formatted(range.tickFormat.locale(locale))
                }
            }
        }
        self.ticks = ticks
        self.labels = labels
    }

    func nearest(to position: Double) -> Int? {
        positions.indices.min { abs(positions[$0] - position) < abs(positions[$1] - position) }
    }

    private static func time(_ string: String?, on day: Date) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let parts = (string ?? "").split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return nil }
        return calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: day)
    }
}

private struct IndexChart: View {
    let points: [MarketIndex.Point]
    let series: ChartSeries
    let layout: IndexChartLayout
    let baseline: Double?
    let isUp: Bool
    let selected: Int?
    let measure: (Int, Int)?
    @Binding var selection: Double?
    @Binding var measureRange: ClosedRange<Double>?
    let format: (Double) -> String
    @State private var tools = ChartTools.shared

    var body: some View {
        let tint: Color = isUp ? .green : .red
        let averages = tools.isOn ? Dictionary(uniqueKeysWithValues: tools.averages.map { ($0, series.sma($0)) }) : [:]
        let values = points.map(\.value) + [baseline].compactMap { $0 } + averages.values.flatMap { $0.compactMap { $0 } }
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let pad = max((high - low) * 0.08, high * 0.001)
        Chart {
            ForEach(points.indices, id: \.self) { offset in
                AreaMark(x: .value("Time", layout.positions[offset]), yStart: .value("Value", low - pad), yEnd: .value("Value", points[offset].value))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.22), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Time", layout.positions[offset]), y: .value("Value", points[offset].value))
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
            if points.count == 1 {
                PointMark(x: .value("Time", layout.positions[0]), y: .value("Value", points[0].value))
                    .foregroundStyle(tint)
                    .symbolSize(70)
            }
            if let baseline {
                RuleMark(y: .value("Value", baseline))
                    .foregroundStyle(Color.secondary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
            }
            if let selected {
                RuleMark(x: .value("Time", layout.positions[selected]))
                    .foregroundStyle(.secondary.opacity(0.35))
                PointMark(x: .value("Time", layout.positions[selected]), y: .value("Value", points[selected].value))
                    .foregroundStyle(tint)
                    .symbolSize(70)
            }
            if tools.isOn {
                ToolMarks(series: series, averages: averages, showsExtremes: tools.showsExtremes, average: tools.showsAverage ? series.average : nil, measure: measure, x: { layout.positions[$0] }, tint: tint, format: format)
            }
        }
        .chartXScale(domain: layout.domain)
        .chartYScale(domain: max(low - pad, tools.isOn && tools.isLog ? low * 0.98 : low - pad)...(high + pad), type: tools.isOn && tools.isLog ? .log : .linear)
        .modifier(ChartSelection(isMeasuring: tools.isOn, value: $selection, range: $measureRange))
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                    .foregroundStyle(.secondary.opacity(0.2))
                if tools.isOn {
                    AxisValueLabel {
                        if let number = value.as(Double.self) {
                            Text(verbatim: format(number))
                                .frame(width: ChartTools.labelWidth, alignment: .trailing)
                        }
                    }
                } else {
                    AxisValueLabel()
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: layout.ticks) { value in
                AxisValueLabel {
                    if let position = value.as(Double.self), let label = layout.labels[position] {
                        Text(verbatim: label)
                    }
                }
            }
        }
    }
}

private struct IndexRangePicker: View {
    @Binding var selection: IndexRange

    var body: some View {
        HStack(spacing: 2) {
            ForEach(IndexRange.allCases) { range in
                Button {
                    withAnimation(.snappy) {
                        selection = range
                    }
                } label: {
                    Text(range.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selection == range ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background {
                            if selection == range {
                                Capsule()
                                    .fill(.quaternary)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == range ? .isSelected : [])
            }
        }
    }
}

private struct IndexFigures: View {
    let index: MarketIndex
    let year: [MarketIndex.Point]
    let stocks: [DanishStock]
    @Environment(\.locale) private var locale

    var body: some View {
        let price = index.priceData?.livePrice
        let session = index.session.map(\.value)
        let annual = year.map(\.value)
        let currency = Dictionary(grouping: stocks.compactMap(\.priceData?.tradeCurrency)) { $0 }.max { $0.value.count < $1.value.count }?.key
        let turnover = stocks.filter { $0.priceData?.tradeCurrency == currency }.compactMap(\.priceData?.dailyTurnover).reduce(0, +)
        VStack(alignment: .leading, spacing: 14) {
            GroupHeading(title: Text("Key figures"))
            LazyVGrid(columns: Browse.columns, spacing: 12) {
                if let price, let low = session.min(), let high = session.max() {
                    FactTile(title: Text("Today's range"), symbol: "sun.max") {
                        RangeFigure(low: min(low, price), high: max(high, price), value: price)
                    } detail: {
                        EmptyView()
                    }
                }
                if let price, let low = annual.min(), let high = annual.max() {
                    FactTile(title: Text("52 weeks"), symbol: "calendar") {
                        RangeFigure(low: min(low, price), high: max(high, price), value: price)
                    } detail: {
                        EmptyView()
                    }
                }
                if let currency, turnover > 0 {
                    FactTile(title: Text("Turnover today"), symbol: "arrow.left.arrow.right") {
                        figure(CompanyFormat.compactMoney(turnover, currency: currency, locale: locale))
                    } detail: {
                        EmptyView()
                    }
                }
                if let hours {
                    FactTile(title: Text("Opening hours"), symbol: "clock") {
                        figure(hours)
                    } detail: {
                        EmptyView()
                    }
                }
            }
            BreadthBar(stocks: stocks)
        }
    }

    private var hours: String? {
        guard let open = clock(index.marketOpen), let close = clock(index.marketClose) else { return nil }
        return open + "\u{2013}" + close
    }

    private func clock(_ value: String?) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let parts = (value ?? "").split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2, let date = calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: .now) else { return nil }
        return date.formatted(.dateTime.hour().minute().locale(locale))
    }

    private func figure(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(.title2, design: .rounded).weight(.bold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

private struct IndexReturns: View {
    let returns: MarketIndex.Returns?

    var body: some View {
        let entries: [(title: LocalizedStringKey, value: Double?, scale: Double)] = [
            ("1 week", returns?.week, 5),
            ("1 month", returns?.month, 10),
            ("3 months", returns?.threeMonths, 20),
            ("6 months", returns?.sixMonths, 25),
            ("Year to date", returns?.ytd, 30),
            ("1 year", returns?.year, 40),
            ("3 years", returns?.threeYears, 80),
            ("5 years", returns?.fiveYears, 120),
            ("10 years", returns?.tenYears, 200),
        ]
        let shown = entries.compactMap { entry in entry.value.map { (title: entry.title, value: $0, scale: entry.scale) } }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                GroupHeading(title: Text("Returns"))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                    ForEach(shown.indices, id: \.self) { offset in
                        ReturnTile(title: shown[offset].title, value: shown[offset].value, scale: shown[offset].scale)
                    }
                }
            }
        }
    }
}

private enum StockOrder: CaseIterable, Identifiable {
    case largest, gainers, losers, mostTraded, name

    var id: Self { self }

    private var ranking: StockRanking? {
        switch self {
        case .largest: .largest
        case .gainers: .gainers
        case .losers: .losers
        case .mostTraded: .mostTraded
        case .name: nil
        }
    }

    var title: LocalizedStringKey {
        ranking?.title ?? "Name"
    }

    var value: StockValue {
        ranking?.value ?? .change
    }

    func sorted(_ stocks: [DanishStock]) -> [DanishStock] {
        guard let ranking else {
            return stocks.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
        return ranking.sorted(stocks)
    }

    func magnitude(_ stock: DanishStock) -> Double {
        ranking?.magnitude(stock) ?? 0
    }

    func color(_ stock: DanishStock) -> Color {
        ranking?.barColor(stock) ?? .clear
    }
}

private struct IndexStocks: View {
    let stocks: [DanishStock]
    let isLoading: Bool
    @Binding var order: StockOrder
    @Binding var segment: StockSegment

    var body: some View {
        let priced = stocks.contains { $0.priceData?.lastPrice != nil }
        let segmented = stocks.contains { $0.segment != nil }
        let pool = segmented ? segment.filter(stocks) : stocks
        let current = priced ? order : .name
        let list = current.sorted(pool)
        let scale = list.map(current.magnitude).max() ?? 0
        VStack(alignment: .leading, spacing: 14) {
            GroupHeading(title: Text("All stocks"), detail: pool.isEmpty ? nil : Text("\(pool.count) stocks"))
            if priced {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(StockOrder.allCases) { entry in
                            Chip(title: Text(entry.title), isOn: order == entry) {
                                withAnimation(.snappy) {
                                    order = entry
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
            if segmented {
                SegmentChips(segment: $segment)
            }
            if list.isEmpty {
                if isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                }
            } else {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(list) { stock in
                        StockRow(stock: stock, value: current.value)
                            .modifier(DataBar(ratio: scale > 0 ? current.magnitude(stock) / scale : 0, color: current.color(stock)))
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(cornerRadius: 24)
            }
            if !priced, !stocks.isEmpty {
                Text("Inderes has no prices for these stocks.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }
}

extension InderesAPI {
    enum IndexScale: String {
        case day = "DAY", week = "WEEK", month = "MONTH"
    }

    static func marketIndex(_ symbol: String) async throws -> MarketIndex? {
        let start = Date.now.addingTimeInterval(-5 * 86_400).formatted(.iso8601.year().month().day())
        let code = symbol.filter { $0.isLetter || $0.isNumber }
        let query = "{ marketIndexes(symbol: [\"\(code)\"]) { id name symbol marketOpen marketClose priceData { livePrice diff1dprc updatedAt } returns { week month threeMonths sixMonths ytd year threeYears fiveYears tenYears } priceHistory(scale: DAY, startDate: \"\(start)\") { data { date value } } } }"
        let payload: IndexOverviewPayload = try await send(query: query, variables: IndexOverviewVariables())
        return payload.marketIndexes.first?.beforeOpening
    }

    static func indexHistory(_ symbol: String, scale: IndexScale, from start: Date) async throws -> [MarketIndex.Point] {
        let day = start.formatted(.iso8601.year().month().day())
        let code = symbol.filter { $0.isLetter || $0.isNumber }
        let query = "{ marketIndexes(symbol: [\"\(code)\"]) { priceHistory(scale: \(scale.rawValue), startDate: \"\(day)\") { data { date value } } } }"
        let payload: IndexPointsPayload = try await send(query: query, variables: IndexOverviewVariables())
        return payload.marketIndexes.first?.priceHistory?.data ?? []
    }
}

private struct IndexOverviewVariables: Encodable {}

private struct IndexOverviewPayload: Decodable {
    let marketIndexes: [MarketIndex]
}

private struct IndexPointsPayload: Decodable {
    struct Entry: Decodable {
        let priceHistory: MarketIndex.History?
    }

    let marketIndexes: [Entry]
}
