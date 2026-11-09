import SwiftUI

struct EstimatesView: View {
    let company: Company
    let profile: CompanyProfile?
    @State private var estimates = OwnEstimates.shared
    @State private var statements: Statements?
    @State private var hasLoaded = false
    @FocusState private var focused: String?
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                CompanyContextHeader(company: company)
                if let statements, let slug = company.slug {
                    let actuals = Array(statements.years.suffix(2))
                    let lastYear = statements.years.last?.figures.year ?? Calendar.current.component(.year, from: .now) - 1
                    let futureYears = [lastYear + 1, lastYear + 2]
                    let own = estimates.estimates(for: slug)
                    let scores = EstimateScore.scores(estimates: own, years: statements.years)
                    Text("There is no free analyst consensus for Danish stocks, so these are yours. Enter what you expect, the app keeps score when the results come, and the valuation uses them.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                    table(slug: slug, actuals: actuals, futureYears: futureYears, currency: statements.currency)
                    derived(actuals: actuals, futureYears: futureYears, slug: slug, price: comparablePrice(statements))
                    marketCard(statements: statements, futureYears: futureYears, slug: slug)
                    if !scores.isEmpty {
                        scorecard(scores)
                    }
                    if !own.isEmpty {
                        Button("Clear my estimates", role: .destructive) {
                            withAnimation(.snappy) {
                                estimates.clear(slug: slug)
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 4)
                    }
                    Text("Figures in millions of \(statements.currency), EPS in \(statements.currency) per share. Actuals from Inderes. Your estimates stay on this iPhone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                } else if hasLoaded {
                    ContentUnavailableView("No figures to estimate against", systemImage: "pencil.and.list.clipboard", description: Text("The page needs the company's reported years from Inderes."))
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 160)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .scrollDismissesKeyboard(.interactively)
        .pageTitle(Text("Estimates"))
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    focused = nil
                }
                .fontWeight(.semibold)
            }
        }
        .task {
            guard !hasLoaded, let slug = company.slug else { return }
            statements = try? await InderesAPI.statements(slug)
            hasLoaded = true
        }
    }

    private func table(slug: String, actuals: [StatementPeriod], futureYears: [Int], currency: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Your estimates")
            Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 12) {
                GridRow {
                    Text("Millions of \(currency)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 84, alignment: .leading)
                        .gridColumnAlignment(.leading)
                    ForEach(actuals) { period in
                        Text(verbatim: period.label)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(futureYears, id: \.self) { year in
                        Text(verbatim: "\(year)E")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.tint)
                    }
                }
                Divider()
                estimateRow("Revenue", slug: slug, actuals: actuals, futureYears: futureYears, actual: { $0.revenue.map { $0 / 1_000_000 } }, keyPath: \.revenue)
                Divider()
                estimateRow("EBIT", slug: slug, actuals: actuals, futureYears: futureYears, actual: { $0.ebitReported.map { $0 / 1_000_000 } }, keyPath: \.ebit)
                Divider()
                estimateRow("EPS", slug: slug, actuals: actuals, futureYears: futureYears, actual: { $0.epsReported }, keyPath: \.eps, decimals: 2)
            }
            .panel()
        }
    }

    private func estimateRow(_ title: LocalizedStringKey, slug: String, actuals: [StatementPeriod], futureYears: [Int], actual: @escaping (FinancialYear) -> Double?, keyPath: WritableKeyPath<OwnEstimate, Double?>, decimals: Int = 0) -> some View {
        GridRow {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 84, alignment: .leading)
            ForEach(actuals) { period in
                Text(verbatim: actual(period.figures).map { format($0, decimals: decimals) } ?? "-")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            ForEach(futureYears, id: \.self) { year in
                let binding = Binding<Double?>(
                    get: { estimates.estimate(for: slug, year: year)?[keyPath: keyPath] },
                    set: { value in estimates.update(slug: slug, year: year) { $0[keyPath: keyPath] = value } }
                )
                TextField("", value: binding, format: .number.precision(.fractionLength(0...decimals)).locale(locale), prompt: Text(verbatim: "-"))
                    .keyboardType(decimals > 0 ? .decimalPad : .numberPad)
                    .multilineTextAlignment(.trailing)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .focused($focused, equals: "\(year)-\(title)")
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .background(.tint.opacity(0.08), in: .rect(cornerRadius: 8))
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func comparablePrice(_ statements: Statements) -> Double {
        guard let profile, profile.currency == statements.currency else { return 0 }
        return profile.price ?? 0
    }

    private func derived(actuals: [StatementPeriod], futureYears: [Int], slug: String, price: Double) -> some View {
        let baseRevenue = actuals.last?.figures.revenue.map { $0 / 1_000_000 }
        let first = estimates.estimate(for: slug, year: futureYears[0])
        let second = estimates.estimate(for: slug, year: futureYears[1])
        return VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "What that means")
            VStack(spacing: 10) {
                derivedLine("Revenue growth \(String(futureYears[0]))", growth(from: baseRevenue, to: first?.revenue))
                Divider()
                derivedLine("Revenue growth \(String(futureYears[1]))", growth(from: first?.revenue, to: second?.revenue))
                Divider()
                derivedLine("EBIT margin \(String(futureYears[0]))", first?.margin.map { CompanyFormat.percent($0, locale: locale) })
                Divider()
                derivedLine("EBIT margin \(String(futureYears[1]))", second?.margin.map { CompanyFormat.percent($0, locale: locale) })
                if price > 0 {
                    Divider()
                    derivedLine("P/E on your \(String(futureYears[0])) EPS", first?.eps.flatMap { $0 > 0 ? CompanyFormat.ratio(price / $0, locale: locale) : nil })
                }
            }
            .panel()
        }
    }

    private func growth(from base: Double?, to value: Double?) -> String? {
        guard let base, base > 0, let value else { return nil }
        return CompanyFormat.percent((value / base - 1) * 100, locale: locale, signed: true)
    }

    private func derivedLine(_ title: LocalizedStringKey, _ value: String?) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(verbatim: value ?? "-")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(value == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
        }
    }

    private func marketCard(statements: Statements, futureYears: [Int], slug: String) -> some View {
        let inputs = ValuationInputs.defaults(statements: statements, price: comparablePrice(statements), shares: profile?.shares)
        let implied = inputs.revenue > 0 && inputs.shares > 0 ? inputs.impliedGrowth() : nil
        let baseRevenue = statements.years.last?.figures.revenue.map { $0 / 1_000_000 }
        let own = estimates.estimate(for: slug, year: futureYears[0])?.revenue.flatMap { value in baseRevenue.flatMap { $0 > 0 ? (value / $0 - 1) * 100 : nil } }
        return VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "What the market expects")
            VStack(alignment: .leading, spacing: 8) {
                if let implied {
                    Text("The share price implies about \(CompanyFormat.percent(implied, locale: locale)) revenue growth a year for five years, at the current margin, in a simple cash flow model.")
                        .font(.subheadline)
                    if let own {
                        Text(own > implied ? "Your \(String(futureYears[0])) estimate means \(CompanyFormat.percent(own, locale: locale)): you are more optimistic than the price." : "Your \(String(futureYears[0])) estimate means \(CompanyFormat.percent(own, locale: locale)): you are more cautious than the price.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Not enough figures to read an expectation out of the price.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .panel()
        }
    }

    private func scorecard(_ scores: [EstimateScore]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "How you did")
            VStack(spacing: 12) {
                ForEach(Array(scores.enumerated()), id: \.element.id) { index, score in
                    if index > 0 {
                        Divider()
                    }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: String(score.year) + " " + metricName(score.metric))
                                .font(.subheadline.weight(.semibold))
                            Text("You said \(format(score.estimate, decimals: score.metric == .eps ? 2 : 0)), it came in at \(format(score.actual, decimals: score.metric == .eps ? 2 : 0))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let surprise = score.surprise {
                            PercentChange(percent: surprise)
                                .font(.subheadline)
                        }
                    }
                }
            }
            .panel()
        }
    }

    private func metricName(_ metric: EstimateScore.Metric) -> String {
        switch metric {
        case .revenue: String(localized: "revenue", locale: locale)
        case .ebit: "EBIT"
        case .eps: "EPS"
        }
    }

    private func format(_ value: Double, decimals: Int) -> String {
        value.formatted(.number.precision(.fractionLength(decimals == 0 ? (abs(value) < 100 ? 1 : 0) : decimals)).locale(locale))
    }
}
