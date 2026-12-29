import Foundation
import Testing
@testable import InvestorNews

struct MediaBarometerTests {
    private let now = day(2026, 11, 12, 12)

    private func articles(_ count: Int, hoursAgo: Double, about slugs: [String] = ["tindvik"], source: String = "Børsloggen") -> [Headline] {
        (0..<count).map { headline("\($0)", source, at: now.addingTimeInterval(-hoursAgo * 3600), companies: slugs) }
    }

    @Test func coverageIsUnusualAtThreeTimesTheAverage() {
        func isUnusual(today: Int, before: Int) -> Bool {
            MediaBarometer.buzz(articles(today, hoursAgo: 2) + articles(before, hoursAgo: 50), now: now).first?.isUnusual == true
        }
        #expect(isUnusual(today: 3, before: 0))
        #expect(!isUnusual(today: 2, before: 0))
        #expect(isUnusual(today: 6, before: 12))
        #expect(!isUnusual(today: 5, before: 12))
    }

    @Test func onlyTheLastSevenDaysCount() throws {
        let buzz = try #require(MediaBarometer.buzz(articles(2, hoursAgo: 23) + articles(3, hoursAgo: 25) + articles(4, hoursAgo: 169), now: now).first)
        #expect(buzz.recent.count == 2)
        #expect(buzz.week.count == 5)
        #expect(buzz.average == 0.5)
    }

    @Test func anArticleOnTwoCompaniesCountsForBothAndTheBusiestComesFirst() {
        let buzz = MediaBarometer.buzz(articles(1, hoursAgo: 1, about: ["a", "b"]) + articles(1, hoursAgo: 1, about: ["b"], source: "Morgenkursen"), now: now)
        #expect(buzz.map(\.slug) == ["b", "a"])
        #expect(buzz.first?.outlets == 2)
    }

    @Test func theMostTradedShareClassStandsForTheCompany() {
        let stocks = MediaBarometer.stocks([stock("maersk", turnover: 10, price: 1), stock("maersk", turnover: 90, price: 2), stock("maersk", turnover: 50, price: 3)])
        #expect(stocks["maersk"]?.priceData?.lastPrice == 2)
    }
}

struct ThemeTests {
    private let start = day(2026, 11, 11, 12)
    private let date = day(2026, 11, 12, 9)

    private func themes(_ title: String, topic: NewsTopic = .economy) -> Set<Theme> {
        Set(Themes.count([headline(title, at: date, topic: topic)], since: start).map(\.theme))
    }

    @Test("A headline finds its theme", arguments: [
        ("ECB holder renten i ro", Theme.rates), ("Elprisen falder i weekenden", .energy), ("Boligpriserne stiger i Aarhus", .property), ("Q3 var bedre end ventet", .earnings), ("Fragtraterne på vej op", .shipping),
    ])
    func finds(title: String, theme: Theme) {
        #expect(themes(title).contains(theme))
    }

    @Test("Short words have to stand alone", arguments: ["Buddet kom sent", "Elevatorfabrik åbner i Kolding", "Gasteparlamentet samles", "Ainu er et sprog i Japan", "Chipsfabrik udvider"])
    func ignores(title: String) {
        #expect(themes(title).isEmpty)
    }

    @Test func aStoryCountsOnceAndTheWidestCoverageLeads() {
        var first = headline("Renten stiger", "Børsloggen", at: date)
        var second = headline("Renten op igen", "Morgenkursen", at: date)
        first.story = 1
        second.story = 1
        second.outlets = ["Børsloggen", "Morgenkursen"]
        let counts = Themes.count([first, second], since: start)
        #expect(counts.map(\.count) == [1])
        #expect(counts.first?.headlines.first?.title == "Renten op igen")
    }

    @Test func generalNewsCountsOnlyWhenItIsAboutShares() {
        #expect(themes("Boligmarkedet i tal", topic: .denmark).isEmpty)
        var item = headline("Boligmarkedet i tal", at: date, topic: .denmark)
        item.isStock = true
        #expect(Themes.count([item], since: start).map(\.theme) == [.property])
        #expect(Themes.count([headline("Renten stiger", at: start)], since: start).isEmpty)
    }

    @Test func knownLimitFedIsAlsoADanishWord() {
        withKnownIssue {
            #expect(themes("Fed stemning på havnen").isEmpty)
        }
    }
}
