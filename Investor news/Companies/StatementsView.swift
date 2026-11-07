import Charts
import SwiftUI

struct StatementsView: View {
    private enum Mode: Hashable {
        case years, quarters
    }

    let company: Company
    @State private var statements: Statements?
    @State private var hasLoaded = false
    @State private var mode = Mode.years
    @State private var window = 0
    @State private var csv: URL?
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                CompanyContextHeader(company: company)
                if let statements, !statements.isEmpty {
                    Picker("Period", selection: $mode) {
                        Text("Years").tag(Mode.years)
                        Text("Quarters").tag(Mode.quarters)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.large)
                    .disabled(statements.quarters.isEmpty)
                    let windows = windows(statements)
                    if windows.count > 1 {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(Array(windows.enumerated()), id: \.offset) { index, columns in
                                    Chip(title: Text("\(columns.first!.label) to \(columns.last!.label)"), isOn: window == index) {
                                        withAnimation(.snappy) {
                                            window = index
                                        }
                                    }
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                        .scrollClipDisabled()
                    }
                    let columns = columnsShown(statements, windows: windows)
                    StatementChart(periods: mode == .years ? Array(statements.years.suffix(6)) : Array(statements.quarters.suffix(8)), currency: statements.currency)
                    StatementTable(title: "Income statement", columns: columns, rows: incomeRows, unit: Text("Millions of \(statements.currency)"))
                    StatementTable(title: "Margins and growth", columns: columns, rows: marginRows)
                    StatementTable(title: "Balance and returns", columns: columns, rows: balanceRows)
                    StatementTable(title: "Valuation at period end", columns: columns, rows: multipleRows)
                    if mode == .quarters, statements.quarters.isEmpty {
                        Text("No quarterly figures for this company.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }
                    Text("Source: Inderes. Quarterly figures as reported. TTM is the sum of the last four quarters, with ratios from the latest quarter. Growth is against the same period a year earlier.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                } else if hasLoaded {
                    ContentUnavailableView("No figures available for this company.", systemImage: "list.bullet.rectangle.portrait")
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 160)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Financial statements"))
        .toolbar {
            if let csv {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: csv) {
                        Label("Export CSV", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .onChange(of: mode) {
            window = 0
        }
        .task {
            guard !hasLoaded, let slug = company.slug else { return }
            let loaded = try? await InderesAPI.statements(slug)
            statements = loaded
            hasLoaded = true
            if let loaded, !loaded.isEmpty {
                csv = loaded.csv(company: company.name)
            }
        }
    }

    private func windows(_ statements: Statements) -> [[StatementPeriod]] {
        let periods = mode == .years ? statements.years : statements.quarters
        guard !periods.isEmpty else { return [] }
        var result: [[StatementPeriod]] = []
        var end = periods.count
        while end > 0 {
            let start = max(0, end - 4)
            result.append(Array(periods[start..<end]))
            end = start
        }
        return result
    }

    private func columnsShown(_ statements: Statements, windows: [[StatementPeriod]]) -> [StatementPeriod] {
        guard windows.indices.contains(window) else { return windows.first ?? [] }
        var columns = windows[window]
        if mode == .quarters, window == 0, let trailing = statements.trailing {
            columns.append(trailing)
        }
        return columns
    }

    private var incomeRows: [StatementRow] {
        [
            StatementRow(id: "revenue", label: "Revenue") { amount($0.figures.revenue) },
            StatementRow(id: "ebitda", label: "EBITDA") { amount($0.figures.ebitda) },
            StatementRow(id: "ebit", label: "EBIT") { amount($0.figures.ebitReported) },
            StatementRow(id: "ptp", label: "Pre-tax profit") { amount($0.figures.ptp) },
            StatementRow(id: "net", label: "Net profit") { amount($0.figures.netIncome) },
            StatementRow(id: "eps", label: "EPS") { decimal($0.figures.epsReported) },
            StatementRow(id: "dps", label: "Dividend per share") { decimal($0.figures.dividend) },
        ]
    }

    private var marginRows: [StatementRow] {
        [
            StatementRow(id: "growth", label: "Revenue growth") { signedPercent($0.revenueGrowth) },
            StatementRow(id: "ebitGrowth", label: "EBIT growth") { signedPercent($0.ebitGrowth) },
            StatementRow(id: "ebitdaMargin", label: "EBITDA margin") { share($0.ebitdaMargin) },
            StatementRow(id: "ebitMargin", label: "EBIT margin") { share($0.ebitMargin) },
            StatementRow(id: "netMargin", label: "Net margin") { share($0.netMargin) },
            StatementRow(id: "payout", label: "Payout ratio") { share($0.figures.payoutRatio) },
        ]
    }

    private var balanceRows: [StatementRow] {
        [
            StatementRow(id: "equity", label: "Equity ratio") { share($0.figures.equityRatio) },
            StatementRow(id: "gearing", label: "Gearing") { share($0.figures.gearingRatio) },
            StatementRow(id: "roe", label: "Return on equity") { share($0.figures.roe) },
            StatementRow(id: "roi", label: "Return on capital") { share($0.figures.roi) },
        ]
    }

    private var multipleRows: [StatementRow] {
        [
            StatementRow(id: "pe", label: "P/E") { multiple($0.figures.pe) },
            StatementRow(id: "evEbit", label: "EV/EBIT") { multiple($0.figures.evEbit) },
            StatementRow(id: "evEbitda", label: "EV/EBITDA") { multiple($0.figures.evEbitda) },
            StatementRow(id: "evSales", label: "EV/Sales") { multiple($0.figures.evSales) },
            StatementRow(id: "pb", label: "P/B") { multiple($0.figures.pb) },
            StatementRow(id: "yield", label: "Dividend yield") { share($0.figures.dividendYield) },
            StatementRow(id: "cap", label: "Market value, millions") { amount($0.figures.marketCap) },
            StatementRow(id: "price", label: "Share price") { decimal($0.figures.sharePrice) },
        ]
    }

    private func amount(_ value: Double?) -> FigureValue? {
        value.map { value in
            let millions = value / 1_000_000
            return FigureValue(text: millions.formatted(.number.precision(.fractionLength(abs(millions) < 100 ? 1 : 0)).locale(locale)), isNegative: value < 0)
        }
    }

    private func share(_ value: Double?) -> FigureValue? {
        value.map { FigureValue(text: CompanyFormat.percent($0 * 100, locale: locale), isNegative: $0 < 0) }
    }

    private func signedPercent(_ value: Double?) -> FigureValue? {
        value.map { FigureValue(text: CompanyFormat.percent($0, locale: locale, signed: true), isNegative: $0 < 0) }
    }

    private func decimal(_ value: Double?) -> FigureValue? {
        value.map { FigureValue(text: $0.formatted(.number.precision(.fractionLength(2)).locale(locale)), isNegative: $0 < 0) }
    }

    private func multiple(_ value: Double?) -> FigureValue? {
        guard let value else { return nil }
        if value < 0 {
            return FigureValue(text: String(localized: LocalizedStringResource("neg.", locale: locale)), isNegative: true)
        }
        return FigureValue(text: CompanyFormat.ratio(value, locale: locale), isNegative: false)
    }
}

struct StatementRow: Identifiable {
    let id: String
    let label: LocalizedStringKey
    let value: (StatementPeriod) -> FigureValue?
}

struct StatementTable: View {
    let title: LocalizedStringKey
    let columns: [StatementPeriod]
    let rows: [StatementRow]
    var unit: Text?

    var body: some View {
        let rows = rows.filter { row in columns.contains { row.value($0) != nil } }
        if !rows.isEmpty, !columns.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: title)
                Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 11) {
                    GridRow {
                        (unit ?? Text(verbatim: ""))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(width: 104, alignment: .leading)
                            .gridColumnAlignment(.leading)
                        ForEach(columns) { column in
                            Text(verbatim: column.label)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(column.kind == .trailing ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    ForEach(rows) { row in
                        Divider()
                        GridRow {
                            Text(row.label)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .minimumScaleFactor(0.85)
                                .frame(width: 104, alignment: .leading)
                            ForEach(columns) { column in
                                let value = row.value(column)
                                Text(verbatim: value?.text ?? "-")
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(value?.isNegative == true ? AnyShapeStyle(.red) : value == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                            }
                        }
                    }
                }
                .panel()
            }
        }
    }
}

private enum StatementMetric: String, CaseIterable, Identifiable {
    case revenue, ebitda, ebit, netIncome, eps, dividend, ebitMargin

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .revenue: "Revenue"
        case .ebitda: "EBITDA"
        case .ebit: "EBIT"
        case .netIncome: "Net profit"
        case .eps: "EPS"
        case .dividend: "Dividend"
        case .ebitMargin: "EBIT margin"
        }
    }

    var isAmount: Bool {
        switch self {
        case .revenue, .ebitda, .ebit, .netIncome: true
        default: false
        }
    }

    func value(_ period: StatementPeriod) -> Double? {
        switch self {
        case .revenue: period.figures.revenue
        case .ebitda: period.figures.ebitda
        case .ebit: period.figures.ebitReported
        case .netIncome: period.figures.netIncome
        case .eps: period.figures.epsReported
        case .dividend: period.figures.dividend
        case .ebitMargin: period.ebitMargin.map { $0 * 100 }
        }
    }
}

private struct StatementChart: View {
    let periods: [StatementPeriod]
    let currency: String
    @State private var metric = StatementMetric.revenue
    @Environment(\.locale) private var locale

    var body: some View {
        let points = periods.compactMap { period -> (label: String, value: Double)? in
            metric.value(period).map { (period.label, $0) }
        }
        let latest = points.last?.label
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Development")
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(StatementMetric.allCases) { entry in
                        Chip(title: Text(entry.title), isOn: metric == entry) {
                            withAnimation(.snappy) {
                                metric = entry
                            }
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            VStack(alignment: .leading, spacing: 14) {
                if points.isEmpty {
                    Text("No figures")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 190)
                } else {
                    Chart(points, id: \.label) { point in
                        BarMark(x: .value("Period", point.label), y: .value("Value", point.value))
                            .foregroundStyle(point.value < 0 ? Color.red : Color.accentColor.opacity(point.label == latest ? 1 : 0.4))
                            .cornerRadius(6)
                            .annotation(position: point.value >= 0 ? .top : .bottom, spacing: 4) {
                                Text(verbatim: label(point.value))
                                    .font(.caption2.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                    }
                    .chartXScale(domain: points.map(\.label))
                    .chartYAxis(.hidden)
                    .chartXAxis {
                        AxisMarks { _ in
                            AxisValueLabel()
                        }
                    }
                    .frame(height: 190)
                }
            }
            .panel()
        }
    }

    private func label(_ value: Double) -> String {
        switch metric {
        case .ebitMargin: CompanyFormat.percent(value, locale: locale)
        default: metric.isAmount ? CompanyFormat.compact(value, locale: locale) : value.formatted(.number.precision(.fractionLength(2)).locale(locale))
        }
    }
}
