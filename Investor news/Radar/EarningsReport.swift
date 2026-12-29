import Foundation

struct EarningsQuarter: Codable, Hashable, Identifiable {
    let year: Int
    let quarter: Int
    let currency: String?
    let revenue: Double?
    let ebit: Double?
    let netIncome: Double?
    let eps: Double?

    var id: String { "\(year)-Q\(quarter)" }

    var label: String { "Q\(quarter) \(year)" }

    var shortLabel: String { "Q\(quarter) \(year % 100)" }
}

struct GuidanceLine: Codable, Hashable {
    let metric: String
    let figure: String
    let status: String
}

struct ResultsFigure: Codable, Hashable {
    let metric: String
    let figure: String
    let change: String?
}

struct ResultReaction: Codable, Hashable, Identifiable {
    let date: Date
    let percent: Double

    var id: Date { date }

    static func following(_ date: Date, history: [PricePoint]) -> ResultReaction? {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        let afterClose = calendar.component(.hour, from: date) >= 17
        guard let target = history.firstIndex(where: { afterClose ? $0.date > day.addingTimeInterval(86_399) : $0.date >= day }), target > 0 else { return nil }
        let previous = history[target - 1]
        guard previous.price > 0, history[target].date.timeIntervalSince(day) < 5 * 86_400 else { return nil }
        return ResultReaction(date: date, percent: (history[target].price / previous.price - 1) * 100)
    }
}

struct EarningsReport: Codable {
    enum Phase {
        case preview, scorecard
    }

    var slug: String
    var name: String
    var logo: URL?
    var nextDate: Date?
    var nextPeriod: String?
    var results: Announcement?
    var guidanceSource: Announcement?
    var quarters: [EarningsQuarter] = []
    var years: [EarningsQuarter] = []
    var lastReportDate: Date?
    var lastReaction: Double?
    var shortNow: Double?
    var shortBefore: Double?
    var guidance: [GuidanceLine] = []
    var guidanceKey: String?
    var figures: [ResultsFigure] = []
    var figuresKey: String?
    var pastReactions: [ResultReaction]?
    var updatedAt = Date.now

    static let before: TimeInterval = 7 * 86_400
    static let after: TimeInterval = 4 * 86_400

    var company: Company {
        Company(name: name, slug: slug, squareLogoUrl: logo)
    }

    func phase(now: Date = .now) -> Phase? {
        if let results, results.report.createdAt > now.addingTimeInterval(-Self.after) {
            return .scorecard
        }
        let today = Calendar.current.startOfDay(for: now)
        if let nextDate, nextDate >= today, nextDate < today.addingTimeInterval(Self.before) {
            return .preview
        }
        return nil
    }

    var period: String? {
        if phase() == .scorecard, let results {
            return Self.period(in: results.report.title) ?? nextPeriod.map(Self.label)
        }
        return nextPeriod.map(Self.label)
    }

    var latestQuarter: EarningsQuarter? {
        quarters.max { ($0.year, $0.quarter) < ($1.year, $1.quarter) }
    }

    var reportedQuarter: EarningsQuarter? {
        guard phase() == .scorecard, let results, let latest = latestQuarter else { return nil }
        let title = results.report.title
        guard let match = Self.quarterMatch(in: title), match.year == latest.year, match.quarter == latest.quarter else { return nil }
        return latest
    }

    func comparison(for quarter: EarningsQuarter) -> EarningsQuarter? {
        quarters.first { $0.year == quarter.year - 1 && $0.quarter == quarter.quarter }
    }

    var expectedQuarter: (year: Int, quarter: Int)? {
        guard let nextPeriod else { return nil }
        let parts = nextPeriod.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), parts[1].hasPrefix("Q"), let quarter = Int(parts[1].dropFirst()) else { return nil }
        return (year, quarter)
    }

    var sameQuarterLastYear: EarningsQuarter? {
        guard let expected = expectedQuarter else { return nil }
        return quarters.first { $0.year == expected.year - 1 && $0.quarter == expected.quarter }
    }

    nonisolated static func label(_ period: String) -> String {
        period.split(separator: "-").reversed().joined(separator: " ")
    }

    static func period(in title: String) -> String? {
        quarterMatch(in: title).map { "Q\($0.quarter) \($0.year)" }
    }

    static func quarterMatch(in title: String) -> (year: Int, quarter: Int)? {
        if let match = title.firstMatch(of: /(?i)Q([1-4])[ .\/-]*(20[0-9]{2})/), let quarter = Int(match.output.1), let year = Int(match.output.2) {
            return (year, quarter)
        }
        if let match = title.firstMatch(of: /(?i)([1-4])\. kvartal[ .]*(20[0-9]{2})/), let quarter = Int(match.output.1), let year = Int(match.output.2) {
            return (year, quarter)
        }
        if let match = title.firstMatch(of: /(?i)(20[0-9]{2})[ .\/-]*Q([1-4])/), let year = Int(match.output.1), let quarter = Int(match.output.2) {
            return (year, quarter)
        }
        return nil
    }
}
