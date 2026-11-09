import Charts
import SwiftUI
import TipKit

@Observable
final class ChartTools {
    static let shared = ChartTools()
    static let periods = [20, 50, 200]
    static let labelWidth: CGFloat = 56

    var isOn: Bool { didSet { UserDefaults.standard.set(isOn, forKey: "chartTools") } }
    var averages: Set<Int> { didSet { UserDefaults.standard.set(averages.sorted(), forKey: "chartToolAverages") } }
    var showsExtremes: Bool { didSet { UserDefaults.standard.set(showsExtremes, forKey: "chartToolExtremes") } }
    var showsAverage: Bool { didSet { UserDefaults.standard.set(showsAverage, forKey: "chartToolAverage") } }
    var isLog: Bool { didSet { UserDefaults.standard.set(isLog, forKey: "chartToolLog") } }
    var showsRSI: Bool { didSet { UserDefaults.standard.set(showsRSI, forKey: "chartToolRSI") } }
    var showsMACD: Bool { didSet { UserDefaults.standard.set(showsMACD, forKey: "chartToolMACD") } }

    init() {
        let defaults = UserDefaults.standard
        isOn = defaults.bool(forKey: "chartTools")
        averages = Set(defaults.array(forKey: "chartToolAverages") as? [Int] ?? [])
        showsExtremes = defaults.object(forKey: "chartToolExtremes") == nil ? true : defaults.bool(forKey: "chartToolExtremes")
        showsAverage = defaults.bool(forKey: "chartToolAverage")
        isLog = defaults.bool(forKey: "chartToolLog")
        showsRSI = defaults.bool(forKey: "chartToolRSI")
        showsMACD = defaults.bool(forKey: "chartToolMACD")
    }

    func toggle(_ period: Int) {
        if averages.contains(period) {
            averages.remove(period)
        } else {
            averages.insert(period)
        }
    }

    static func color(for period: Int) -> Color {
        switch period {
        case 20: .orange
        case 50: .purple
        default: .cyan
        }
    }
}

