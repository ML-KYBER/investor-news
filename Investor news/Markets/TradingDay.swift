import Foundation

enum TradingDay {
    private static let closingDays: Set<String> = [
        "2026-01-01", "2026-04-02", "2026-04-03", "2026-04-06", "2026-05-14", "2026-05-15", "2026-05-25", "2026-06-05", "2026-12-24", "2026-12-25", "2026-12-31",
        "2027-01-01", "2027-03-25", "2027-03-26", "2027-03-29", "2027-05-06", "2027-05-07", "2027-05-17", "2027-12-24", "2027-12-31",
    ]

    static func isClosed(_ day: Date, in calendar: Calendar = .current) -> Bool {
        if calendar.isDateInWeekend(day) {
            return true
        }
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        guard let year = parts.year, let month = parts.month, let date = parts.day else { return false }
        return closingDays.contains(String(format: "%04ld-%02ld-%02ld", year, month, date))
    }

    static func moveLabel(_ updatedAt: Date?, locale: Locale) -> String {
        let calendar = Calendar.current
        guard let updatedAt, !calendar.isDateInToday(updatedAt) else {
            return String(localized: LocalizedStringResource("today", locale: locale))
        }
        if calendar.isDateInYesterday(updatedAt) {
            return String(localized: LocalizedStringResource("yesterday", locale: locale))
        }
        return updatedAt.formatted(.dateTime.weekday(.wide).locale(locale))
    }

    static func lastSession(now: Date = .now) -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let opening = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: today) ?? today
        return isClosed(today) || now < opening ? previousWeekday(before: today) : today
    }

    static func previousWeekday(before day: Date) -> Date {
        let calendar = Calendar.current
        var candidate = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: day)) ?? day
        for _ in 0..<10 where isClosed(candidate) {
            candidate = calendar.date(byAdding: .day, value: -1, to: candidate) ?? candidate
        }
        return candidate
    }

    static func close(on day: Date) -> Date {
        Calendar.current.date(bySettingHour: 17, minute: 0, second: 0, of: day) ?? day
    }

    static func reasonStart(now: Date = .now) -> Date {
        close(on: previousWeekday(before: lastSession(now: now)))
    }

    static func earlierReasonStart(now: Date = .now) -> Date {
        close(on: previousWeekday(before: previousWeekday(before: lastSession(now: now))))
    }

    static func lastClose(now: Date = .now) -> Date {
        let session = lastSession(now: now)
        let end = close(on: session)
        return end <= now ? end : close(on: previousWeekday(before: session))
    }

    static func displayDay(now: Date = .now) -> Date {
        let calendar = Calendar.current
        var day = calendar.startOfDay(for: now)
        for _ in 0..<10 where isClosed(day) {
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        }
        return day
    }
}
