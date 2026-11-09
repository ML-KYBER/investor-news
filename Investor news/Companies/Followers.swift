import Foundation
import Observation

@Observable
final class FollowerHistory {
    static let shared = FollowerHistory()

    private(set) var days: [String: [String: Int]] = [:]

    private static let fileURL = URL.applicationSupportDirectory.appending(path: "followers.json")
    private static let keep = 120

    init() {
        if let data = try? Data(contentsOf: Self.fileURL), let value = try? JSONDecoder().decode([String: [String: Int]].self, from: data) {
            days = value
        }
    }

    func record(_ stocks: [DanishStock]) {
        var counts: [String: Int] = [:]
        for stock in stocks {
            guard let slug = stock.company?.slug, let count = stock.company?.followersCount else { continue }
            counts[slug] = max(counts[slug] ?? 0, count)
        }
        guard !counts.isEmpty else { return }
        let key = Self.key(.now)
        guard days[key] != counts else { return }
        days[key] = counts
        let cutoff = Self.key(Calendar.current.date(byAdding: .day, value: -Self.keep, to: .now) ?? .now)
        days = days.filter { $0.key >= cutoff }
        try? FileManager.default.createDirectory(at: Self.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(days) {
            try? data.write(to: Self.fileURL, options: .atomic)
        }
    }

    func change(_ slug: String?, days span: Int) -> Int? {
        guard let slug else { return nil }
        let keys = days.keys.sorted()
        guard let latestKey = keys.last, let latest = days[latestKey]?[slug] else { return nil }
        let target = Self.key(Calendar.current.date(byAdding: .day, value: -span, to: .now) ?? .now)
        guard let baseKey = keys.last(where: { $0 <= target }), let base = days[baseKey]?[slug] else { return nil }
        return latest - base
    }

    var firstDay: Date? {
        days.keys.min().flatMap { try? Date($0, strategy: Self.style) }
    }

    private static let style = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()

    private static func key(_ date: Date) -> String {
        date.formatted(style)
    }
}
