import Foundation
import Observation

nonisolated struct RiskReport: Sendable {
    struct Named: Sendable {
        let slug: String
        let name: String
        let value: Double
    }

    struct Drawdown: Sendable {
        let percent: Double
        let from: Date
        let to: Date
    }

    struct Pair: Sendable, Identifiable {
        let a: String
        let b: String
        let correlation: Double

        var id: String { a + "|" + b }
    }

    let largest: Named
    let topThreeShare: Double
    let volatility: Double?
    let marketVolatility: Double?
    let drawdown: Drawdown?
    let beta: Double?
    let pairs: [Pair]
    let volatilities: [Named]
    let curve: [PricePoint]
    let marketCurve: [PricePoint]
    let days: Int
    let excluded: Int
}

nonisolated enum PortfolioMath {
    static func dailyReturns(_ points: [PricePoint], since: Date) -> [Date: Double] {
        let calendar = Calendar.current
        let sorted = points.filter { $0.date >= since }.sorted { $0.date < $1.date }
        var result: [Date: Double] = [:]
        for (previous, current) in zip(sorted, sorted.dropFirst()) where previous.price > 0 {
            result[calendar.startOfDay(for: current.date)] = current.price / previous.price - 1
        }
        return result
    }

    static func volatility(_ returns: [Double]) -> Double? {
        guard returns.count >= 20 else { return nil }
        let mean = returns.reduce(0, +) / Double(returns.count)
        let variance = returns.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(returns.count - 1)
        return sqrt(variance) * sqrt(252) * 100
    }

    static func curve(_ returns: [Double], dates: [Date]) -> [PricePoint] {
        var level = 100.0
        var points: [PricePoint] = []
        for (date, value) in zip(dates, returns) {
            level *= 1 + value
            points.append(PricePoint(price: level, date: date))
        }
        return points
    }

    static func drawdown(_ curve: [PricePoint]) -> RiskReport.Drawdown? {
        guard let first = curve.first else { return nil }
        var peak = first
        var worst: RiskReport.Drawdown?
        for point in curve {
            if point.price > peak.price {
                peak = point
            }
            let fall = (point.price / peak.price - 1) * 100
            if fall < (worst?.percent ?? 0) {
                worst = RiskReport.Drawdown(percent: fall, from: peak.date, to: point.date)
            }
        }
        return worst
    }

    static func beta(_ portfolio: [Double], market: [Double]) -> Double? {
        guard portfolio.count == market.count, portfolio.count >= 20 else { return nil }
        let meanP = portfolio.reduce(0, +) / Double(portfolio.count)
        let meanM = market.reduce(0, +) / Double(market.count)
        var covariance = 0.0
        var variance = 0.0
        for (p, m) in zip(portfolio, market) {
            covariance += (p - meanP) * (m - meanM)
            variance += (m - meanM) * (m - meanM)
        }
        return variance > 0 ? covariance / variance : nil
    }

    static func correlation(_ a: [Double], _ b: [Double]) -> Double? {
        guard a.count == b.count, a.count >= 20 else { return nil }
        let meanA = a.reduce(0, +) / Double(a.count)
        let meanB = b.reduce(0, +) / Double(b.count)
        var cross = 0.0
        var varA = 0.0
        var varB = 0.0
        for (x, y) in zip(a, b) {
            cross += (x - meanA) * (y - meanB)
            varA += (x - meanA) * (x - meanA)
            varB += (y - meanB) * (y - meanB)
        }
        guard varA > 0, varB > 0 else { return nil }
        return cross / sqrt(varA * varB)
    }

    static func report(values: [(slug: String, name: String, value: Double)], histories: [String: [PricePoint]], market: [PricePoint], since: Date) -> RiskReport? {
        let total = values.reduce(0) { $0 + $1.value }
        guard total > 0, let largest = values.max(by: { $0.value < $1.value }) else { return nil }
        let sortedValues = values.sorted { $0.value > $1.value }
        let topThree = sortedValues.prefix(3).reduce(0) { $0 + $1.value } / total * 100

        var returns: [String: [Date: Double]] = [:]
        for entry in values {
            let series = dailyReturns(histories[entry.slug] ?? [], since: since)
            if series.count >= 20 {
                returns[entry.slug] = series
            }
        }
        let included = values.filter { returns[$0.slug] != nil }
        let marketReturns = dailyReturns(market, since: since)
        var common: Set<Date>? = nil
        for entry in included {
            let keys = Set(returns[entry.slug]!.keys)
            common = common.map { $0.intersection(keys) } ?? keys
        }
        let dates = (common ?? []).sorted()
        let includedTotal = included.reduce(0) { $0 + $1.value }
        var portfolio: [Double] = []
        for date in dates {
            portfolio.append(included.reduce(0) { $0 + $1.value / includedTotal * (returns[$1.slug]![date] ?? 0) })
        }
        let marketDates = dates.filter { marketReturns[$0] != nil }
        let marketAligned = marketDates.map { marketReturns[$0]! }
        let portfolioAligned = marketDates.map { date in included.reduce(0) { $0 + $1.value / includedTotal * (returns[$1.slug]![date] ?? 0) } }
        let curve = curve(portfolio, dates: dates)
        var pairs: [RiskReport.Pair] = []
        for (i, a) in included.enumerated() {
            for b in included.dropFirst(i + 1) {
                let x = dates.map { returns[a.slug]![$0] ?? 0 }
                let y = dates.map { returns[b.slug]![$0] ?? 0 }
                if let correlation = correlation(x, y) {
                    pairs.append(RiskReport.Pair(a: a.name, b: b.name, correlation: correlation))
                }
            }
        }
        let volatilities = included.compactMap { entry -> RiskReport.Named? in
            let series = dates.map { returns[entry.slug]![$0] ?? 0 }
            return volatility(series).map { RiskReport.Named(slug: entry.slug, name: entry.name, value: $0) }
        }
        return RiskReport(
            largest: RiskReport.Named(slug: largest.slug, name: largest.name, value: largest.value / total * 100),
            topThreeShare: topThree,
            volatility: volatility(portfolio),
            marketVolatility: volatility(marketAligned),
            drawdown: drawdown(curve),
            beta: beta(portfolioAligned, market: marketAligned),
            pairs: pairs.sorted { abs($0.correlation) > abs($1.correlation) },
            volatilities: volatilities.sorted { $0.value > $1.value },
            curve: curve,
            marketCurve: self.curve(marketAligned, dates: marketDates),
            days: dates.count,
            excluded: values.count - included.count
        )
    }
}

