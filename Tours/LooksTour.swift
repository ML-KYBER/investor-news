import XCTest

final class DarkTour: Tour {
    func testTabs() {
        tab("news", look: .dark, settle: 8)
        shoot("news/top-stories", "Top stories in dark mode")
        tab("hca", look: .dark, settle: 8)
        shoot("hca/presentations", "HCA in dark mode")
        tab("markets", look: .dark, settle: 8)
        shoot("market/pulse", "The market in dark mode")
        scroll(to: "Companies today")
        shoot("market/board", "The board in dark mode")
        tab("radar", look: .dark, settle: 12)
        shoot("radar/briefing-card", "Radar in dark mode")
    }

    func testPages() {
        page("company/Novo-Nordisk", look: .dark, settle: 10)
        shoot("company/page", "A company page in dark mode")
        page("barometer", look: .dark, settle: 9)
        shoot("market/barometer", "The media barometer in dark mode")
        page("valuation", look: .dark, settle: 6)
        shoot("company/valuation", "The valuation in dark mode")
        page("statistics", look: .dark)
        shoot("hca/statistics", "Statistics in dark mode")
        page("compare", look: .dark, settle: 8)
        shoot("market/compare", "Comparison in dark mode")
        open(["-settings"], look: .dark, settle: 5)
        shoot("settings/settings", "Settings in dark mode")
        page("inbox", look: .dark, settle: 9)
        shoot("radar/inbox", "New since last time in dark mode")
    }
}

final class DanishTour: Tour {
    func testTabs() {
        tab("news", look: .danish, settle: 8)
        shoot("news/top-stories", "Top stories in Danish")
        tab("hca", look: .danish, settle: 8)
        shoot("hca/presentations", "HCA in Danish")
        tab("markets", look: .danish, settle: 8)
        shoot("market/pulse", "The market in Danish")
        tab("radar", look: .danish, settle: 14)
        shoot("radar/briefing-card", "Radar in Danish")
    }

    func testPages() {
        page("company/Novo-Nordisk", look: .danish, settle: 10)
        shoot("company/page", "A company page in Danish")
        page("briefing", look: .danish, settle: 20)
        shoot("radar/briefing", "The briefing in Danish")
        page("event/sample-upcoming", look: .danish)
        shoot("hca/event-upcoming", "An event in Danish")
        open(["-settings"], look: .danish, settle: 5)
        shoot("settings/settings", "Settings in Danish")
    }
}

final class LargeTextTour: Tour {
    func testScreens() {
        tab("news", look: .large, settle: 8)
        shoot("news/top-stories", "Top stories with large text")
        page("inbox", look: .large, settle: 9)
        shoot("radar/inbox", "New since last time with large text")
        tab("markets", look: .large, settle: 8)
        shoot("market/pulse", "The market with large text")
        page("event/sample-upcoming", look: .large)
        shoot("hca/event-upcoming", "An event with large text")
    }
}
