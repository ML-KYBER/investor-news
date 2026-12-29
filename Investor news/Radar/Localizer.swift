import Foundation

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
