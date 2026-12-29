import Foundation
import Testing
@testable import InvestorNews

struct TradingDayTests {
    private func easter(_ year: Int) -> Date {
        let a = year % 19, b = year / 100, c = year % 100
        let d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        return day(year, (h + l - 7 * m + 114) / 31, (h + l - 7 * m + 114) % 31 + 1)
    }

    @Test("The closing days follow from Easter and the fixed holidays", arguments: [2026, 2027])
    func closingDays(year: Int) {
        let calendar = Calendar.current
        let moving = [-3, -2, 1, 39, 40, 50].map { calendar.date(byAdding: .day, value: $0, to: easter(year))! }
        let fixed = [day(year, 1, 1), day(year, 6, 5), day(year, 12, 24), day(year, 12, 25), day(year, 12, 26), day(year, 12, 31)]
        let expected = Set((moving + fixed).filter { !calendar.isDateInWeekend($0) })
        let days = calendar.range(of: .day, in: .year, for: day(year, 1, 1))!.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: day(year, 1, 1)) }
        let closed = Set(days.filter { !calendar.isDateInWeekend($0) && TradingDay.isClosed($0) })
        #expect(closed == expected)
    }

    @Test func theDayBelongsToYesterdayUntilTheMarketOpens() {
        #expect(TradingDay.lastSession(now: day(2026, 11, 12, 8, 59)) == day(2026, 11, 11))
        #expect(TradingDay.lastSession(now: day(2026, 11, 12, 9)) == day(2026, 11, 12))
        #expect(TradingDay.lastSession(now: day(2026, 11, 15, 14)) == day(2026, 11, 13))
        #expect(TradingDay.lastSession(now: day(2026, 11, 16, 8)) == day(2026, 11, 13))
    }

    @Test func newYearAndEasterAreSteppedOver() {
        #expect(TradingDay.lastSession(now: day(2027, 1, 4, 8)) == day(2026, 12, 30))
        #expect(TradingDay.previousWeekday(before: day(2027, 3, 30)) == day(2027, 3, 24))
        #expect(TradingDay.displayDay(now: day(2026, 12, 24, 10)) == day(2026, 12, 28))
        #expect(TradingDay.displayDay(now: day(2026, 11, 12, 10)) == day(2026, 11, 12))
    }

    @Test func newsCountsFromTheCloseBeforeTheSession() {
        #expect(TradingDay.reasonStart(now: day(2026, 11, 16, 10)) == day(2026, 11, 13, 17))
        #expect(TradingDay.reasonStart(now: day(2026, 11, 14, 10)) == day(2026, 11, 12, 17))
        #expect(TradingDay.earlierReasonStart(now: day(2026, 11, 16, 10)) == day(2026, 11, 12, 17))
    }

    @Test func theLastCloseIsNeverInTheFuture() {
        #expect(TradingDay.lastClose(now: day(2026, 11, 12, 16, 59)) == day(2026, 11, 11, 17))
        #expect(TradingDay.lastClose(now: day(2026, 11, 12, 17)) == day(2026, 11, 12, 17))
        #expect(TradingDay.lastClose(now: day(2026, 11, 15, 12)) == day(2026, 11, 13, 17))
    }

    @Test func theBriefingLooksBackToTheCloseBeforeOpeningAndAtWeekends() {
        #expect(BriefingVariant.current(now: day(2026, 11, 12, 8, 59)) == .preOpen)
        #expect(BriefingVariant.current(now: day(2026, 11, 12, 9)) == .morning)
        #expect(BriefingVariant.current(now: day(2026, 11, 12, 12)) == .midday)
        #expect(BriefingVariant.current(now: day(2026, 11, 12, 17)) == .evening)
        #expect(BriefingVariant.current(now: day(2026, 11, 14, 12)) == .weekend)
        #expect(TradingDay.newsStart(now: day(2026, 11, 14, 12)) == day(2026, 11, 13, 17))
        #expect(TradingDay.newsStart(now: day(2026, 11, 12, 8)) == day(2026, 11, 11, 17))
        #expect(TradingDay.newsStart(now: day(2026, 11, 12, 12)) == day(2026, 11, 11, 12))
    }

    @Test func theLastDayIsCalledByItsName() {
        #expect(TradingDay.lastCloseTitle(now: day(2026, 11, 12, 8), locale: english) == "Yesterday's market")
        #expect(TradingDay.lastCloseTitle(now: day(2026, 11, 15, 8), locale: english) == "Friday's market")
        #expect(TradingDay.lastCloseTitle(now: day(2026, 12, 25, 8), locale: english) == "Wednesday's market")
    }
}

