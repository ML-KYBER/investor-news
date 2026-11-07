import Charts
import SwiftUI

struct PortfolioCard: View {
    let positions: [Holdings.Position]
    let summary: Holdings.Summary
    let index: Double?
    let names: [String: String]
    @Environment(\.locale) private var locale

    var body: some View {
        let counted = positions.filter { $0.holding.currency == summary.currency }
        let total = summary.value
        let bought = counted.filter { $0.holding.buyPrice != nil }
        let cost = bought.reduce(0) { $0 + ($1.holding.buyPrice ?? 0) * $1.holding.shares }
        let gain = bought.reduce(0) { $0 + ($1.returnMoney ?? 0) }
        let movers = counted.filter { ($0.dayChange ?? 0) != 0 }.sorted { abs($0.dayChange ?? 0) > abs($1.dayChange ?? 0) }
        let largest = counted.max { $0.value < $1.value }
        VStack(alignment: .leading, spacing: 14) {
            PortfolioTiles(summary: summary, index: index)
            LazyVGrid(columns: Browse.columns, spacing: 12) {
                if cost > 0 {
                    FactTile(title: Text("Since purchase"), symbol: "arrow.up.right.circle") {
                        Text(verbatim: gain.formatted(.currency(code: summary.currency).sign(strategy: .always()).precision(.fractionLength(0)).locale(locale)))
                            .font(.system(.title2, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(tint(gain))
                    } detail: {
                        HStack(spacing: 4) {
                            Text(verbatim: (gain / cost).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(1)).locale(locale)))
                                .fontWeight(.semibold)
                                .foregroundStyle(tint(gain))
                            if bought.count < counted.count {
                                Text("\(bought.count) of \(counted.count) with a buy price")
                            }
                        }
                    }
                }
                if let largest, total > 0 {
                    FactTile(title: Text("Largest position"), symbol: "chart.pie") {
                        Text(verbatim: (largest.value / total).formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                            .font(.system(.title2, design: .rounded).weight(.bold))
                            .monospacedDigit()
                    } detail: {
                        Text(verbatim: names[largest.holding.slug] ?? largest.holding.slug)
                            .lineLimit(1)
                    }
                }
            }
            if !movers.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("What moved it today")
                        .font(.headline)
                    ForEach(Array(movers.prefix(4).enumerated()), id: \.element.id) { index, position in
                        if index > 0 {
                            Divider()
                        }
                        let amount = position.dayChange ?? 0
                        HStack(spacing: 10) {
                            Image(systemName: amount >= 0 ? "arrow.up.right" : "arrow.down.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(tint(amount))
                                .frame(width: 16)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: names[position.holding.slug] ?? position.holding.slug)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                if let change = position.change {
                                    Text(verbatim: (change / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale)))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 8)
                            Text(verbatim: amount.formatted(.currency(code: summary.currency).sign(strategy: .always()).precision(.fractionLength(0)).locale(locale)))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(tint(amount))
                        }
                    }
                    if movers.count > 4 {
                        let rest = movers.dropFirst(4).reduce(0) { $0 + ($1.dayChange ?? 0) }
                        Divider()
                        HStack {
                            Text("\(movers.count - 4) others")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(verbatim: rest.formatted(.currency(code: summary.currency).sign(strategy: .always()).precision(.fractionLength(0)).locale(locale)))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(tint(rest))
                        }
                    }
                }
                .panel()
            }
            if total > 0 {
                AllocationBar(slices: counted.sorted { $0.value > $1.value }.map { (name: names[$0.holding.slug] ?? $0.holding.slug, fraction: $0.value / total) })
            }
            NavigationLink {
                PortfolioRiskPage(positions: counted, names: names, currency: summary.currency)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.tint)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Risk and allocation")
                            .font(.body.weight(.semibold))
                        Text("Swings, worst fall, how your stocks move together")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .panel()
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    private func tint(_ value: Double) -> Color {
        value > 0 ? .green : value < 0 ? .red : .primary
    }
}

struct AllocationBar: View {
    let slices: [(name: String, fraction: Double)]
    @Environment(\.locale) private var locale

