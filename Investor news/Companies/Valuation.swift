import FoundationModels
import Foundation

nonisolated struct ValuationInputs: Equatable, Sendable {
    var revenue: Double
    var growth: Double
    var margin: Double
    var tax: Double
    var reinvestment: Double
    var wacc: Double
    var terminalGrowth: Double
    var netDebt: Double
    var shares: Double
    var price: Double
    var usesEstimates = false

    static let years = 5

    struct Year: Identifiable, Sendable {
        let index: Int
        let revenue: Double
        let ebit: Double
        let freeCashFlow: Double
        let discounted: Double

        var id: Int { index }
    }

    struct Result: Sendable {
        let years: [Year]
        let terminalValue: Double
        let discountedTerminal: Double
        let enterpriseValue: Double
        let equityValue: Double
        let perShare: Double?
        let upside: Double?
    }

    func result() -> Result {
        var years: [Year] = []
        var revenue = self.revenue
        var sumDiscounted = 0.0
        let rate = 1 + wacc / 100
        for index in 1...Self.years {
            revenue *= 1 + growth / 100
            let ebit = revenue * margin / 100
            let cash = ebit * (1 - tax / 100) * (1 - reinvestment / 100)
            let discounted = cash / pow(rate, Double(index))
            sumDiscounted += discounted
            years.append(Year(index: index, revenue: revenue, ebit: ebit, freeCashFlow: cash, discounted: discounted))
        }
        let lastCash = years.last?.freeCashFlow ?? 0
        let spread = max(wacc - terminalGrowth, 0.5) / 100
        let terminal = lastCash * (1 + terminalGrowth / 100) / spread
        let discountedTerminal = terminal / pow(rate, Double(Self.years))
        let enterprise = sumDiscounted + discountedTerminal
        let equity = enterprise - netDebt
        let perShare = shares > 0 ? equity / shares : nil
        let upside = perShare.flatMap { price > 0 ? ($0 / price - 1) * 100 : nil }
        return Result(years: years, terminalValue: terminal, discountedTerminal: discountedTerminal, enterpriseValue: enterprise, equityValue: equity, perShare: perShare, upside: upside)
    }

    func sensitivity(waccs: [Double], growths: [Double]) -> [[Double?]] {
        waccs.map { w in
            growths.map { g in
                var copy = self
                copy.wacc = w
                copy.terminalGrowth = g
                return copy.result().perShare
            }
        }
    }

    func impliedGrowth() -> Double? {
        guard price > 0, shares > 0 else { return nil }
        var low = -30.0
        var high = 80.0
        func value(_ g: Double) -> Double {
            var copy = self
            copy.growth = g
            return copy.result().perShare ?? 0
        }
        guard value(low) <= price, value(high) >= price else { return nil }
        for _ in 0..<40 {
            let mid = (low + high) / 2
            if value(mid) < price {
                low = mid
            } else {
                high = mid
            }
        }
        return (low + high) / 2
    }

    static func defaults(statements: Statements?, price: Double, shares: Double?, estimates: [OwnEstimate] = []) -> ValuationInputs {
        var inputs = defaults(statements: statements, price: price, shares: shares)
        let lastYear = statements?.years.last?.figures.year ?? 0
        if inputs.revenue > 0, let next = estimates.first(where: { $0.year == lastYear + 1 }), let revenue = next.revenue, revenue > 0 {
            inputs.growth = min(max(((revenue * 1_000_000 / inputs.revenue - 1) * 100).rounded(toNearest: 0.5), -10), 30)
            if let margin = next.margin {
                inputs.margin = min(max(margin.rounded(toNearest: 0.5), -20), 60)
            }
            inputs.usesEstimates = true
        }
        return inputs
    }

    private static func defaults(statements: Statements?, price: Double, shares: Double?) -> ValuationInputs {
        let years = statements?.years ?? []
        let base = statements?.trailing?.figures ?? years.last?.figures
        let revenue = base?.revenue ?? 0
        var growth = 5.0
        if years.count >= 3, let first = years[years.count - min(years.count, 6)].figures.revenue, let last = years.last?.figures.revenue, first > 0, last > 0 {
            let span = Double(min(years.count, 6) - 1)
            growth = (pow(last / first, 1 / span) - 1) * 100
        }
        growth = min(max(growth.rounded(toNearest: 0.5), -10), 15)
        var margin = 10.0
        if let revenue = base?.revenue, revenue > 0, let ebit = base?.ebitReported {
            margin = (ebit / revenue * 100).rounded(toNearest: 0.5)
        }
        margin = min(max(margin, 0), 60)
        var netDebt = 0.0
        if let latest = years.last?.figures, let ev = latest.enterpriseValue, let cap = latest.marketCap {
            netDebt = ev - cap
        }
        return ValuationInputs(revenue: revenue, growth: growth, margin: margin, tax: 22, reinvestment: growth > 5 ? 30 : 15, wacc: 8, terminalGrowth: 2, netDebt: netDebt, shares: shares ?? years.last?.figures.sharesTotal ?? 0, price: price, usesEstimates: false)
    }
}

