import Foundation

nonisolated enum BriefingVariant: String, Codable, Sendable {
    case preOpen, morning, midday, evening, weekend

    static func current(now: Date = .now) -> BriefingVariant {
        let calendar = Calendar.current
        if calendar.isDateInWeekend(now) {
            return .weekend
        }
        let hour = calendar.component(.hour, from: now)
        if hour < 9 {
            return .preOpen
        }
        if hour < 12 {
            return .morning
        }
        return hour < 17 ? .midday : .evening
    }

    var sinceClose: Bool {
        self == .weekend || self == .preOpen
    }

    var title: LocalizedStringResource {
        switch self {
        case .preOpen, .morning: "Morning briefing"
        case .midday: "Midday briefing"
        case .evening: "Evening briefing"
        case .weekend: "Weekend briefing"
        }
    }
}

extension TradingDay {
    static func newsStart(now: Date) -> Date {
        BriefingVariant.current(now: now).sinceClose ? lastClose(now: now) : now.addingTimeInterval(-86_400)
    }

    static func recentStart(now: Date) -> Date {
        BriefingVariant.current(now: now).sinceClose ? lastClose(now: now) : now.addingTimeInterval(-36 * 3600)
    }

    static func lastCloseWasFriday(now: Date) -> Bool {
        Calendar.current.component(.weekday, from: lastClose(now: now)) == 6
    }

    static func lastCloseTitle(now: Date, locale: Locale) -> String {
        let L = Localizer(locale: locale)
        let calendar = Calendar.current
        let close = lastClose(now: now)
        let weekday = calendar.component(.weekday, from: close)
        if weekday == 6 {
            return L("Friday's market")
        }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) ?? now
        if calendar.isDate(close, inSameDayAs: yesterday) {
            return L("Yesterday's market")
        }
        switch weekday {
        case 2: return L("Monday's market")
        case 3: return L("Tuesday's market")
        case 4: return L("Wednesday's market")
        default: return L("Thursday's market")
        }
    }
}
