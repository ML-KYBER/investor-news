import XCTest

final class MarketTour: Tour {
    func testFront() {
        tab("markets", settle: 8)
        shoot("market/pulse", "The market right now")
        scroll(to: "Companies today")
        shoot("market/board", "Companies as a board")
        scroll(to: "Today's movers")
        shoot("market/movers", "Winners and losers")
        scroll(to: "Media barometer")
        shoot("market/barometer-shelf", "Who the media write about")
        scroll(to: "Sectors today")
        shoot("market/sectors", "Sectors today")
        scroll(to: "FX, rates and commodities")
        shoot("market/quotes", "Currencies, rates and commodities")
    }

    func testStockholm() {
        tab("markets", settle: 8)
        tap("Stockholm", settle: 4)
        shoot("market/stockholm", "The same view for Stockholm")
    }

    func testIndex() {
        tool("Markets", "market/indexes", "Indexes in the Nordics and abroad")
    }

    func testCompanies() {
        page("companies", settle: 7)
        tap("C25")
        shoot("market/companies", "All companies in the C25")
    }

    func testBarometer() {
        page("barometer", settle: 9)
        shoot("market/barometer", "Coverage against the share price")
        scroll(to: "Last 7 days")
        shoot("market/barometer-week", "The last seven days")
    }

    func testSeason() {
        page("season", settle: 8)
        shoot("market/season", "The results season")
    }

    func testCompare() {
        page("compare", settle: 8)
        shoot("market/compare", "Stocks against each other")
        scroll(to: "Key figures")
        shoot("market/compare-figures", "Key figures side by side")
    }

    func testTools() {
        page("marketTools")
        shoot("market/tools", "The tools")
    }

    func testScreener() {
        tool("Screener", "market/screener", "The screener")
    }

    func testAnnouncements() {
        tool("Company announcements", "market/announcements", "Company announcements by kind")
    }

    func testCalendar() {
        tool("Stock calendar", "market/calendar", "What the companies have ahead")
    }

    func testDividends() {
        tool("Dividend calendar", "market/dividends", "The dividend calendar")
    }

    func testRates() {
        tool("FX and rates", "market/rates", "Currencies and interest rates")
    }

    func testMacro() {
        tool("Macro calendar", "market/macro", "Key figures from the authorities")
    }

    func testLive() {
        page("live", settle: 7)
        scroll(to: "Podcasts")
        shoot("market/podcasts", "Sample podcasts and channels")
    }

    func testChannel() {
        page("channel/1", settle: 7)
        shoot("market/channel", "A sample channel playing a silent clip")
    }

    func testShow() {
        page("program/sample", settle: 6)
        shoot("market/show", "A sample show")
    }

    func testPodcast() {
        page("program/abningsklokken", settle: 6)
        shoot("market/podcast", "A sample podcast")
    }

    private func tool(_ name: String, _ file: String, _ title: String) {
        tab("markets", settle: 5)
        tap("Tools", settle: 2)
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        for _ in 0..<3 where !tile.isHittable {
            drag(0.5)
        }
        tile.tap()
        pause(4)
        waitForContent()
        shoot(file, title)
    }
}
