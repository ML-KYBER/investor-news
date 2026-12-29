import Foundation
import Testing
@testable import InvestorNews

struct FormatTests {
    @Test func percentagesFollowTheLanguage() {
        #expect(plain(CompanyFormat.percent(7.36, locale: danish)) == "7,4 %")
        #expect(plain(CompanyFormat.percent(7.36, locale: english)) == "7.4%")
        #expect(plain(CompanyFormat.percent(7.36, locale: danish, digits: 2, signed: true)) == "+7,36 %")
        #expect(plain(MoveExplanation.signed(-1.25, locale: english)) == "-1.2%")
    }

    @Test func aSmallPriceKeepsItsDecimals() {
        #expect(CompanyFormat.price(0.0834, locale: english) == "0.0834")
        #expect(CompanyFormat.price(9.5, locale: danish) == "9,50")
        #expect(CompanyFormat.price(1234.5, locale: danish) == "1.234,50")
    }

    @Test func largeAmountsAreShortened() {
        #expect(plain(CompanyFormat.compact(2_340_000_000, locale: danish)).hasPrefix("2,34 mia"))
        #expect(plain(CompanyFormat.compact(528_000_000, locale: english)).lowercased().hasPrefix("528m"))
    }

    @Test func aSentenceIsLoweredUnlessItStartsWithAnAbbreviation() {
        let L = Localizer(locale: english)
        #expect(L.lowered("After results") == "after results")
        #expect(L.lowered("EBIT margin") == "EBIT margin")
        #expect(L.lowered("") == "")
    }

    @Test func daysAreGroupedNewestFirstAndAgendasOldestFirst() {
        let dates = [day(2026, 11, 12, 18), day(2026, 11, 10, 9), day(2026, 11, 12, 8)]
        let groups = Browse.groups(dates, by: .day) { $0 }
        #expect(groups.map(\.start) == [day(2026, 11, 12), day(2026, 11, 10)])
        #expect(groups.map(\.items.count) == [2, 1])
        #expect(Browse.agenda(dates) { $0 }.map(\.start) == [day(2026, 11, 10), day(2026, 11, 12)])
    }

    @Test func calendarDaysAreReadInTheReadersTimeZone() {
        #expect(CalendarEvent.day(from: "2026-11-12") == day(2026, 11, 12))
        #expect(CalendarEvent.day(from: "soon") == nil)
        #expect(CalendarEvent(date: "2026-11-12", type: "INTERIM_REPORT", period: "2026-Q3").title(locale: english) == "Interim report Q3 2026")
    }
}

struct StringCatalogTests {
    private static let neutral: Set<String> = ["", "%@", "%@ %@", "%@. %@", "%lld", "0", "AirPlay", "C25", "Histogram", "MACD", "RSI", "Short", "Signal", "WACC"]

    private struct Catalog: Decodable {
        struct Entry: Decodable {
            struct Localization: Decodable {
                struct Unit: Decodable {
                    let value: String
                }

                let stringUnit: Unit?
            }

            let shouldTranslate: Bool?
            let localizations: [String: Localization]?
        }

        let strings: [String: Entry]
    }

    private func entries(_ path: String) throws -> [String: Catalog.Entry] {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: root.appending(path: path))).strings.filter { $0.value.shouldTranslate != false }
    }

    private func placeholders(_ text: String) -> [String] {
        text.matches(of: /%(?:\d+\$)?(lld|lf|@|%)/).map { String($0.output.1) }.sorted()
    }

    @Test("Every text has a Danish version", arguments: ["Investor news/Localizable.xcstrings", "Investor news/AppShortcuts.xcstrings", "Investor news widgets/Localizable.xcstrings"])
    func translated(path: String) throws {
        let missing = try entries(path).filter { !Self.neutral.contains($0.key) && $0.value.localizations?["da"] == nil }.keys.sorted()
        #expect(missing == [])
    }

    @Test("A translation keeps the placeholders of the original", arguments: ["Investor news/Localizable.xcstrings", "Investor news widgets/Localizable.xcstrings"])
    func placeholdersMatch(path: String) throws {
        for (key, entry) in try entries(path) {
            guard let danish = entry.localizations?["da"]?.stringUnit?.value else { continue }
            let english = entry.localizations?["en"]?.stringUnit?.value ?? key
            #expect(placeholders(danish) == placeholders(english), "\(key)")
        }
    }

    @Test func noTextHasALongDash() throws {
        for path in ["Investor news/Localizable.xcstrings", "Investor news widgets/Localizable.xcstrings"] {
            for (key, entry) in try entries(path) {
                #expect(!([key] + (entry.localizations?.values.compactMap(\.stringUnit?.value) ?? [])).contains { $0.contains("\u{2014}") }, "\(key)")
            }
        }
    }
}
