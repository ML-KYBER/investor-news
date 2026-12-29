import Foundation
import Testing
@testable import InvestorNews

struct ResultsTextTests {
    private let html = """
        <p>Tindvik Energi publishes its interim report for the third quarter of 2026 today.</p>
        <p>Revenue grew 18% to DKK 528 million and the EBITDA margin was 16.3% in the quarter.</p>
        <p>Outlook for the financial year 2026:</p>
        <ul><li>Revenue of DKK 2,020 to 2,080 million</li><li>EBITDA margin of 15.5 to 16.5%</li></ul>
        <p>The company has 640 employees in four countries, and the head office is in Esbjerg, close to the harbour.</p>
        """

    @Test func theOutlookIsPickedOutOfTheAnnouncement() throws {
        let text = try #require(EarningsWriter.guidanceText(from: html))
        #expect(text.contains("DKK 2,020 to 2,080 million"))
        #expect(text.contains("15.5 to 16.5%"))
        #expect(!text.contains("528"))
        #expect(EarningsWriter.guidanceText(from: "<p>The board has met in Esbjerg and approved the minutes of the last meeting.</p>") == nil)
    }

    @Test func onlyForwardLookingSentencesCarryGuidance() {
        let sentences = EarningsWriter.forwardSentences(in: "Revenue was DKK 1,503 million in nine months. We expect revenue of DKK 2,050 million in 2026. The margin was 15%.")
        #expect(sentences.count == 1)
        #expect(sentences.first?.contains("2,050") == true)
    }

    @Test func guidanceMustStandInAForwardLookingSentence() {
        let text = "Outlook for 2026:\nRevenue of DKK 2,020 to 2,080 million\nEBITDA margin of 15.5 to 16.5%\n" + String(repeating: "Service grew in the quarter as more turbines came under contract. ", count: 4) + "\nRevenue was DKK 528 million."
        let lines = EarningsWriter.guidanceLines([
            ("Revenue", "DKK 2,020 to 2,080 million", "raised"),
            ("revenue", "DKK 2,020 million", "raised"),
            ("Quarterly revenue", "DKK 528 million", "new"),
            ("EBITDA margin", "5.5 to 6.5%", "kept"),
            ("Margin", "15.5 to 16.5%", "surprising"),
            ("Headcount", "unchanged", "kept"),
        ], text: text)
        #expect(lines.map(\.metric) == ["Revenue", "Margin"])
        #expect(lines.map(\.status) == ["raised", "new"])
    }

    @Test func aFigureThatIsNotInTheTextIsDropped() {
        let text = "Revenue grew 18% to DKK 528 million. EBIT was DKK 60 million."
        let figures = EarningsWriter.figures([
            ("Revenue", "DKK 528 million", "8%"), ("Net profit", "DKK 44 million", ""), ("EBIT", "**DKK 60 million**", "18%"), ("ebit", "DKK 60 million", ""),
        ], text: text)
        #expect(figures.map(\.metric) == ["Revenue", "EBIT"])
        #expect(figures.first?.change == nil)
        #expect(figures.last?.figure == "DKK 60 million")
        #expect(figures.last?.change == "18%")
    }

    @Test("The quarter is read from the title", arguments: [
        ("Interim report Q3 2026", "Q3 2026"), ("Delårsrapport for 3. kvartal 2026", "Q3 2026"), ("2026-Q1 trading update", "Q1 2026"), ("Q1-Q3 2026", "Q3 2026"), ("1.-3. kvartal 2026", "Q3 2026"),
    ])
    func quarter(title: String, expected: String) {
        #expect(EarningsReport.period(in: title) == expected)
    }

    @Test("A title without a quarter gives none", arguments: ["Årsrapport 2025", "Interim report H1 2026", "Finanskalender 2027"])
    func noQuarter(title: String) {
        #expect(EarningsReport.period(in: title) == nil)
    }

    @Test func theCardShowsAWeekBeforeAndFourDaysAfter() {
        let now = day(2026, 11, 12, 13)
        var report = EarningsReport(slug: "tindvik", name: "Tindvik")
        #expect(report.phase(now: now) == nil)
        report.nextDate = day(2026, 11, 20)
        #expect(report.phase(now: now) == nil)
        report.nextDate = day(2026, 11, 18)
        #expect(report.phase(now: now) == .preview)
        report.results = announcement("Interim report Q3 2026", at: day(2026, 11, 9, 8))
        #expect(report.phase(now: now) == .scorecard)
        report.results = announcement("Interim report Q3 2026", at: day(2026, 11, 8, 8))
        #expect(report.phase(now: now) == .preview)
    }

    @Test func theReactionIsMeasuredOnTheDayTheMarketCouldAnswer() {
        let history = [(day(2026, 11, 11), 100.0), (day(2026, 11, 12), 110), (day(2026, 11, 13), 99), (day(2026, 11, 16), 108.9)].map { PricePoint(price: $0.1, date: $0.0) }
        #expect(isClose(ResultReaction.following(day(2026, 11, 12, 8), history: history)?.percent, 10))
        #expect(isClose(ResultReaction.following(day(2026, 11, 12, 17, 30), history: history)?.percent, -10))
        #expect(isClose(ResultReaction.following(day(2026, 11, 13, 18), history: history)?.percent, 10))
        #expect(ResultReaction.following(day(2026, 11, 11, 8), history: history) == nil)
        #expect(ResultReaction.following(day(2026, 11, 16, 18), history: history) == nil)
        #expect(ResultReaction.following(day(2026, 10, 1, 8), history: history) == nil)
    }
}