@Observable
final class PortfolioRisk {
    static let shared = PortfolioRisk()

    private(set) var report: RiskReport?
    private(set) var isLoading = false
    private var histories: [String: [PricePoint]] = [:]
    private var market: [PricePoint] = []
    private var loadedAt: Date?

    func load(positions: [Holdings.Position], names: [String: String], force: Bool = false) async {
        let values = positions.map { (slug: $0.holding.slug, name: names[$0.holding.slug] ?? $0.holding.slug, value: $0.value) }
        guard !values.isEmpty else {
            report = nil
            return
        }
        let since = Calendar.current.date(byAdding: .year, value: -1, to: .now) ?? .now
        let missing = values.map(\.slug).filter { histories[$0] == nil }
        let stale = (loadedAt?.timeIntervalSinceNow ?? -.infinity) < -3600
        if force || stale || !missing.isEmpty || market.isEmpty {
            isLoading = report == nil
            let wanted = force || stale ? values.map(\.slug) : missing
            let fetched = await withTaskGroup(of: (String, [PricePoint]).self, returning: [String: [PricePoint]].self) { group in
                for slug in wanted {
                    group.addTask {
                        (slug, (try? await InderesAPI.priceHistory(slug)) ?? [])
                    }
                }
                var result: [String: [PricePoint]] = [:]
                for await (slug, points) in group {
                    result[slug] = points
                }
                return result
            }
            for (slug, points) in fetched where !points.isEmpty {
                histories[slug] = points
            }
            if force || stale || market.isEmpty, let points = try? await InderesAPI.indexHistory("OMXC25", scale: .day, from: since) {
                market = points.map { PricePoint(price: $0.value, date: $0.date) }
            }
            loadedAt = .now
        }
        report = PortfolioMath.report(values: values, histories: histories, market: market, since: since)
        isLoading = false
    }
}