nonisolated extension Double {
    func rounded(toNearest step: Double) -> Double {
        (self / step).rounded() * step
    }
}

struct PeerMultiples {
    let count: Int
    let priceToEarnings: Double?
    let priceToSales: Double?
    let dividendYield: Double?

    static func median(_ values: [Double]) -> Double? {
        let sorted = values.filter { $0.isFinite && $0 > 0 }.sorted()
        guard !sorted.isEmpty else { return nil }
        return sorted.count % 2 == 1 ? sorted[sorted.count / 2] : (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
    }

    static func build(stocks: [DanishStock], sector: String?, excluding slug: String?) -> PeerMultiples? {
        guard let sector else { return nil }
        var seen: Set<String> = []
        let peers = stocks.filter { stock in
            guard stock.sector == sector, let id = stock.company?.id, stock.company?.slug != slug, !seen.contains(id) else { return false }
            seen.insert(id)
            return true
        }
        guard peers.count >= 2 else { return nil }
        return PeerMultiples(count: peers.count, priceToEarnings: median(peers.compactMap(\.priceToEarnings)), priceToSales: median(peers.compactMap(\.priceToSales)), dividendYield: median(peers.compactMap(\.dividendYield)))
    }
}

enum ValuationWriter {
    static func explain(company: String, inputs: ValuationInputs, result: ValuationInputs.Result, implied: Double?, locale: Locale) async -> String? {
        guard OnDeviceAI.isAvailable(locale: locale), let perShare = result.perShare, let upside = result.upside else { return nil }
        let danish = locale.language.languageCode?.identifier == "da"
        func number(_ value: Double, _ digits: Int = 1) -> String {
            value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
        }
        let facts = [
            "Company: \(company)",
            "Value per share from the model: \(number(perShare, 2))",
            "Share price now: \(number(inputs.price, 2))",
            "Difference: \(number(upside)) %",
            "Revenue growth assumed for 5 years: \(number(inputs.growth)) % a year",
            "EBIT margin assumed: \(number(inputs.margin)) %",
            "WACC: \(number(inputs.wacc)) %",
            "Terminal growth: \(number(inputs.terminalGrowth)) %",
            implied.map { "Growth the current price implies: \(number($0)) % a year" } ?? "",
        ].filter { !$0.isEmpty }
        let instructions = danish
            ? "Du forklarer en simpel DCF-værdiansættelse for en privat investor. Brug kun tallene i fakta, skriv 3 korte sætninger på dansk uden markdown, uden anbefaling om at købe eller sælge. Sig hvad modellen giver, hvad der driver det, og hvad kursen indregner."
            : "You explain a simple DCF valuation to a private investor. Use only the numbers in the facts, write 3 short sentences, no markdown, no buy or sell advice. Say what the model gives, what drives it, and what the price implies."
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
        let prompt = (danish ? "Fakta:\n" : "Facts:\n") + facts.joined(separator: "\n") + (danish ? "\n\nForklar." : "\n\nExplain.")
        for _ in 0..<2 {
            guard let response = try? await session.respond(to: prompt, options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 220)) else { return nil }
            let text = OnDeviceAI.clean(response.content)
            if BriefingVerifier.isConsistent(text, with: facts), (40...600).contains(text.count) {
                return text
            }
        }
        return nil
    }
}
