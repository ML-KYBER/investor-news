import XCTest

final class RadarTour: Tour {
    func testFront() {
        tab("radar", settle: 12)
        shoot("radar/briefing-card", "The briefing opens Radar")
        scroll()
        shoot("radar/your-stocks", "Your stocks and what they are worth")
        scroll(to: "Since last time")
        shoot("radar/since-last-time", "What is new since last time")
    }

    func testBriefing() {
        page("briefing", settle: 20)
        shoot("radar/briefing", "The morning briefing")
        scroll(to: "The media")
        shoot("radar/briefing-media", "The media in the briefing")
        scroll(2)
        shoot("radar/briefing-market", "The market in the briefing")
        scroll(2)
        shoot("radar/briefing-end", "What comes next")
    }

    func testPeriods() {
        tab("radar", settle: 10)
        tap("Week", settle: 5)
        waitForWriting()
        shoot("radar/week", "The past week")
        tap("Month", settle: 5)
        waitForWriting()
        shoot("radar/month", "The past month")
        tap("Year", settle: 5)
        waitForWriting()
        shoot("radar/year", "The past year")
    }

    func testInbox() {
        page("inbox", settle: 9)
        shoot("radar/inbox", "New since last time, per company")
    }

    func testUpcoming() {
        page("inbox/end", settle: 16)
        shoot("radar/upcoming", "The next dates for your stocks")
    }

    func testLedger() {
        page("ledger", settle: 9)
        shoot("radar/ledger", "Everything Radar has noted")
    }

    func testAsk() {
        page("company/Novo-Nordisk", settle: 9)
        tap("Ask Radar")
        shoot("radar/ask", "Ask Radar about a company")
        tap("What is new about Novo Nordisk?", settle: 20)
        waitForAnswer()
        shoot("radar/ask-answer", "An answer with its sources")
    }

    func testAdd() {
        tab("radar", settle: 8)
        tap("Add companies", settle: 3)
        shoot("radar/add", "Follow more companies")
    }

    private func waitForWriting() {
        let progress = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Apple Intelligence is writing")).firstMatch
        _ = progress.waitForNonExistence(timeout: 90)
        pause(1)
    }

    private func waitForAnswer() {
        let sources = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "sources")).firstMatch
        _ = sources.waitForExistence(timeout: 40)
        pause(1)
    }
}
