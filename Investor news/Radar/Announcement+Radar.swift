import Foundation

extension Announcement {
    var isTelling: Bool {
        kind.map { [.results, .raised, .lowered, .guidance].contains($0) } == true
    }

    var isRoutine: Bool {
        if let kind, [.buyback, .managers, .shareholder, .meeting].contains(kind) {
            return true
        }
        let title = report.title.lowercased()
        return ["invitation", "telekonference", "conference call", "finanskalender", "financial calendar", "webcast", "audiocast", "indkaldelse", "notice of", "transaktioner i uge", "aktietilbagekøb", "share buy-back", "share buyback", "ledende medarbejderes", "managers' transactions", "managers’ transactions"].contains { title.contains($0) }
    }
}

extension Report {
    var isRoundup: Bool {
        let title = title.lowercased()
        return title.hasPrefix("dagens aktienyheder") || title.hasPrefix("today's equity news") || title.hasPrefix("today’s equity news")
    }
}

extension Array where Element == Announcement {
    func preferring(_ language: String) -> [Announcement] {
        let key = { (item: Announcement) in item.report.createdAt.timeIntervalSince1970 }
        let preferred = Set(filter { $0.report.lang == language }.map(key))
        var seen = Set<String>()
        return filter { ($0.report.lang == language || !preferred.contains(key($0))) && seen.insert($0.id).inserted }
    }
}