nonisolated struct ChartSeries {
    struct Measure {
        let percent: Double
        let amount: Double
        let interval: TimeInterval
    }

    struct MACD {
        let line: [Double?]
        let signal: [Double?]
        let histogram: [Double?]
    }

    let dates: [Date]
    let values: [Double]

    var count: Int { values.count }

    var medianSpacing: TimeInterval {
        guard dates.count > 1 else { return 0 }
        let gaps = zip(dates.dropFirst(), dates).map { $0.timeIntervalSince($1) }.sorted()
        return gaps[gaps.count / 2]
    }

    var isDaily: Bool { medianSpacing >= 12 * 3600 }

    var high: (index: Int, value: Double)? {
        values.indices.max { values[$0] < values[$1] }.map { ($0, values[$0]) }
    }

    var low: (index: Int, value: Double)? {
        values.indices.min { values[$0] < values[$1] }.map { ($0, values[$0]) }
    }

    var average: Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    var periodReturn: Double? {
        guard let first = values.first, let last = values.last, first > 0 else { return nil }
        return (last / first - 1) * 100
    }

    var volatility: Double? {
        guard isDaily, values.count >= 10 else { return nil }
        let returns = zip(values.dropFirst(), values).compactMap { current, previous -> Double? in
            previous > 0 && current > 0 ? log(current / previous) : nil
        }
        guard returns.count >= 5 else { return nil }
        let mean = returns.reduce(0, +) / Double(returns.count)
        let variance = returns.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(returns.count - 1)
        let periodsPerYear = 365.25 * 86400 / medianSpacing
        return sqrt(variance) * sqrt(periodsPerYear) * 100
    }

    var maxDrawdown: Double? {
        guard var peak = values.first, peak > 0 else { return nil }
        var worst = 0.0
        for value in values {
            peak = max(peak, value)
            worst = min(worst, (value / peak - 1) * 100)
        }
        return worst
    }

    func sma(_ period: Int) -> [Double?] {
        var result = [Double?](repeating: nil, count: values.count)
        guard values.count >= period else { return result }
        var sum = 0.0
        for index in values.indices {
            sum += values[index]
            if index >= period {
                sum -= values[index - period]
            }
            if index >= period - 1 {
                result[index] = sum / Double(period)
            }
        }
        return result
    }

    func ema(_ period: Int, of input: [Double]? = nil) -> [Double] {
        let source = input ?? values
        guard let first = source.first else { return [] }
        let weight = 2 / Double(period + 1)
        var result = [first]
        for value in source.dropFirst() {
            result.append(value * weight + result[result.count - 1] * (1 - weight))
        }
        return result
    }

    func rsi(_ period: Int = 14) -> [Double?] {
        var result = [Double?](repeating: nil, count: values.count)
        guard values.count > period else { return result }
        var gain = 0.0
        var loss = 0.0
        for index in 1...period {
            let move = values[index] - values[index - 1]
            if move > 0 { gain += move } else { loss -= move }
        }
        gain /= Double(period)
        loss /= Double(period)
        result[period] = loss == 0 ? 100 : 100 - 100 / (1 + gain / loss)
        if values.count > period + 1 {
            for index in (period + 1)..<values.count {
                let move = values[index] - values[index - 1]
                gain = (gain * Double(period - 1) + max(move, 0)) / Double(period)
                loss = (loss * Double(period - 1) + max(-move, 0)) / Double(period)
                result[index] = loss == 0 ? 100 : 100 - 100 / (1 + gain / loss)
            }
        }
        return result
    }

    func macd(fast: Int = 12, slow: Int = 26, signal: Int = 9) -> MACD {
        let count = values.count
        guard count >= slow + signal else {
            let empty = [Double?](repeating: nil, count: count)
            return MACD(line: empty, signal: empty, histogram: empty)
        }
        let fastLine = ema(fast)
        let slowLine = ema(slow)
        let difference = zip(fastLine, slowLine).map { $0 - $1 }
        let valid = Array(difference[(slow - 1)...])
        let signalValid = ema(signal, of: valid)
        var line = [Double?](repeating: nil, count: count)
        var signalLine = [Double?](repeating: nil, count: count)
        var histogram = [Double?](repeating: nil, count: count)
        for offset in valid.indices {
            let index = slow - 1 + offset
            line[index] = valid[offset]
            if offset >= signal - 1 {
                signalLine[index] = signalValid[offset]
                histogram[index] = valid[offset] - signalValid[offset]
            }
        }
        return MACD(line: line, signal: signalLine, histogram: histogram)
    }

    func change(from start: Int, to end: Int) -> Measure? {
        let (a, b) = (min(start, end), max(start, end))
        guard values.indices.contains(a), values.indices.contains(b), values[a] > 0 else { return nil }
        return Measure(percent: (values[b] / values[a] - 1) * 100, amount: values[b] - values[a], interval: dates[b].timeIntervalSince(dates[a]))
    }

    func nearest(to date: Date) -> Int? {
        dates.indices.min { abs(dates[$0].timeIntervalSince(date)) < abs(dates[$1].timeIntervalSince(date)) }
    }

    func indices(for range: ClosedRange<Date>) -> (Int, Int)? {
        guard let a = nearest(to: range.lowerBound), let b = nearest(to: range.upperBound) else { return nil }
        return (a, b)
    }
}

struct ToolMarks<X: Plottable>: ChartContent {
    let series: ChartSeries
    let averages: [Int: [Double?]]
    let showsExtremes: Bool
    let average: Double?
    let measure: (Int, Int)?
    let x: (Int) -> X
    let tint: Color
    let format: (Double) -> String