    var body: some View {
        let shown = Array(slices.prefix(5))
        let rest = slices.dropFirst(5).reduce(0) { $0 + $1.fraction }
        VStack(alignment: .leading, spacing: 10) {
            Text("Allocation")
                .font(.headline)
            GeometryReader { geometry in
                HStack(spacing: 2) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { index, slice in
                        Rectangle()
                            .fill(color(index))
                            .frame(width: max(geometry.size.width * slice.fraction - 2, 2))
                    }
                    if rest > 0 {
                        Rectangle()
                            .fill(Color.secondary.opacity(0.3))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(height: 14)
            .clipShape(.capsule)
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 6) {
                ForEach(Array(shown.enumerated()), id: \.offset) { index, slice in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(color(index))
                            .frame(width: 8, height: 8)
                        Text(verbatim: slice.name)
                            .lineLimit(1)
                        Text(verbatim: slice.fraction.formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .font(.caption)
                }
                if rest > 0 {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.secondary.opacity(0.3))
                            .frame(width: 8, height: 8)
                        Text("Others")
                        Text(verbatim: rest.formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .font(.caption)
                }
            }
        }
        .panel()
    }

    private func color(_ index: Int) -> Color {
        Color.accentColor.opacity(1 - Double(index) * 0.16)
    }
}

struct PortfolioRiskPage: View {
    let positions: [Holdings.Position]
    let names: [String: String]
    let currency: String
    @State private var risk = PortfolioRisk.shared
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if let report = risk.report {
                    RiskCurve(report: report)
                        .panel()
                    VStack(alignment: .leading, spacing: 11) {
                        ForEach(sentences(report)) { line in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Image(systemName: line.symbol)
                                    .font(.footnote.weight(.bold))
                                    .foregroundStyle(line.tint)
                                    .frame(width: 18)
                                Text(line.text)
                                    .font(.subheadline)
                            }
                        }
                    }
                    .panel()
                    LazyVGrid(columns: Browse.columns, spacing: 12) {
                        FactTile(title: Text("Volatility"), symbol: "waveform") {
                            figure(report.volatility.map { percent($0, signed: false) })
                        } detail: {
                            if let market = report.marketVolatility {
                                Text("C25 \(percent(market, signed: false))")
                            } else {
                                Text("Per year")
                            }
                        }
                        FactTile(title: Text("Worst fall"), symbol: "arrow.down.right.circle") {
                            figure(report.drawdown.map { percent($0.percent) }, tint: .red)
                        } detail: {
                            if let drawdown = report.drawdown {
                                Text(verbatim: drawdown.from.formatted(.dateTime.day().month(.abbreviated).locale(locale)) + " til " + drawdown.to.formatted(.dateTime.day().month(.abbreviated).locale(locale)))
                            } else {
                                Text("Past year")
                            }
                        }
                        FactTile(title: Text("Beta to C25"), symbol: "arrow.left.and.right") {
                            figure(report.beta.map { $0.formatted(.number.precision(.fractionLength(2)).locale(locale)) })
                        } detail: {
                            Text("Your move per 1 % in C25")
                        }
                        FactTile(title: Text("Largest position"), symbol: "chart.pie") {
                            figure(percent(report.largest.value, signed: false))
                        } detail: {
                            Text(verbatim: report.largest.name)
                                .lineLimit(1)
                        }
                    }
                    if !report.pairs.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("How your stocks move together")
                                .font(.headline)
                            ForEach(Array(report.pairs.prefix(5).enumerated()), id: \.element.id) { index, pair in
                                if index > 0 {
                                    Divider()
                                }
                                HStack(spacing: 10) {
                                    Text(verbatim: pair.a + " og " + pair.b)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                    Spacer(minLength: 8)
                                    CorrelationBar(value: pair.correlation)
                                    Text(verbatim: pair.correlation.formatted(.number.precision(.fractionLength(2)).locale(locale)))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                        .frame(width: 44, alignment: .trailing)
                                }
                            }
                        }
                        .panel()
                    }
                    if !report.volatilities.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Swings per stock")
                                .font(.headline)
                            ForEach(Array(report.volatilities.enumerated()), id: \.element.slug) { index, entry in
                                if index > 0 {
                                    Divider()
                                }
                                HStack {
                                    Text(verbatim: entry.name)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(verbatim: percent(entry.value, signed: false))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                }
                            }
                        }
                        .panel()
                    }
                    Text("Based on daily prices for the past year (\(report.days) trading days), weighted by today's values. Volatility is annualised. \(report.excluded) positions without price history are left out.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                } else if risk.isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                } else {
                    ContentUnavailableView("Not enough price history yet", systemImage: "waveform.path.ecg", description: Text("The risk figures need about a month of daily prices for your positions."))
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Risk"))
        .refreshable {
            await risk.load(positions: positions, names: names, force: true)
        }
        .task {
            await risk.load(positions: positions, names: names)
        }
    }

    private struct Line: Identifiable {
        let id: Int
        let symbol: String
        let tint: Color
        let text: LocalizedStringKey
    }

    private func sentences(_ report: RiskReport) -> [Line] {
        var lines: [Line] = []
        let share = percent(report.largest.value, signed: false)
        if report.largest.value >= 40 {
            lines.append(Line(id: 1, symbol: "chart.pie.fill", tint: .orange, text: "\(report.largest.name) is \(share) of your portfolio, a lot on one stock."))
        } else {
            lines.append(Line(id: 1, symbol: "chart.pie", tint: .secondary, text: "\(report.largest.name) is your largest position at \(share)."))
        }
        if positions.count > 3 {
            lines.append(Line(id: 2, symbol: "square.stack.3d.up", tint: report.topThreeShare >= 75 ? .orange : .secondary, text: "Your three largest make up \(percent(report.topThreeShare, signed: false))."))
        }
        if let volatility = report.volatility, let market = report.marketVolatility, market > 0 {
            let ratio = volatility / market
            let own = percent(volatility, signed: false)
            let index = percent(market, signed: false)
            if ratio > 1.25 {
                lines.append(Line(id: 3, symbol: "waveform", tint: .orange, text: "Your portfolio swings more than C25: about \(own) a year against \(index)."))
            } else if ratio < 0.8 {
                lines.append(Line(id: 3, symbol: "waveform", tint: .green, text: "Your portfolio is calmer than C25: about \(own) a year against \(index)."))
            } else {
                lines.append(Line(id: 3, symbol: "waveform", tint: .secondary, text: "Your portfolio swings roughly like C25: about \(own) a year against \(index)."))
            }
        }
        if let drawdown = report.drawdown {
            lines.append(Line(id: 4, symbol: "arrow.down.right", tint: .red, text: "Worst fall in the past year: \(percent(drawdown.percent)), from \(drawdown.from.formatted(.dateTime.day().month(.wide).locale(locale))) to \(drawdown.to.formatted(.dateTime.day().month(.wide).locale(locale)))."))
        }
        if let beta = report.beta {
            lines.append(Line(id: 5, symbol: "arrow.left.and.right", tint: .secondary, text: "When C25 moves 1 %, your portfolio tends to move \(beta.formatted(.number.precision(.fractionLength(1)).locale(locale))) %."))
        }
        if let strongest = report.pairs.first {
            if strongest.correlation >= 0.6 {
                lines.append(Line(id: 6, symbol: "link", tint: .orange, text: "\(strongest.a) and \(strongest.b) move together (\(strongest.correlation.formatted(.number.precision(.fractionLength(2)).locale(locale))))."))
            } else if strongest.correlation < 0.5 {
                lines.append(Line(id: 6, symbol: "link", tint: .green, text: "Your stocks move fairly independently of each other."))
            }
        }
        if let restless = report.volatilities.first, report.volatilities.count > 1 {
            lines.append(Line(id: 7, symbol: "bolt", tint: .secondary, text: "\(restless.name) is your most restless stock, swinging about \(percent(restless.value, signed: false)) a year."))
        }
        return lines
    }

    private func percent(_ value: Double, signed: Bool = true) -> String {
        (value / 100).formatted(.percent.sign(strategy: signed ? .always() : .automatic).precision(.fractionLength(1)).locale(locale))
    }

    private func figure(_ text: String?, tint: Color = .primary) -> some View {
        Text(verbatim: text ?? "-")
            .font(.system(.title2, design: .rounded).weight(.bold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(text == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(tint))
    }
}

private struct CorrelationBar: View {
    let value: Double

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.quaternary)
                Capsule()
                    .fill(value >= 0 ? Color.accentColor : Color.red)
                    .frame(width: max(width * min(abs(value), 1), 4))
            }
        }
        .frame(width: 70, height: 6)
    }
}

private struct RiskCurve: View {
    let report: RiskReport
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Past year, indexed to 100")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Chart {
                ForEach(report.marketCurve) { point in
                    LineMark(x: .value("Date", point.date), y: .value("Index", point.price), series: .value("Series", "C25"))
                        .foregroundStyle(Color.secondary.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                }
                ForEach(report.curve) { point in
                    LineMark(x: .value("Date", point.date), y: .value("Index", point.price), series: .value("Series", "Portfolio"))
                        .foregroundStyle(.tint)
                        .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round))
                }
                RuleMark(y: .value("Index", 100))
                    .foregroundStyle(Color.secondary.opacity(0.4))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(.secondary.opacity(0.2))
                    AxisValueLabel()
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).locale(locale))
                }
            }
            .frame(height: 180)
            HStack(spacing: 14) {
                legend(color: .accentColor, title: "Your portfolio")
                legend(color: Color.secondary.opacity(0.6), title: "C25")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func legend(color: Color, title: LocalizedStringKey) -> some View {
        HStack(spacing: 5) {
            Capsule()
                .fill(color)
                .frame(width: 14, height: 3)
            Text(title)
        }
    }
}
