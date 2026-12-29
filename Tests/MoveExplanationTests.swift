import Foundation
import Testing
@testable import InvestorNews

struct MoveExplanationTests {
    private let now = day(2026, 11, 12, 13)
    private let slug = "tindvik"

    private func explain(_ change: Double?, announcements: [Announcement] = [], headlines: [Headline] = [], events: [MarketEvent] = [], stocks: [DanishStock]? = nil, index: Double? = nil) -> MoveExplanation {
        MoveExplanation.make(slug: slug, change: change, sector: "Energy", announcements: announcements, headlines: headlines, posts: [], events: events, stocks: stocks ?? [stock(slug, change: change, sector: "Energy")], indexChange: index, language: "da", now: now)
    }

    private func peers(_ changes: [(Double, Double)]) -> [DanishStock] {
        [stock(slug, change: 0, sector: "Energy", cap: 900)] + changes.enumerated().map { stock("peer\($0.offset)", change: $0.element.0, sector: "Energy", cap: $0.element.1) }
    }

    @Test func aRaisedOutlookBeatsTheReportItCameWith() {
        let items = [announcement("Interim report Q3 2026", at: day(2026, 11, 12, 8), category: "RESULTS"), announcement("Opjustering", at: day(2026, 11, 12, 8), category: "CHANGES_OF_GUIDANCE", direction: "POSITIVE")]
        #expect(explain(6, announcements: items).reason == .raised)
        #expect(explain(6, announcements: [items[0]]).reason == .results)
    }

    @Test func newsAfterYesterdaysCloseExplainsTodayAndOlderNewsIsTheDayBefore() {
        let evening = announcement("Interim report Q3 2026", at: day(2026, 11, 11, 17, 30), category: "RESULTS")
        let noon = announcement("Interim report Q3 2026", at: day(2026, 11, 11, 12), category: "RESULTS")
        let old = announcement("Interim report Q3 2026", at: day(2026, 11, 10, 12), category: "RESULTS")
        #expect(explain(4, announcements: [evening]).reason == .results)
        #expect(explain(4, announcements: [noon]).reason == .after(.results))
        #expect(explain(4, announcements: [old]).reason == .quiet)
    }

    @Test func routineNoticesNeverExplainAMove() {
        let items = [
            announcement("Share buyback", at: day(2026, 11, 12, 9), category: "ACQUISITION_OF_OWN_SHARES"),
            announcement("Managers' transactions", at: day(2026, 11, 12, 10), category: "MANAGEMENT_TRANSACTIONS"),
        ]
        #expect(explain(4, announcements: items).reason == .quiet)
        #expect(explain(4, announcements: items + [announcement("New chief executive", at: day(2026, 11, 12, 9))]).reason == .announcement)
    }

    @Test func aDividendExplainsAFallAndNeverARise() {
        let dividend = event("ANNUAL_DIVIDEND", slug: slug, dividend: 5)
        #expect(explain(-2, events: [dividend]).reason == .exDividend)
        #expect(explain(3.5, events: [dividend]).reason == .quiet)
        #expect(explain(-2, events: [event("ANNUAL_DIVIDEND", slug: "another")]).reason == nil)
    }

    @Test func aResultsDayIsNamedBeforeTheReportIsIn() {
        #expect(explain(1, events: [event("INTERIM_REPORT", slug: slug)]).reason == .resultsDay)
        #expect(explain(1, events: [event("GENERAL_MEETING", slug: slug)]).reason == nil)
    }

    @Test func onlyArticlesOnTheCompanyFromTheLastDayCount() {
        let articles = [
            headline("A", "Børsloggen", at: now.addingTimeInterval(-3600), companies: [slug]), headline("B", "Børsloggen", at: now.addingTimeInterval(-7200), companies: [slug]),
            headline("C", "Morgenkursen", at: now.addingTimeInterval(-25 * 3600), companies: [slug]), headline("D", "Morgenkursen", at: now, companies: ["another"]),
        ]
        let explanation = explain(2, headlines: articles)
        #expect(explanation.reason == .media(2))
        #expect(explanation.outlets == ["Børsloggen"])
    }

    @Test func theSectorIsWeightedByMarketValueAndLeavesTheShareItselfOut() {
        let explanation = explain(2, stocks: peers([(2, 300), (-2, 100)]))
        #expect(isClose(explanation.sectorChange, 1))
        #expect(explanation.reason == .sector)
        #expect(explain(3, stocks: peers([(2, 300)])).sectorChange == nil)
    }

    @Test func aSectorExplainsOnlyAMoveOfItsOwnSizeAndDirection() {
        let sector = peers([(2, 100), (2, 100)])
        #expect(explain(4.9, stocks: sector).reason == .sector)
        #expect(explain(5.1, stocks: sector).reason == .quiet)
        #expect(explain(-4, stocks: sector).reason == .quiet)
    }

    @Test func aSmallMoveWithoutNewsNeedsNoExplanation() {
        #expect(explain(2.9).reason == nil)
        #expect(explain(3).reason == .quiet)
        #expect(explain(-3).reason == .quiet)
        #expect(explain(nil).reason == nil)
    }

    @Test func aForeignShareIsNeverCalledQuiet() {
        let explanation = explain(8, stocks: [stock("another", change: 1)], index: 1)
        #expect(explanation.isForeign)
        #expect(explanation.reason == nil)
        #expect(explanation.indexChange == nil)
        #expect(!explanation.isNotable)
    }

    @Test func theContextComparesWithSectorAndIndex() {
        let sector = peers([(2, 100), (2, 100)])
        #expect(explain(-4, stocks: sector, index: 1).context(name: "Tindvik", locale: english)?.hasSuffix("The share moves against its sector and C25.") == true)
        #expect(explain(6, stocks: sector, index: 1).context(name: "Tindvik", locale: english)?.hasSuffix("The sector and C25 move the same way, but far less.") == true)
        #expect(explain(-4, stocks: sector, index: -1).context(name: "Tindvik", locale: english)?.contains("sector and C25") == false)
    }

    @Test func theDividendIsMeasuredAgainstThePriceBeforeIt() {
        let explanation = explain(-5, events: [event("ANNUAL_DIVIDEND", slug: slug, dividend: 5)], stocks: [stock(slug, change: -5, price: 95)])
        #expect(explanation.context(name: "Tindvik", locale: english).map(plain)?.contains("is 5.0% of the share price") == true)
    }
}
