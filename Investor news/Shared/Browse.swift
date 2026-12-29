import SwiftUI

enum Browse {
    static let columns = [
        GridItem(.flexible(), spacing: 12, alignment: .top),
        GridItem(.flexible(), spacing: 12, alignment: .top),
    ]

    static func groups<Item>(_ items: [Item], by component: Calendar.Component, date: (Item) -> Date) -> [(start: Date, items: [Item])] {
        var groups: [(start: Date, items: [Item])] = []
        for item in items {
            let moment = date(item)
            let start = Calendar.current.dateInterval(of: component, for: moment)?.start ?? moment
            if let index = groups.firstIndex(where: { $0.start == start }) {
                groups[index].items.append(item)
            } else {
                groups.append((start: start, items: [item]))
            }
        }
        return groups
    }

    static func agenda<Item>(_ items: [Item], day: (Item) -> Date?) -> [(start: Date, items: [Item])] {
        var groups: [Date: [Item]] = [:]
        for item in items {
            guard let moment = day(item) else { continue }
            groups[Calendar.current.startOfDay(for: moment), default: []].append(item)
        }
        return groups.keys.sorted().map { (start: $0, items: groups[$0] ?? []) }
    }

    static func month(_ date: Date, locale: Locale) -> String {
        let format: Date.FormatStyle = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
            ? .dateTime.month(.wide)
            : .dateTime.month(.wide).year()
        return sentence(date.formatted(format.locale(locale)), locale: locale)
    }

    static func weekday(_ date: Date, locale: Locale) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return String(localized: LocalizedStringResource("Today", locale: locale))
        }
        if calendar.isDateInTomorrow(date) {
            return String(localized: LocalizedStringResource("Tomorrow", locale: locale))
        }
        if calendar.isDateInYesterday(date) {
            return String(localized: LocalizedStringResource("Yesterday", locale: locale))
        }
        return sentence(date.formatted(.dateTime.weekday(.wide).locale(locale)), locale: locale)
    }

    static func dayInline(_ date: Date, locale: Locale) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return String(localized: LocalizedStringResource("today", locale: locale))
        }
        if calendar.isDateInYesterday(date) {
            return String(localized: LocalizedStringResource("yesterday", locale: locale))
        }
        if calendar.isDateInTomorrow(date) {
            return String(localized: LocalizedStringResource("tomorrow", locale: locale))
        }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
    }

    static func day(_ date: Date, locale: Locale) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) || calendar.isDateInYesterday(date) || calendar.isDateInTomorrow(date) {
            return weekday(date, locale: locale)
        }
        return sentence(date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)), locale: locale)
    }

    static func sentence(_ text: String, locale: Locale) -> String {
        text.prefix(1).uppercased(with: locale) + text.dropFirst()
    }

    static func companies(in list: [Company]) -> [Company] {
        var counts: [String: (company: Company, count: Int)] = [:]
        for company in list {
            counts[company.name, default: (company: company, count: 0)].count += 1
        }
        return counts.values
            .sorted { $0.count == $1.count ? $0.company.name < $1.company.name : $0.count > $1.count }
            .map { $0.company }
    }
}
