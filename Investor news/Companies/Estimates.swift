import Foundation
import Observation

nonisolated struct OwnEstimate: Codable, Identifiable, Equatable, Sendable {
    let year: Int
    var revenue: Double?
    var ebit: Double?
    var eps: Double?
    var updatedAt: Date

    var id: Int { year }

    var isEmpty: Bool {
        revenue == nil && ebit == nil && eps == nil
    }

    var margin: Double? {
        guard let revenue, revenue > 0, let ebit else { return nil }
        return ebit / revenue * 100
    }
}

@Observable
final class OwnEstimates {
    static let shared = OwnEstimates()
    private static let key = "ownEstimates"

    private(set) var items: [String: [OwnEstimate]]

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key), let stored = try? JSONDecoder().decode([String: [OwnEstimate]].self, from: data) {
            items = stored
        } else {
            items = [:]
        }
    }

    func estimates(for slug: String?) -> [OwnEstimate] {
        guard let slug else { return [] }
        return (items[slug] ?? []).sorted { $0.year < $1.year }
    }

    func estimate(for slug: String, year: Int) -> OwnEstimate? {
        items[slug]?.first { $0.year == year }
    }

    func update(slug: String, year: Int, _ change: (inout OwnEstimate) -> Void) {
        var list = items[slug] ?? []
        var entry = list.first { $0.year == year } ?? OwnEstimate(year: year, revenue: nil, ebit: nil, eps: nil, updatedAt: .now)
        change(&entry)
        entry.updatedAt = .now
        list.removeAll { $0.year == year }
        if !entry.isEmpty {
            list.append(entry)
        }
        items[slug] = list.sorted { $0.year < $1.year }
        save()
    }

    func clear(slug: String) {
        items[slug] = nil
        save()
    }

    var companiesWithEstimates: [String] {
        items.filter { !$0.value.isEmpty }.keys.sorted()
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey: Self.key)
    }
}

struct EstimateScore: Identifiable {
    enum Metric: String {
        case revenue, ebit, eps
    }

    let year: Int
    let metric: Metric
    let estimate: Double
    let actual: Double

    var id: String { "\(year)-\(metric.rawValue)" }

    var surprise: Double? {
        guard estimate != 0 else { return nil }
        return (actual / abs(estimate) - 1) * 100 * (estimate < 0 ? -1 : 1)
    }

    static func scores(estimates: [OwnEstimate], years: [StatementPeriod]) -> [EstimateScore] {
        var result: [EstimateScore] = []
        for estimate in estimates {
            guard let actual = years.first(where: { $0.figures.year == estimate.year })?.figures else { continue }
            if let value = estimate.revenue, let real = actual.revenue {
                result.append(EstimateScore(year: estimate.year, metric: .revenue, estimate: value, actual: real / 1_000_000))
            }
            if let value = estimate.ebit, let real = actual.ebitReported {
                result.append(EstimateScore(year: estimate.year, metric: .ebit, estimate: value, actual: real / 1_000_000))
            }
            if let value = estimate.eps, let real = actual.epsReported {
                result.append(EstimateScore(year: estimate.year, metric: .eps, estimate: value, actual: real))
            }
        }
        return result
    }
}