    var body: some ChartContent {
        ForEach(averages.keys.sorted(), id: \.self) { period in
            if let line = averages[period] {
                ForEach(series.values.indices, id: \.self) { index in
                    if let value = line[index] {
                        LineMark(x: .value("Time", x(index)), y: .value("Average", value), series: .value("Series", "sma\(period)"))
                            .foregroundStyle(ChartTools.color(for: period))
                            .lineStyle(StrokeStyle(lineWidth: 1.2))
                    }
                }
            }
        }
        if let average {
            RuleMark(y: .value("Average", average))
                .foregroundStyle(.secondary.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                .annotation(position: .top, alignment: .trailing, spacing: 2) {
                    Text(verbatim: format(average))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
        }
        if showsExtremes, let high = series.high, let low = series.low, high.index != low.index {
            PointMark(x: .value("Time", x(high.index)), y: .value("Value", high.value))
                .foregroundStyle(tint)
                .symbolSize(40)
                .annotation(position: .top, spacing: 3) {
                    Text(verbatim: format(high.value))
                        .font(.caption2.weight(.semibold))
                }
            PointMark(x: .value("Time", x(low.index)), y: .value("Value", low.value))
                .foregroundStyle(tint)
                .symbolSize(40)
                .annotation(position: .bottom, spacing: 3) {
                    Text(verbatim: format(low.value))
                        .font(.caption2.weight(.semibold))
                }
        }
        if let measure, measure.0 != measure.1 {
            let (a, b) = (min(measure.0, measure.1), max(measure.0, measure.1))
            RectangleMark(xStart: .value("Time", x(a)), xEnd: .value("Time", x(b)))
                .foregroundStyle(tint.opacity(0.12))
            RuleMark(x: .value("Time", x(a)))
                .foregroundStyle(.secondary.opacity(0.5))
            RuleMark(x: .value("Time", x(b)))
                .foregroundStyle(.secondary.opacity(0.5))
            PointMark(x: .value("Time", x(a)), y: .value("Value", series.values[a]))
                .foregroundStyle(tint)
                .symbolSize(70)
            PointMark(x: .value("Time", x(b)), y: .value("Value", series.values[b]))
                .foregroundStyle(tint)
                .symbolSize(70)
        }
    }
}

struct ChartSelection<X: Plottable & Comparable>: ViewModifier {
    let isMeasuring: Bool
    @Binding var value: X?
    @Binding var range: ClosedRange<X>?

    func body(content: Content) -> some View {
        if isMeasuring {
            content.chartXSelection(range: $range)
        } else {
            content.chartXSelection(value: $value)
        }
    }
}

struct ChartToolsButton: View {
    @State private var tools = ChartTools.shared
    private let tip = ChartToolsTip()

    var body: some View {
        Button {
            tip.invalidate(reason: .actionPerformed)
            withAnimation(.snappy) {
                tools.isOn.toggle()
            }
        } label: {
            Image(systemName: "wrench.and.screwdriver.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(tools.isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .frame(width: 34, height: 34)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(tools.isOn ? .regular.tint(.accentColor).interactive() : .regular.interactive(), in: .circle)
        .accessibilityLabel("Chart tools")
        .accessibilityAddTraits(tools.isOn ? .isSelected : [])
        .popoverTip(tip)
        .task {
            for await status in tip.statusUpdates {
                if case .invalidated = status {
                    PriceAlertTip.isChartTipDone = true
                }
            }
        }
    }
}

struct ChartToolbar: View {
    var allowsIndicators = true
    @State private var tools = ChartTools.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    if allowsIndicators {
                        ForEach(ChartTools.periods, id: \.self) { period in
                            Chip(title: Text(verbatim: "SMA \(period)"), isOn: tools.averages.contains(period)) {
                                withAnimation(.snappy) {
                                    tools.toggle(period)
                                }
                            }
                        }
                    }
                    Chip(title: Text("High/low"), isOn: tools.showsExtremes) {
                        withAnimation(.snappy) {
                            tools.showsExtremes.toggle()
                        }
                    }
                    Chip(title: Text("Avg."), isOn: tools.showsAverage) {
                        withAnimation(.snappy) {
                            tools.showsAverage.toggle()
                        }
                    }
                    Chip(title: Text(verbatim: "Log"), isOn: tools.isLog) {
                        withAnimation(.snappy) {
                            tools.isLog.toggle()
                        }
                    }
                    if allowsIndicators {
                        Chip(title: Text(verbatim: "RSI"), isOn: tools.showsRSI) {
                            withAnimation(.snappy) {
                                tools.showsRSI.toggle()
                            }
                        }
                        Chip(title: Text(verbatim: "MACD"), isOn: tools.showsMACD) {
                            withAnimation(.snappy) {
                                tools.showsMACD.toggle()
                            }
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            Text("Hold and drag across the chart to measure.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }
}

struct MeasureReadout: View {
    let measure: ChartSeries.Measure
    let format: (Double) -> String
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 8) {
            PercentChange(percent: measure.percent)
            Text(verbatim: (measure.amount > 0 ? "+" : "") + format(measure.amount))
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(measure.percent >= 0 ? .green : .red)
            Text(verbatim: Duration.seconds(measure.interval).formatted(.units(allowed: [.days, .hours, .minutes], width: .wide, maximumUnitCount: 1).locale(locale)))
                .foregroundStyle(.secondary)
        }
    }
}

struct IndicatorPanels<X: Plottable & Comparable>: View {
    let series: ChartSeries
    let x: (Int) -> X
    let domain: ClosedRange<X>
    @State private var tools = ChartTools.shared

    var body: some View {
        if tools.showsRSI, series.count > 15 {
            let values = series.rsi()
            IndicatorPanel(title: "RSI 14") {
                Chart {
                    ForEach(series.values.indices, id: \.self) { index in
                        if let value = values[index] {
                            LineMark(x: .value("Time", x(index)), y: .value("RSI", value))
                                .foregroundStyle(.tint)
                                .lineStyle(StrokeStyle(lineWidth: 1.5))
                        }
                    }
                    RuleMark(y: .value("RSI", 70))
                        .foregroundStyle(.secondary.opacity(0.4))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    RuleMark(y: .value("RSI", 30))
                        .foregroundStyle(.secondary.opacity(0.4))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                }
                .chartXScale(domain: domain)
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(position: .trailing, values: [30, 70]) { value in
                        AxisValueLabel {
                            if let number = value.as(Int.self) {
                                Text(verbatim: "\(number)")
                                    .frame(width: ChartTools.labelWidth, alignment: .trailing)
                            }
                        }
                    }
                }
            }
        }
        if tools.showsMACD, series.count >= 35 {
            let macd = series.macd()
            IndicatorPanel(title: "MACD 12, 26, 9") {
                Chart {
                    ForEach(series.values.indices, id: \.self) { index in
                        if let bar = macd.histogram[index] {
                            BarMark(x: .value("Time", x(index)), y: .value("Histogram", bar))
                                .foregroundStyle(bar >= 0 ? Color.green.opacity(0.6) : Color.red.opacity(0.6))
                        }
                        if let value = macd.line[index] {
                            LineMark(x: .value("Time", x(index)), y: .value("MACD", value), series: .value("Series", "macd"))
                                .foregroundStyle(.tint)
                                .lineStyle(StrokeStyle(lineWidth: 1.5))
                        }
                        if let value = macd.signal[index] {
                            LineMark(x: .value("Time", x(index)), y: .value("Signal", value), series: .value("Series", "signal"))
                                .foregroundStyle(.orange)
                                .lineStyle(StrokeStyle(lineWidth: 1.2))
                        }
                    }
                    RuleMark(y: .value("MACD", 0))
                        .foregroundStyle(.secondary.opacity(0.4))
                }
                .chartXScale(domain: domain)
                .chartYAxis {
                    AxisMarks(position: .trailing, values: [0]) { _ in
                        AxisValueLabel {
                            Text(verbatim: "0")
                                .frame(width: ChartTools.labelWidth, alignment: .trailing)
                        }
                    }
                }
            }
        }
    }
}

private struct IndicatorPanel<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)
            content()
                .chartXAxis(.hidden)
                .chartLegend(.hidden)
                .frame(height: 70)
        }
    }
}

struct ChartStats: View {
    let series: ChartSeries
    let format: (Double) -> String
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            stat("Return", percent(series.periodReturn), tint: series.periodReturn.map { $0 >= 0 ? Color.green : .red })
            stat("High", series.high.map { format($0.value) })
            stat("Low", series.low.map { format($0.value) })
            stat("Volatility", percent(series.volatility, signed: false))
            stat("Max drawdown", percent(series.maxDrawdown), tint: .red)
        }
    }

    private func percent(_ value: Double?, signed: Bool = true) -> String? {
        value.map { ($0 / 100).formatted(.percent.sign(strategy: signed ? .always() : .automatic).precision(.fractionLength(1)).locale(locale)) }
    }

    private func stat(_ title: LocalizedStringKey, _ value: String?, tint: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(verbatim: value ?? "-")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(value == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(tint ?? .primary))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
