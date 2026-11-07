import SwiftUI

struct Holding: Codable, Hashable {
    var slug: String
    var shares: Double
    var buyPrice: Double?
    var currency: String
}

@Observable
final class Holdings {
    static let shared = Holdings()
    private static let key = "radarHoldings"

    private(set) var items: [String: Holding]

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key), let stored = try? JSONDecoder().decode([String: Holding].self, from: data) {
            items = stored
        } else {
            items = [:]
        }
    }

    var isEmpty: Bool {
        items.isEmpty
    }

    func holding(_ slug: String?) -> Holding? {
        guard let slug else { return nil }
        return items[slug]
    }

    func set(_ holding: Holding) {
        items[holding.slug] = holding
        save()
    }

    func remove(_ slug: String) {
        guard items[slug] != nil else { return }
        items[slug] = nil
        save()
    }

    func prune(keeping slugs: [String]) {
        let keep = Set(slugs)
        let kept = items.filter { keep.contains($0.key) }
        guard kept.count != items.count else { return }
        items = kept
        save()
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey: Self.key)
    }

    struct Position: Identifiable {
        let holding: Holding
        let price: Double
        let change: Double?

        var id: String { holding.slug }

        var value: Double {
            holding.shares * price
        }

        var dayChange: Double? {
            change.map { value - value / (1 + $0 / 100) }
        }

        var returnPercent: Double? {
            guard let buyPrice = holding.buyPrice, buyPrice > 0 else { return nil }
            return (price / buyPrice - 1) * 100
        }

        var returnMoney: Double? {
            holding.buyPrice.map { (price - $0) * holding.shares }
        }
    }

    struct Summary {
        let value: Double
        let dayChange: Double
        let dayPercent: Double?
        let currency: String
        let counted: Int
        let excluded: Int
    }

    func positions(stocks: [String: DanishStock], details: [String: RadarCompany]) -> [Position] {
        items.values.sorted { $0.slug < $1.slug }.compactMap { holding in
            if let stock = stocks[holding.slug], let price = stock.priceData?.lastPrice {
                return Position(holding: holding, price: price, change: stock.dayChange)
            }
            if let data = details[holding.slug]?.defaultInstrument?.priceData, let price = data.lastPrice {
                return Position(holding: holding, price: price, change: data.diff1dPercentage)
            }
            return nil
        }
    }

    static func summary(_ positions: [Position], currency: String = "DKK") -> Summary? {
        let counted = positions.filter { $0.holding.currency == currency }
        guard !counted.isEmpty else { return nil }
        let value = counted.reduce(0) { $0 + $1.value }
        let moved = counted.filter { $0.change != nil }
        let dayChange = moved.reduce(0) { $0 + ($1.dayChange ?? 0) }
        let previous = moved.reduce(0) { $0 + $1.value / (1 + ($1.change ?? 0) / 100) }
        return Summary(value: value, dayChange: dayChange, dayPercent: previous > 0 ? dayChange / previous * 100 : nil, currency: currency, counted: counted.count, excluded: positions.count - counted.count)
    }

    static func quote(for slug: String?) -> (price: Double, currency: String)? {
        guard let slug else { return nil }
        if let stock = MarketDesk.shared.stocks.first(where: { $0.company?.slug == slug }), let price = stock.priceData?.lastPrice {
            return (price, stock.currency)
        }
        if let data = RadarStore.shared.details[slug]?.defaultInstrument?.priceData, let price = data.lastPrice {
            return (price, data.tradeCurrency ?? "DKK")
        }
        return nil
    }
}