struct MacroCalendarTests {
    private func utc(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test func decisionsFollowTheClockOfTheBank() {
        let dates = Dictionary(uniqueKeysWithValues: MacroCalendar.banks.map { ($0.id, $0.date) })
        #expect(dates["ecb-2027-02-04"] == utc(2027, 2, 4, 13, 15))
        #expect(dates["ecb-2027-07-22"] == utc(2027, 7, 22, 12, 15))
        #expect(dates["fed-2026-12-09"] == utc(2026, 12, 9, 19, 0))
    }

    @Test func theCentralBankDecidesOnThursdays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let ecb = MacroCalendar.banks.filter { $0.source == "ECB" }
        #expect(ecb.count > 8)
        #expect(ecb.allSatisfy { calendar.component(.weekday, from: $0.date) == 5 })
    }

    @Test func releasesAreReadFromTheTable() throws {
        func row(_ date: String, _ kind: String, _ title: String) -> String {
            "<tr><td>\(date)</td><td>08:00</td><td>\(kind)</td><td><a href=\"/x\">\(title)</a></td><td>-</td><td>Oktober 2026</td></tr>"
        }
        let html = "<table><tr><th>Dato</th></tr>" + row("10-11-2026", "Nyt", "Forbrugerprisindeks") + row("10-11-2026", "Publikation", "Statistisk &#229;rbog") + row("11-07-2027", "Nyt", "Biblioteker &amp; museer") + "<tr><td>broken</td></tr></table>"
        let events = MacroCalendar.releases(in: html)
        #expect(events.count == 2)
        let prices = try #require(events.first)
        #expect(prices.date == utc(2026, 11, 10, 7, 0))
        #expect(prices.isKey)
        #expect(prices.period == "Oktober 2026")
        #expect(events.last?.date == utc(2027, 7, 11, 6, 0))
        #expect(events.last?.isKey == false)
        #expect(events.last?.id.hasSuffix("Biblioteker & museer") == true)
    }
}

struct IndexBeforeOpeningTests {
    private let evening = day(2026, 11, 10, 17)
    private let close = day(2026, 11, 11, 17)

    @Test func aResetFigureBeforeTheOpeningGivesWayToTheLastTradingDay() {
        let shown = index(value: 2024.89, change: 0, at: day(2026, 11, 12, 8), history: [(evening, 2001.03), (day(2026, 11, 11, 9), 2009.71), (close, 2024.89)]).beforeOpening
        #expect(isClose(shown.priceData?.diff1dprc, 1.1924, within: 0.0001))
        #expect(shown.priceData?.updatedAt == close)
        #expect(shown.session.count == 2)
    }

    @Test func aDayThatHasBegunIsLeftAlone() {
        let flat = index(value: 2024.89, change: 0, at: day(2026, 11, 12, 10), history: [(close, 2024.89), (day(2026, 11, 12, 9), 2020)]).beforeOpening
        #expect(flat.priceData?.diff1dprc == 0)
        let moving = index(value: 2030, change: 0.25, at: day(2026, 11, 12, 9, 2), history: [(evening, 2001.03), (close, 2024.89)]).beforeOpening
        #expect(moving.priceData?.diff1dprc == 0.25)
        #expect(moving.priceData?.livePrice == 2030)
    }

    @Test func withoutADayToCompareWithNothingIsMadeUp() {
        #expect(index(value: 2024.89, change: 0, at: day(2026, 11, 12, 8), history: [(close, 2024.89)]).beforeOpening.priceData?.diff1dprc == 0)
    }
}
