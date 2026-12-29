import Foundation

enum CompanyFormat {
    static func price(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.precision(.fractionLength(abs(value) < 10 ? 2...4 : 2...2)).locale(locale))
    }

    static func money(_ value: Double, currency: String, locale: Locale) -> String {
        value.formatted(.currency(code: currency).precision(.fractionLength(2)).locale(locale))
    }

    static func compact(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.notation(.compactName).precision(.significantDigits(3)).locale(locale))
    }

    static func compactMoney(_ value: Double, currency: String, locale: Locale) -> String {
        value.formatted(.currency(code: currency).notation(.compactName).precision(.significantDigits(3)).locale(locale))
    }

    static func percent(_ value: Double, locale: Locale, digits: Int = 1, signed: Bool = false) -> String {
        let style = FloatingPointFormatStyle<Double>.Percent(locale: locale).precision(.fractionLength(digits))
        return (value / 100).formatted(signed ? style.sign(strategy: .always()) : style)
    }

    static func ratio(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(locale))
    }

    static func when(_ date: Date, locale: Locale) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return date.formatted(.dateTime.hour().minute().locale(locale))
        }
        if calendar.isDate(date, equalTo: .now, toGranularity: .year) {
            return date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
        }
        return date.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
    }
}
