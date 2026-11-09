import SwiftUI

enum RadarProfile: String, CaseIterable, Identifiable {
    case investor, analyst

    static let key = "radarProfile"
    static let staffKey = "radarHCAStaff"

    var id: String { rawValue }

    static var current: RadarProfile {
        RadarProfile(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .investor
    }

    static var isStaff: Bool {
        UserDefaults.standard.bool(forKey: staffKey)
    }

    static var signature: String {
        current.rawValue + (isStaff ? "+hca" : "")
    }

    static func migrate() {
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: key) == "hca" else { return }
        defaults.set(true, forKey: staffKey)
        defaults.set(RadarProfile.investor.rawValue, forKey: key)
    }

    var title: LocalizedStringResource {
        switch self {
        case .investor: "Investor"
        case .analyst: "Analyst"
        }
    }

    var symbol: String {
        switch self {
        case .investor: "person.crop.circle"
        case .analyst: "chart.bar.doc.horizontal"
        }
    }

    var avatar: String {
        switch self {
        case .investor: "person.fill"
        case .analyst: "chart.bar.fill"
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .investor: "Your stocks first, in plain language: prices, reasons and what comes next."
        case .analyst: "Deeper: key figures, sector peers, short interest, transcripts and research summaries."
        }
    }
}

nonisolated enum FactKind: String, Codable, CaseIterable, Sendable {
    case index, breadth, sector, move, turnover, announcement, mention, buzz, theme, hcaPost, hcaReport, webcast, morgenbors, insider, short, calendar, macro, quote, listing, figure, peer

    var title: LocalizedStringResource {
        switch self {
        case .index: "Index"
        case .breadth: "Breadth"
        case .sector: "Sector"
        case .move: "Share price"
        case .turnover: "Turnover"
        case .announcement: "Company announcement"
        case .mention: "Media"
        case .buzz: "Media barometer"
        case .theme: "Theme"
        case .hcaPost: "HCA post"
        case .hcaReport: "HCA research"
        case .webcast: "HCA event"
        case .morgenbors: "Morgenbørs"
        case .insider: "Insider trade"
        case .short: "Short position"
        case .calendar: "Calendar"
        case .macro: "Macro"
        case .quote: "Rates and currencies"
        case .listing: "IPO"
        case .figure: "Key figures"
        case .peer: "Peer company"
        }
    }

    var symbol: String {
        switch self {
        case .index: "chart.line.uptrend.xyaxis"
        case .breadth: "circle.lefthalf.filled"
        case .sector: "square.grid.2x2"
        case .move: "arrow.up.arrow.down"
        case .turnover: "arrow.left.arrow.right"
        case .announcement: "megaphone.fill"
        case .mention: "newspaper"
        case .buzz: "flame"
        case .theme: "tag"
        case .hcaPost: "text.bubble"
        case .hcaReport: "doc.text"
        case .webcast: "play.rectangle"
        case .morgenbors: "sunrise"
        case .insider: "person.badge.key"
        case .short: "chart.line.downtrend.xyaxis"
        case .calendar: "calendar"
        case .macro: "building.columns"
        case .quote: "percent"
        case .listing: "bell"
        case .figure: "number"
        case .peer: "arrow.triangle.branch"
        }
    }
}

nonisolated enum FactRing: String, Codable, Sendable {
    case own, client, market
}

nonisolated struct FactMove: Codable, Hashable, Sendable {
    let text: String
    let value: Double
}

nonisolated struct FactRef: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let kind: FactKind
    let title: String
    let source: String
    let date: Date
    var url: URL?
    var contentID: String?
    var slug: String?
    var company: String?
}

nonisolated struct FactSnapshot: Sendable {
    let id: String
    let kind: FactKind
    let ring: FactRing
    let line: String
    let companies: [String]
    let names: [String]
    let date: Date
    let weight: Double
}

struct Fact: Identifiable {
    enum Payload {
        case headline(Headline)
        case report(Report)
        case announcement(Announcement)
        case presentation(Presentation)
        case company(Company)
        case event(MarketEvent)
        case headlines([Headline])
        case none
    }

    let ref: FactRef
    let line: String
    let companies: [String]
    let names: [String]
    let moves: [FactMove]
    let ring: FactRing
    let weight: Double
    let payload: Payload
    var detail: String?
    var detailSymbol: String?
    var value: String?
    var isTelling = false
    var isRoutine = false

    var id: String { ref.id }

    var styled: AttributedString {
        FactStyle.styled(line, names: names, moves: moves)
    }

    var snapshot: FactSnapshot {
        FactSnapshot(id: ref.id, kind: ref.kind, ring: ring, line: line, companies: companies, names: names, date: ref.date, weight: weight)
    }
}

enum FactStyle {
    static func styled(_ sentence: String, names: [String], moves: [FactMove]) -> AttributedString {
        var result = AttributedString(sentence)
        for name in names where name.count > 1 {
            var start = result.startIndex
            while start < result.endIndex, let range = result[start...].range(of: name) {
                result[range].inlinePresentationIntent = .stronglyEmphasized
                start = range.upperBound
            }
        }
        for move in moves where !move.text.isEmpty {
            var start = result.startIndex
            while start < result.endIndex, let range = result[start...].range(of: move.text) {
                result[range].foregroundColor = move.value >= 0 ? .green : .red
                result[range].inlinePresentationIntent = .stronglyEmphasized
                start = range.upperBound
            }
        }
        return result
    }
}

struct Localizer {
    let locale: Locale

    func callAsFunction(_ value: String.LocalizationValue) -> String {
        String(localized: LocalizedStringResource(value, locale: locale))
    }

    func resource(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }

    func lowered(_ text: String) -> String {
        guard let first = text.first, first.isUppercase, text.dropFirst().first?.isUppercase != true else { return text }
        return first.lowercased() + text.dropFirst()
    }

    func signed(_ percent: Double) -> String {
        MoveExplanation.signed(percent, locale: locale)
    }

    func percent(_ value: Double, digits: Int = 1) -> String {
        (value / 100).formatted(.percent.precision(.fractionLength(digits)).locale(locale))
    }

    func number(_ value: Double, digits: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
    }

    func money(_ value: Double, currency: String) -> String {
        CompanyFormat.compactMoney(value, currency: currency, locale: locale)
    }

    func day(_ date: Date) -> String {
        Browse.day(date, locale: locale)
    }

    func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute().locale(locale))
    }

    func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }
}
