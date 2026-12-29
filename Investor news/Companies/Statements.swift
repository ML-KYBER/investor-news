import Foundation

struct StatementPeriod: Identifiable {
    enum Kind {
        case year, quarter, trailing
    }

    let kind: Kind
    let label: String
    let figures: FinancialYear
    let revenueGrowth: Double?
    let ebitGrowth: Double?

    var id: String { label }

    var ebitdaMargin: Double? {
        guard let revenue = figures.revenue, revenue > 0, let ebitda = figures.ebitda else { return nil }
        return ebitda / revenue
    }

    var ebitMargin: Double? {
        if let margin = figures.ebitPercent { return margin }
        guard let revenue = figures.revenue, revenue > 0, let ebit = figures.ebitReported else { return nil }
        return ebit / revenue
    }

    var netMargin: Double? {
        guard let revenue = figures.revenue, revenue > 0, let net = figures.netIncome else { return nil }
        return net / revenue
    }
}

struct Statements {
    let years: [StatementPeriod]
    let quarters: [StatementPeriod]
    let trailing: StatementPeriod?
    let currency: String

    var isEmpty: Bool { years.isEmpty && quarters.isEmpty }

    static func build(_ rows: [FinancialYear]) -> Statements {
        let yearRows = rows.filter { $0.year != nil && $0.quarter == nil }.sorted { ($0.year ?? 0) < ($1.year ?? 0) }
        let quarterRows = rows.filter { $0.year != nil && $0.quarter != nil }.sorted { ($0.year ?? 0, $0.quarter ?? 0) < ($1.year ?? 0, $1.quarter ?? 0) }
        func growth(_ current: Double?, _ previous: Double?) -> Double? {
            guard let current, let previous, previous > 0 else { return nil }
            return (current / previous - 1) * 100
        }
        let years = yearRows.map { row in
            let previous = yearRows.first { $0.year == (row.year ?? 0) - 1 }
            return StatementPeriod(kind: .year, label: String(row.year ?? 0), figures: row, revenueGrowth: growth(row.revenue, previous?.revenue), ebitGrowth: growth(row.ebitReported, previous?.ebitReported))
        }
        let quarters = quarterRows.map { row in
            let previous = quarterRows.first { $0.year == (row.year ?? 0) - 1 && $0.quarter == row.quarter }
            return StatementPeriod(kind: .quarter, label: "Q\(row.quarter ?? 0) \((row.year ?? 0) % 100)", figures: row, revenueGrowth: growth(row.revenue, previous?.revenue), ebitGrowth: growth(row.ebitReported, previous?.ebitReported))
        }
        var trailing: StatementPeriod?
        if quarterRows.count >= 4 {
            let last = Array(quarterRows.suffix(4))
            let latest = last[3]
            func sum(_ keyPath: KeyPath<FinancialYear, Double?>) -> Double? {
                let values = last.compactMap { $0[keyPath: keyPath] }
                return values.count == 4 ? values.reduce(0, +) : nil
            }
            let revenue = sum(\.revenue)
            let ebit = sum(\.ebitReported)
            let figures = FinancialYear(year: nil, quarter: nil, currency: latest.currency, revenue: revenue, ebitda: sum(\.ebitda), ebitReported: ebit, ebitPercent: revenue.flatMap { r in ebit.map { r > 0 ? $0 / r : 0 } }, ptp: sum(\.ptp), netIncome: sum(\.netIncome), epsReported: sum(\.epsReported), dividend: sum(\.dividend), dividendYield: latest.dividendYield, pe: latest.pe, evEbit: latest.evEbit, evEbitda: latest.evEbitda, evSales: latest.evSales, pb: latest.pb, roe: latest.roe, roi: latest.roi, equityRatio: latest.equityRatio, gearingRatio: latest.gearingRatio, marketCap: latest.marketCap, enterpriseValue: latest.enterpriseValue, sharesTotal: latest.sharesTotal, sharePrice: latest.sharePrice)
            var previousRevenue: Double?
            var previousEbit: Double?
            if quarterRows.count >= 8 {
                let before = Array(quarterRows.suffix(8).prefix(4))
                let revenues = before.compactMap(\.revenue)
                let ebits = before.compactMap(\.ebitReported)
                previousRevenue = revenues.count == 4 ? revenues.reduce(0, +) : nil
                previousEbit = ebits.count == 4 ? ebits.reduce(0, +) : nil
            }
            trailing = StatementPeriod(kind: .trailing, label: "TTM", figures: figures, revenueGrowth: growth(revenue, previousRevenue), ebitGrowth: growth(ebit, previousEbit))
        }
        let currency = yearRows.last?.currency ?? quarterRows.last?.currency ?? "DKK"
        return Statements(years: years, quarters: quarters, trailing: trailing, currency: currency)
    }

    func csv(company: String) -> URL? {
        var lines = ["Period,Revenue,EBITDA,EBIT,Pre-tax profit,Net profit,EPS,Dividend per share,EBITDA margin,EBIT margin,Net margin,Revenue growth %,Equity ratio,Gearing,ROE,ROI,P/E,EV/EBIT,EV/EBITDA,EV/Sales,P/B,Dividend yield,Market cap,Share price,Currency"]
        func cell(_ value: Double?) -> String {
            value.map { String(format: "%.4f", $0).replacingOccurrences(of: ".0000", with: "") } ?? ""
        }
        for period in years + quarters + [trailing].compactMap({ $0 }) {
            let f = period.figures
            lines.append([period.label, cell(f.revenue), cell(f.ebitda), cell(f.ebitReported), cell(f.ptp), cell(f.netIncome), cell(f.epsReported), cell(f.dividend), cell(period.ebitdaMargin), cell(period.ebitMargin), cell(period.netMargin), cell(period.revenueGrowth), cell(f.equityRatio), cell(f.gearingRatio), cell(f.roe), cell(f.roi), cell(f.pe), cell(f.evEbit), cell(f.evEbitda), cell(f.evSales), cell(f.pb), cell(f.dividendYield), cell(f.marketCap), cell(f.sharePrice), f.currency ?? currency].joined(separator: ","))
        }
        let name = company.replacingOccurrences(of: "/", with: "-") + " financials.csv"
        let url = FileManager.default.temporaryDirectory.appending(path: name)
        guard (try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)) != nil else { return nil }
        return url
    }
}

extension InderesAPI {
    static func statements(_ slug: String) async throws -> Statements {
        if let sample = SampleCompany.statements(slug) {
            return sample
        }
        let year = Calendar.current.component(.year, from: .now)
        let years = Array((year - 12)...(year + 1)).map(String.init).joined(separator: ", ")
        let query = """
            query($slug: String) {
              company(companySlug: $slug) {
                defaultInstrument {
                  nonERCompanyNumberSet(first: 80, includeQuarters: true, includeYears: [\(years)]) {
                    year quarter currency revenue ebitda ebitReported ebitPercent ptp netIncome epsReported dividend dividendYield
                    pe evEbit evEbitda evSales pb roe roi equityRatio gearingRatio marketCap enterpriseValue sharesTotal sharePrice
                  }
                }
              }
            }
            """
        let payload: StatementsPayload = try await send(query: query, variables: StatementsVariables(slug: slug))
        return Statements.build(payload.company?.defaultInstrument?.nonERCompanyNumberSet ?? [])
    }

    private struct StatementsVariables: Encodable {
        let slug: String
    }

    private struct StatementsPayload: Decodable {
        struct Company: Decodable {
            struct Instrument: Decodable {
                let nonERCompanyNumberSet: [FinancialYear]?
            }

            let defaultInstrument: Instrument?
        }

        let company: Company?
    }
}
