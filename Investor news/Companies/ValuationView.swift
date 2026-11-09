import SwiftUI

struct ValuationView: View {
    let company: Company
    let profile: CompanyProfile?
    @Environment(MarketDesk.self) private var desk: MarketDesk?
    @Environment(\.locale) private var locale
    @State private var statements: Statements?
    @State private var inputs: ValuationInputs?
    @State private var defaults: ValuationInputs?
    @State private var hasLoaded = false
    @State private var explanation: String?
    @State private var isExplaining = false

    private static let waccs: [Double] = [6, 7, 8, 9, 10]
    private static let growths: [Double] = [1, 1.5, 2, 2.5, 3]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                CompanyContextHeader(company: company)
                if let inputs, inputs.revenue > 0, inputs.shares > 0 {
                    let result = inputs.result()
                    let implied = inputs.impliedGrowth()
                    headline(inputs, result)
                    inputsPanel
                    projection(inputs, result)
                    sensitivity(inputs)
                    if inputs.price > 0 {
                        impliedCard(inputs, implied)
                    }
                    multiples(inputs)
                    explanationCard(inputs, result, implied)
                    Text("A simplified DCF: free cash flow is EBIT after tax less the share reinvested, discounted for five years plus a terminal value at the terminal growth rate. Net debt is enterprise value less market value at the last year end. It is a thinking tool, not a target price.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                } else if hasLoaded {
                    ContentUnavailableView("Not enough figures for a valuation", systemImage: "function", description: Text("The model needs revenue, EBIT and the share count from Inderes."))
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 160)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Valuation"))
        .toolbar {
            if let defaults, inputs != defaults {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reset") {
                        withAnimation(.snappy) {
                            inputs = defaults
                            explanation = nil
                        }
                    }
                }
            }
        }
        .task {
            guard !hasLoaded, let slug = company.slug else { return }
            statements = try? await InderesAPI.statements(slug)
            let comparable = statements.map { $0.currency == profile?.currency } ?? true
            let built = ValuationInputs.defaults(statements: statements, price: comparable ? profile?.price ?? 0 : 0, shares: profile?.shares, estimates: OwnEstimates.shared.estimates(for: company.slug))
            defaults = built
            inputs = built
            hasLoaded = true
        }
    }

    private func headline(_ inputs: ValuationInputs, _ result: ValuationInputs.Result) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Value per share")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: result.perShare.map { CompanyFormat.price($0, locale: locale) } ?? "-")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: result.perShare ?? 0))
                    .animation(.snappy, value: result.perShare)
                Text(verbatim: statements?.currency ?? profile?.currency ?? "DKK")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                if let upside = result.upside {
                    ChangePill(percent: upside)
                    Text("against the price \(CompanyFormat.price(inputs.price, locale: locale))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Text("With \(percent(inputs.wacc)) WACC, \(percent(inputs.growth)) growth and \(percent(inputs.terminalGrowth)) terminal growth.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let implied = inputs.impliedGrowth() {
                Text("The price itself implies \(percent(implied)) growth a year.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(implied > inputs.growth ? .orange : .green)
            }
        }
        .panel()
    }

    private var inputsPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Assumptions")
            VStack(spacing: 12) {
                input("Revenue growth, 5 years", value: binding(\.growth), range: -10...30, step: 0.5)
                Divider()
                input("EBIT margin", value: binding(\.margin), range: -20...60, step: 0.5)
                Divider()
                input("Tax rate", value: binding(\.tax), range: 0...40, step: 1)
                Divider()
                input("Reinvested share of profit", value: binding(\.reinvestment), range: 0...80, step: 5)
                Divider()
                input("WACC", value: binding(\.wacc), range: 4...15, step: 0.25)
                Divider()
                input("Terminal growth", value: binding(\.terminalGrowth), range: 0...4, step: 0.25)
            }
            .panel()
            if let statements, let base = statements.trailing ?? statements.years.last {
                Text(defaults?.usesEstimates == true ? "Starts from \(base.label) revenue of \(CompanyFormat.compactMoney(base.figures.revenue ?? 0, currency: statements.currency, locale: locale)). Growth and margin come from your own estimates." : "Starts from \(base.label) revenue of \(CompanyFormat.compactMoney(base.figures.revenue ?? 0, currency: statements.currency, locale: locale)). Growth and margin are prefilled from the last years.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func input(_ title: LocalizedStringKey, value: Binding<Double>, range: ClosedRange<Double>, step: Double) -> some View {
        Stepper(value: value, in: range, step: step) {
            HStack {
                Text(title)
                    .font(.subheadline)
                Spacer()
                Text(verbatim: percent(value.wrappedValue))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: value.wrappedValue))
            }
        }
        .onChange(of: value.wrappedValue) {
            explanation = nil
        }
    }

    private func binding(_ keyPath: WritableKeyPath<ValuationInputs, Double>) -> Binding<Double> {
        Binding(get: { inputs?[keyPath: keyPath] ?? 0 }, set: { inputs?[keyPath: keyPath] = $0 })
    }

    private func projection(_ inputs: ValuationInputs, _ result: ValuationInputs.Result) -> some View {
        let currency = statements?.currency ?? profile?.currency ?? "DKK"
        return VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Projection")
            Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 11) {
                GridRow {
                    Text("Millions of \(currency)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 104, alignment: .leading)
                        .gridColumnAlignment(.leading)
                    ForEach(result.years) { year in
                        Text(verbatim: "\(Calendar.current.component(.year, from: .now) + year.index)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                }
                Divider()
                row("Revenue", result.years.map(\.revenue))
                Divider()
                row("EBIT", result.years.map(\.ebit))
                Divider()
                row("Free cash flow", result.years.map(\.freeCashFlow))
                Divider()
                row("Present value", result.years.map(\.discounted))
            }
            .panel()
            VStack(spacing: 10) {
                line("Terminal value, discounted", CompanyFormat.compactMoney(result.discountedTerminal, currency: currency, locale: locale))
                Divider()
                line("Enterprise value", CompanyFormat.compactMoney(result.enterpriseValue, currency: currency, locale: locale))
                Divider()
                line("Net debt", CompanyFormat.compactMoney(inputs.netDebt, currency: currency, locale: locale))
                Divider()
                line("Equity value", CompanyFormat.compactMoney(result.equityValue, currency: currency, locale: locale), bold: true)
                Divider()
                line("Shares, millions", (inputs.shares / 1_000_000).formatted(.number.precision(.fractionLength(1)).locale(locale)))
            }
            .panel()
        }
    }

    private func row(_ title: LocalizedStringKey, _ values: [Double]) -> some View {
        GridRow {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .frame(width: 104, alignment: .leading)
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                Text(verbatim: millions(value))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(value < 0 ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private func line(_ title: LocalizedStringKey, _ value: String, bold: Bool = false) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(bold ? .primary : .secondary)
            Spacer()
            Text(verbatim: value)
                .font(.subheadline.weight(bold ? .bold : .semibold))
                .monospacedDigit()
        }
    }

    private func sensitivity(_ inputs: ValuationInputs) -> some View {
        let table = inputs.sensitivity(waccs: Self.waccs, growths: Self.growths)
        return VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Sensitivity")
            VStack(alignment: .leading, spacing: 10) {
                Text("Value per share by WACC (rows) and terminal growth (columns)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Text(verbatim: "")
                            .frame(width: 44)
                        ForEach(Self.growths, id: \.self) { growth in
                            Text(verbatim: percent(growth))
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    ForEach(Array(Self.waccs.enumerated()), id: \.offset) { rowIndex, wacc in
                        GridRow {
                            Text(verbatim: percent(wacc))
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 44, alignment: .leading)
                            ForEach(Array(Self.growths.enumerated()), id: \.offset) { columnIndex, growth in
                                let value = table[rowIndex][columnIndex]
                                let isCurrent = abs(wacc - inputs.wacc) < 0.01 && abs(growth - inputs.terminalGrowth) < 0.01
                                Text(verbatim: value.map { $0.formatted(.number.precision(.fractionLength(0)).locale(locale)) } ?? "-")
                                    .font(.caption.weight(isCurrent ? .bold : .semibold))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .background(cellColor(value, price: inputs.price), in: .rect(cornerRadius: 8))
                                    .overlay {
                                        if isCurrent {
                                            RoundedRectangle(cornerRadius: 8)
                                                .strokeBorder(.tint, lineWidth: 2)
                                        }
                                    }
                            }
                        }
                    }
                }
                if inputs.price > 0 {
                    HStack(spacing: 14) {
                        legend(color: .green.opacity(0.18), title: "Above the price")
                        legend(color: .red.opacity(0.18), title: "Below the price")
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }
            .panel()
        }
    }

    private func cellColor(_ value: Double?, price: Double) -> Color {
        guard let value, price > 0 else { return Color(.canvas) }
        let ratio = value / price - 1
        if ratio >= 0 {
            return .green.opacity(min(0.08 + ratio * 0.4, 0.3))
        }
        return .red.opacity(min(0.08 - ratio * 0.4, 0.3))
    }

    private func legend(color: Color, title: LocalizedStringKey) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3)
                .fill(color)
                .frame(width: 14, height: 10)
            Text(title)
        }
    }

    private func impliedCard(_ inputs: ValuationInputs, _ implied: Double?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "What the price assumes")
            VStack(alignment: .leading, spacing: 8) {
                if let implied {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: percent(implied))
                            .font(.system(.title, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(implied > inputs.growth ? .orange : .green)
                        Text("revenue growth a year for five years")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Text(implied > inputs.growth ? "More than the \(percent(inputs.growth)) you assume: the price expects acceleration at the same margin and WACC." : "Less than the \(percent(inputs.growth)) you assume: the price leaves room at the same margin and WACC.")
                        .font(.subheadline)
                } else {
                    Text("No growth rate between -30 % and 80 % reaches the current price with these assumptions.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .panel()
        }
    }

    @ViewBuilder
    private func multiples(_ inputs: ValuationInputs) -> some View {
        let years = statements?.years.suffix(5) ?? []
        let peers = PeerMultiples.build(stocks: desk?.stocks ?? [], sector: profile?.sector?.sectorname, excluding: company.slug)
        let pe = profile?.priceToEarnings
        let history = years.compactMap(\.figures.pe).filter { $0 > 0 }
        let evEbit = years.compactMap(\.figures.evEbit).filter { $0 > 0 }
        let yields = years.compactMap(\.figures.dividendYield).filter { $0 > 0 }
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Multiples")
            Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 11) {
                GridRow {
                    Text(verbatim: "")
                        .frame(width: 96, alignment: .leading)
                        .gridColumnAlignment(.leading)
                    header("Now")
                    header("5-year avg.")
                    header("Peers")
                }
                Divider()
                multipleRow("P/E", now: pe.map { CompanyFormat.ratio($0, locale: locale) }, history: average(history).map { CompanyFormat.ratio($0, locale: locale) }, peers: peers?.priceToEarnings.map { CompanyFormat.ratio($0, locale: locale) })
                Divider()
                multipleRow("EV/EBIT", now: years.last?.figures.evEbit.map { CompanyFormat.ratio($0, locale: locale) }, history: average(evEbit).map { CompanyFormat.ratio($0, locale: locale) }, peers: nil)
                Divider()
                multipleRow("Dividend yield", now: profile?.dividendYield.map { CompanyFormat.percent($0, locale: locale) }, history: average(yields).map { CompanyFormat.percent($0 * 100, locale: locale) }, peers: peers?.dividendYield.map { CompanyFormat.percent($0, locale: locale) })
            }
            .panel()
            if let peers {
                Text("Peers: the median of \(peers.count) other \(Text(LocalizedStringKey(profile?.sector?.sectorname ?? ""))) stocks on the Danish market. The average is the last five year ends.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func header(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.caption.weight(.bold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private func multipleRow(_ title: String, now: String?, history: String?, peers: String?) -> some View {
        GridRow {
            Text(verbatim: title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 96, alignment: .leading)
            ForEach(Array([now, history, peers].enumerated()), id: \.offset) { _, value in
                Text(verbatim: value ?? "-")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(value == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private func average(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    private func explanationCard(_ inputs: ValuationInputs, _ result: ValuationInputs.Result, _ implied: Double?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "apple.intelligence")
                    .foregroundStyle(.tint)
                Text("In plain words")
                    .font(.title3.weight(.bold))
            }
            .padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 12) {
                if let explanation {
                    Text(verbatim: explanation)
                        .font(.subheadline)
                } else {
                    Text(plainReading(inputs, result, implied))
                        .font(.subheadline)
                }
                if OnDeviceAI.isAvailable(locale: locale), explanation == nil, result.upside != nil {
                    Button {
                        Task {
                            isExplaining = true
                            explanation = await ValuationWriter.explain(company: company.name, inputs: inputs, result: result, implied: implied, locale: locale)
                            isExplaining = false
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if isExplaining {
                                Image(systemName: "apple.intelligence")
                                    .symbolEffect(.pulse)
                            }
                            Text(isExplaining ? "Writing" : "Explain with Apple Intelligence")
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                    .disabled(isExplaining)
                }
                Text("Written from the model's own numbers. Not advice.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .panel()
        }
    }

    private func plainReading(_ inputs: ValuationInputs, _ result: ValuationInputs.Result, _ implied: Double?) -> LocalizedStringKey {
        let value = result.perShare.map { CompanyFormat.price($0, locale: locale) } ?? "-"
        guard let upside = result.upside.map({ CompanyFormat.percent($0, locale: locale, signed: true) }) else {
            return "With \(percent(inputs.growth)) growth and a \(percent(inputs.margin)) EBIT margin the model gives \(value) per share."
        }
        if let implied {
            return "With \(percent(inputs.growth)) growth and a \(percent(inputs.margin)) EBIT margin the model gives \(value) per share, \(upside) against the price. The price itself implies \(percent(implied)) growth a year."
        }
        return "With \(percent(inputs.growth)) growth and a \(percent(inputs.margin)) EBIT margin the model gives \(value) per share, \(upside) against the price."
    }

    private func percent(_ value: Double) -> String {
        (value / 100).formatted(.percent.precision(.fractionLength(0...2)).locale(locale))
    }

    private func millions(_ value: Double) -> String {
        let millions = value / 1_000_000
        return millions.formatted(.number.precision(.fractionLength(abs(millions) < 100 ? 1 : 0)).locale(locale))
    }
}
