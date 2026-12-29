import Foundation
import Observation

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
