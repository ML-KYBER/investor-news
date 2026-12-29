import Foundation

nonisolated struct MacroEvent: Identifiable, Sendable {
    nonisolated enum Kind: Sendable {
        case ecb, fed, statistics(String)
    }

    let id: String
    let date: Date
    let kind: Kind
    var period: String?
    var isKey = true

    var source: String {
        switch kind {
        case .ecb: "ECB"
        case .fed: "Federal Reserve"
        case .statistics: "Danmarks Statistik"
        }
    }
}

nonisolated enum MacroCalendar {
    private static let ecbDecisions = [
        "2026-12-17",
        "2027-02-04", "2027-03-18", "2027-04-29", "2027-06-10", "2027-07-22", "2027-09-09", "2027-10-28", "2027-12-16",
        "2028-02-03", "2028-03-23", "2028-05-04", "2028-06-08", "2028-07-20", "2028-09-07", "2028-10-12", "2028-12-07",
    ]

    private static let fedDecisions = ["2026-12-09"]

    private static let keyStatistics = [
        "prisindeks", "nationalregnskab", "bnp", "ledighed", "beskæftigelse", "betalingsbalance", "udenrigshandel",
        "detailomsætning", "detailhandel", "industriens produktion", "konjunktur", "forbrugerforventninger", "boligsalg",
        "ejendomssalg", "lønindeks", "lønudvikling", "konkurser", "offentlig", "byggeaktivitet",
    ]

    static var banks: [MacroEvent] {
        ecbDecisions.compactMap { day in
            moment(day, hour: 14, minute: 15, zone: "Europe/Berlin").map { MacroEvent(id: "ecb-" + day, date: $0, kind: .ecb) }
        } + fedDecisions.compactMap { day in
            moment(day, hour: 14, minute: 0, zone: "America/New_York").map { MacroEvent(id: "fed-" + day, date: $0, kind: .fed) }
        }
    }

    static func events() async -> [MacroEvent] {
        let today = Calendar.current.startOfDay(for: .now)
        let statistics = await withTaskGroup(of: [MacroEvent].self) { group in
            for page in 1...5 {
                group.addTask { await releases(page: page) }
            }
            var all: [MacroEvent] = []
            for await events in group {
                all += events
            }
            return all
        }
        var seen = Set<String>()
        return (banks + statistics)
            .filter { $0.date >= today && seen.insert($0.id).inserted }
            .sorted { $0.date < $1.date }
    }

    @concurrent private static func releases(page: Int) async -> [MacroEvent] {
        guard let url = URL(string: "https://www.dst.dk/da/Statistik/planlagte?days=b&page=\(page)"),
              let data = try? await URLSession.shared.data(from: url).0,
              let html = String(data: data, encoding: .utf8)
        else { return [] }
        return releases(in: html)
    }

    static func releases(in html: String) -> [MacroEvent] {
        let rows = html.components(separatedBy: "<tr>").dropFirst()
        return rows.compactMap { row -> MacroEvent? in
            let cells = row.components(separatedBy: "<td").dropFirst().map { cell -> String in
                guard let start = cell.firstIndex(of: ">"), let end = cell.range(of: "</td>") else { return "" }
                return plain(String(cell[cell.index(after: start)..<end.lowerBound]))
            }
            guard cells.count >= 6, cells[2] == "Nyt", !cells[3].isEmpty,
                  let date = moment(cells[0], dayFirst: true, time: cells[1])
            else { return nil }
            let title = cells[3]
            let lowered = title.lowercased()
            var event = MacroEvent(id: "dst-" + cells[0] + title, date: date, kind: .statistics(title))
            event.period = cells[5].isEmpty ? nil : cells[5]
            event.isKey = keyStatistics.contains { lowered.contains($0) }
            return event
        }
    }

    private static func plain(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (entity, character) in ["&#8209;": "-", "&amp;": "&", "&nbsp;": " ", "&#230;": "æ", "&#248;": "ø", "&#229;": "å", "&#198;": "Æ", "&#216;": "Ø", "&#197;": "Å"] {
            text = text.replacingOccurrences(of: entity, with: character)
        }
        return text.replacingOccurrences(of: "\u{2011}", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func moment(_ day: String, hour: Int, minute: Int, zone: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let timeZone = TimeZone(identifier: zone) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour, minute: minute))
    }

    private static func moment(_ day: String, dayFirst: Bool, time: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        let clock = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return moment("\(parts[2])-\(parts[1])-\(parts[0])", hour: clock.first ?? 8, minute: clock.dropFirst().first ?? 0, zone: "Europe/Copenhagen")
    }
}
