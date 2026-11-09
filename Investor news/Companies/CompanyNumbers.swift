import Charts
import SwiftUI

struct CompanyNumbersView: View {
    let company: Company
    let profile: CompanyProfile?
    @Environment(\.locale) private var locale
    @State private var years: [FinancialYear] = []
    @State private var hasLoaded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                CompanyContextHeader(company: company)

                if let profile {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "The share")
                        StatGrid(stats: shareStats(profile))
                    }
                    ReturnBars(returns: profile.defaultInstrument?.returns)
                    let valuation = valuationStats(profile)
                    if !valuation.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionTitle(title: "Valuation now")
                            StatGrid(stats: valuation)
                        }
                    }
                }

                if !years.isEmpty {
                    FinancialChart(years: Array(years.suffix(6)))
                    let recent = Array(years.suffix(4))
                    FigureTable(title: "Income statement", years: recent, rows: incomeRows, unit: Text("Millions of \(years.last?.currency ?? "DKK")"))
                    FigureTable(title: "Balance sheet", years: recent, rows: balanceRows)
                    FigureTable(title: "Multiples at year end", years: recent, rows: multipleRows)
                    Text("Full-year figures in \(years.last?.currency ?? "DKK"). Source: Inderes.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                } else if hasLoaded {
                    Text("No annual figures available for this company.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 120)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Key figures"))
        .task {
            guard !hasLoaded, let slug = company.slug else { return }
            years = (try? await InderesAPI.companyFinancials(slug)) ?? []
            hasLoaded = true
        }
    }

    private func shareStats(_ profile: CompanyProfile) -> [Stat] {
        let data = profile.defaultInstrument?.priceData
        let currency = profile.currency
        var stats: [Stat] = []
        if let price = profile.price {
            stats.append(Stat(id: "price", label: "Price", value: CompanyFormat.price(price, locale: locale) + " " + currency))
        }
        if let change = data?.diff1dPercentage {
            stats.append(Stat(id: "today", label: "\(Browse.sentence(TradingDay.moveLabel(data?.updatedAt, locale: locale), locale: locale))", value: CompanyFormat.percent(change, locale: locale, digits: 2, signed: true), color: change >= 0 ? .green : .red))
        }
        if let cap = profile.marketCap {
            stats.append(Stat(id: "cap", label: "Market value", value: CompanyFormat.compactMoney(cap, currency: currency, locale: locale)))
        }
        if let shares = profile.shares {
            stats.append(Stat(id: "shares", label: "Shares", value: CompanyFormat.compact(shares, locale: locale)))
        }
        if let turnover = data?.dailyTurnover {
            stats.append(Stat(id: "turnover", label: "Turnover today", value: CompanyFormat.compactMoney(turnover, currency: currency, locale: locale)))
        }
        if let volume = data?.dailyVolume {
            stats.append(Stat(id: "volume", label: "Shares traded", value: volume.formatted(.number.precision(.fractionLength(0)).locale(locale))))
        }
        if let low = data?.dayLowPrice {
            stats.append(Stat(id: "dayLow", label: "Day low", value: CompanyFormat.price(low, locale: locale)))
        }
        if let high = data?.dayHighPrice {
            stats.append(Stat(id: "dayHigh", label: "Day high", value: CompanyFormat.price(high, locale: locale)))
        }
        if let low = data?.yearLowPrice {
            stats.append(Stat(id: "yearLow", label: "52-week low", value: CompanyFormat.price(low, locale: locale)))
        }
        if let high = data?.yearHighPrice {
            stats.append(Stat(id: "yearHigh", label: "52-week high", value: CompanyFormat.price(high, locale: locale)))
        }
        if let short = profile.defaultInstrument?.shortInterest {
            stats.append(Stat(id: "short", label: "Shorted", value: CompanyFormat.percent(short, locale: locale, digits: 2)))
        }
        return stats
    }

    private func valuationStats(_ profile: CompanyProfile) -> [Stat] {
        let fundamentals = profile.defaultInstrument?.fundamentalData
        var stats: [Stat] = []
        if let eps = fundamentals?.eps {
            if let pe = profile.priceToEarnings {
                stats.append(Stat(id: "pe", label: "P/E", value: CompanyFormat.ratio(pe, locale: locale)))
            } else {
                stats.append(Stat(id: "pe", label: "P/E", value: String(localized: LocalizedStringResource("Loss", locale: locale)), color: .red))
            }
            stats.append(Stat(id: "eps", label: "Earnings per share", value: eps.formatted(.number.precision(.fractionLength(2)).locale(locale)), color: eps < 0 ? .red : nil))
        }
        if let cap = profile.marketCap, let sales = fundamentals?.sales, sales > 0 {
            stats.append(Stat(id: "ps", label: "P/S", value: CompanyFormat.ratio(cap / sales, locale: locale)))
        }
        if let ebit = fundamentals?.ebit, let sales = fundamentals?.sales, sales > 0 {
            let margin = ebit / sales * 100
            stats.append(Stat(id: "margin", label: "EBIT margin", value: CompanyFormat.percent(margin, locale: locale), color: margin < 0 ? .red : nil))
        }
        if let yield = profile.dividendYield {
            stats.append(Stat(id: "yield", label: "Dividend yield", value: CompanyFormat.percent(yield, locale: locale)))
        }
        if let dividend = fundamentals?.dividend {
            stats.append(Stat(id: "dps", label: "Dividend per share", value: CompanyFormat.money(dividend, currency: profile.currency, locale: locale)))
        }
        return stats
    }

    private var incomeRows: [FigureRow] {
        [
            FigureRow(id: "revenue", label: "Revenue") { amount($0.revenue) },
            FigureRow(id: "ebitda", label: "EBITDA") { amount($0.ebitda) },
            FigureRow(id: "ebit", label: "EBIT") { amount($0.ebitReported) },
            FigureRow(id: "margin", label: "EBIT margin") { share($0.ebitPercent) },
            FigureRow(id: "ptp", label: "Pre-tax profit") { amount($0.ptp) },
            FigureRow(id: "net", label: "Net profit") { amount($0.netIncome) },
            FigureRow(id: "eps", label: "EPS") { decimal($0.epsReported) },
            FigureRow(id: "dps", label: "Dividend per share") { decimal($0.dividend) },
        ]
    }

    private var balanceRows: [FigureRow] {
        [
            FigureRow(id: "equity", label: "Equity ratio") { share($0.equityRatio) },
            FigureRow(id: "gearing", label: "Gearing") { share($0.gearingRatio) },
            FigureRow(id: "roe", label: "Return on equity") { share($0.roe) },
            FigureRow(id: "roi", label: "Return on capital") { share($0.roi) },
        ]
    }

    private var multipleRows: [FigureRow] {
        [
            FigureRow(id: "pe", label: "P/E") { multiple($0.pe) },
            FigureRow(id: "evEbit", label: "EV/EBIT") { multiple($0.evEbit) },
            FigureRow(id: "evEbitda", label: "EV/EBITDA") { multiple($0.evEbitda) },
            FigureRow(id: "evSales", label: "EV/Sales") { multiple($0.evSales) },
            FigureRow(id: "pb", label: "P/B") { multiple($0.pb) },
            FigureRow(id: "yield", label: "Dividend yield") { share($0.dividendYield) },
            FigureRow(id: "cap", label: "Market value, millions") { amount($0.marketCap) },
            FigureRow(id: "price", label: "Share price") { decimal($0.sharePrice) },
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

struct Stat: Identifiable {
    let id: String
    let label: LocalizedStringKey
    let value: String
    var color: Color?
}

struct StatGrid: View {
    let stats: [Stat]

    var body: some View {
        LazyVGrid(columns: Browse.columns, alignment: .leading, spacing: 18) {
            ForEach(stats) { stat in
                VStack(alignment: .leading, spacing: 3) {
                    Text(stat.label)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(verbatim: stat.value)
                        .font(.system(.headline, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(stat.color ?? .primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .panel()
    }
}

private struct ReturnBars: View {
    let returns: CompanyProfile.Instrument.Returns?
    @Environment(\.locale) private var locale

    var body: some View {
        let entries: [(id: String, title: LocalizedStringKey, value: Double?)] = [
            ("day", "1 day", returns?.day),
            ("week", "1 week", returns?.week),
            ("month", "1 month", returns?.month),
            ("quarter", "3 months", returns?.threeMonths),
            ("half", "6 months", returns?.sixMonths),
            ("ytd", "Year to date", returns?.ytd),
            ("year", "1 year", returns?.year),
            ("three", "3 years", returns?.threeYears),
            ("five", "5 years", returns?.fiveYears),
            ("ten", "10 years", returns?.tenYears),
        ]
        let shown = entries.compactMap { entry in entry.value.map { (id: entry.id, title: entry.title, value: $0) } }
        let scale = shown.map { abs($0.value).squareRoot() }.max() ?? 1
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Returns")
                VStack(spacing: 12) {
                    ForEach(shown, id: \.id) { entry in
                        HStack(spacing: 12) {
                            Text(entry.title)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(width: 96, alignment: .leading)
                            DivergingBar(value: (entry.value >= 0 ? 1 : -1) * abs(entry.value).squareRoot(), scale: max(scale, 0.0001))
                                .frame(height: 8)
                            Text(verbatim: CompanyFormat.percent(entry.value, locale: locale, signed: true))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(entry.value >= 0 ? .green : .red)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .frame(width: 78, alignment: .trailing)
                        }
                    }
                }
                .panel()
            }
        }
    }
}

private enum FinancialMetric: String, CaseIterable, Identifiable {
    case revenue, ebit, netIncome, eps, dividend

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .revenue: "Revenue"
        case .ebit: "EBIT"
        case .netIncome: "Net profit"
        case .eps: "EPS"
        case .dividend: "Dividend"
        }
    }

    var isAmount: Bool {
        switch self {
        case .revenue, .ebit, .netIncome: true
        case .eps, .dividend: false
        }
    }

    func value(_ year: FinancialYear) -> Double? {
        switch self {
        case .revenue: year.revenue
        case .ebit: year.ebitReported
        case .netIncome: year.netIncome
        case .eps: year.epsReported
        case .dividend: year.dividend
        }
    }
}

private struct FinancialChart: View {
    let years: [FinancialYear]
    @Environment(\.locale) private var locale
    @State private var metric = FinancialMetric.revenue

    var body: some View {
        let points = years.compactMap { year -> (year: Int, value: Double)? in
            guard let label = year.year, let value = metric.value(year) else { return nil }
            return (year: label, value: value)
        }
        let latest = points.last?.year
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Development")
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(FinancialMetric.allCases) { entry in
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
                if points.count >= 2, let last = points.last, let previous = points.dropLast().last, previous.value > 0, last.value > 0 {
                    HStack(spacing: 6) {
                        PercentChange(percent: (last.value / previous.value - 1) * 100)
                        Text("against \(String(previous.year))")
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
                if points.isEmpty {
                    Text("No figures")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 190)
                } else {
                    Chart(points, id: \.year) { point in
                        BarMark(x: .value("Year", String(point.year)), y: .value("Value", point.value))
                            .foregroundStyle(point.value < 0 ? Color.red : Color.accentColor.opacity(point.year == latest ? 1 : 0.4))
                            .cornerRadius(6)
                            .annotation(position: point.value >= 0 ? .top : .bottom, spacing: 4) {
                                Text(verbatim: label(point.value))
                                    .font(.caption2.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                    }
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
        metric.isAmount ? CompanyFormat.compact(value, locale: locale) : value.formatted(.number.precision(.fractionLength(2)).locale(locale))
    }
}

struct FigureValue {
    let text: String
    let isNegative: Bool
}

struct FigureRow: Identifiable {
    let id: String
    let label: LocalizedStringKey
    let value: (FinancialYear) -> FigureValue?
}

struct FigureTable: View {
    let title: LocalizedStringKey
    let years: [FinancialYear]
    let rows: [FigureRow]
    var unit: Text?

    var body: some View {
        let rows = rows.filter { row in years.contains { row.value($0) != nil } }
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: title)
                Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 11) {
                    GridRow {
                        (unit ?? Text(verbatim: ""))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(width: 112, alignment: .leading)
                            .gridColumnAlignment(.leading)
                        ForEach(years) { year in
                            Text(verbatim: year.year.map(String.init) ?? "")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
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
                                .frame(width: 112, alignment: .leading)
                            ForEach(years) { year in
                                let value = row.value(year)
                                Text(verbatim: value?.text ?? "–")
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
