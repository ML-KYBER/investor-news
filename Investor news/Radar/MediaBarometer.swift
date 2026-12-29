import Foundation

struct MediaBuzz: Identifiable {
    let slug: String
    let recent: [Headline]
    let week: [Headline]
    let average: Double

    var id: String {
        slug
    }

    var outlets: Int {
        Set(recent.map(\.source)).count
    }

    var isUnusual: Bool {
        recent.count >= 3 && Double(recent.count) >= 3 * max(average, 0.5)
    }
}

enum MediaBarometer {
    static func buzz(_ headlines: [Headline], now: Date = .now) -> [MediaBuzz] {
        let dayAgo = now.addingTimeInterval(-86_400)
        let weekAgo = now.addingTimeInterval(-7 * 86_400)
        var bySlug: [String: [Headline]] = [:]
        for headline in headlines where headline.date > weekAgo {
            for slug in headline.companies {
                bySlug[slug, default: []].append(headline)
            }
        }
        return bySlug.map { slug, items in
            let sorted = items.sorted { $0.date > $1.date }
            let recent = sorted.filter { $0.date > dayAgo }
            return MediaBuzz(slug: slug, recent: recent, week: sorted, average: Double(sorted.count - recent.count) / 6)
        }
        .sorted { ($0.recent.count, $0.week.count, $1.slug) > ($1.recent.count, $1.week.count, $0.slug) }
    }

    static func mentions(of slug: String, in headlines: [Headline]) -> [Headline] {
        headlines.filter { $0.companies.contains(slug) }.sorted { $0.date > $1.date }
    }

    static func stocks(_ stocks: [DanishStock]) -> [String: DanishStock] {
        var best: [String: DanishStock] = [:]
        for stock in stocks {
            guard let slug = stock.company?.slug else { continue }
            if let current = best[slug], (current.priceData?.dailyTurnover ?? 0) >= (stock.priceData?.dailyTurnover ?? 0) {
                continue
            }
            best[slug] = stock
        }
        return best
    }
}
