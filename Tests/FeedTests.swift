import Foundation
import SwiftUI
import Testing
@testable import InvestorNews

struct FeedTests {
    private let cutoff = day(2026, 11, 5)

    private func source(_ access: NewsAccess = .free) -> NewsSource {
        NewsSource(name: "Børsloggen", feed: nil, color: .black, topic: .economy, access: access)
    }

    private func read(_ xml: String, access: NewsAccess = .free) -> [Headline] {
        NewsFeedReader.headlines(in: Data(xml.utf8), source: source(access), topic: .economy, cutoff: cutoff)
    }

    private func item(_ title: String = "Overskrift", link: String = "https://borsloggen.example/a", date: String = "Thu, 12 Nov 2026 08:30:00 +0100", extra: String = "") -> String {
        "<item><title>\(title)</title><link>\(link)</link><pubDate>\(date)</pubDate>\(extra)</item>"
    }

    private func rss(_ items: String...) -> String {
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?><rss xmlns:media=\"m\" xmlns:acc=\"a\" xmlns:dc=\"d\" xmlns:content=\"c\"><channel><title>Børsloggen</title><link>https://borsloggen.example</link>\(items.joined())</channel></rss>"
    }

    @Test func aFeedIsReadIntoHeadlines() throws {
        let headlines = read(rss(item("<![CDATA[ Rente &  valuta:\n  ugens tal ]]>"), item("Nummer to", link: " https://borsloggen.example/b ")))
        #expect(headlines.map(\.title) == ["Rente & valuta: ugens tal", "Nummer to"])
        #expect(headlines.last?.url.absoluteString == "https://borsloggen.example/b")
        #expect(headlines.allSatisfy { $0.source == "Børsloggen" && $0.paywalled == false })
    }

    @Test("Every way of writing the date gives the same moment", arguments: [
        "Thu, 12 Nov 2026 08:30:00 +0100", "Thu, 12 Nov 2026 07:30:00 GMT", "2026-11-12T08:30:00+01:00", "2026-11-12T07:30:00Z", "2026-11-12T07:30:00.000Z",
    ])
    func dates(text: String) {
        #expect(read(rss(item(date: text))).first?.date == Date(timeIntervalSince1970: 1_794_468_600))
    }

    @Test func itemsWithoutATitleALinkOrAFreshDateAreLeftOut() {
        let headlines = read(rss(item(""), item(date: "in the morning"), item(date: "Mon, 02 Nov 2026 08:30:00 +0100"), "<item><title>No link</title><pubDate>Thu, 12 Nov 2026 08:30:00 +0100</pubDate></item>", item("Kept")))
        #expect(headlines.map(\.title) == ["Kept"])
    }

    @Test func theWidestPictureWinsAndSoundIsNoPicture() {
        let pictures = "<enclosure url=\"https://p.example/talk.mp3\" type=\"audio/mpeg\"/><media:content url=\"https://p.example/s.jpg\" width=\"200\"/><media:content url=\"https://p.example/l.jpg\" width=\"900\"/><media:thumbnail url=\"https://p.example/t.jpg\" width=\"90\"/>"
        #expect(read(rss(item(extra: pictures))).first?.imageURL?.lastPathComponent == "l.jpg")
        #expect(read(rss(item(extra: "<enclosure url=\"https://p.example/talk.mp3\" type=\"audio/mpeg\"/>"))).first?.imageURL == nil)
    }

    @Test func aNewsSitemapIsReadToo() {
        let xml = "<?xml version=\"1.0\"?><urlset xmlns:news=\"n\" xmlns:image=\"i\"><url><loc>https://borsloggen.example/tech/a</loc><news:news><news:publication_date>2026-11-12T08:30:00+01:00</news:publication_date><news:title>Fra kortet</news:title></news:news><image:image><image:loc>https://p.example/a.jpg</image:loc></image:image></url></urlset>"
        let headline = read(xml).first
        #expect(headline?.title == "Fra kortet")
        #expect(headline?.topic == .tech)
        #expect(headline?.imageURL?.lastPathComponent == "a.jpg")
    }

    @Test func aFeedWithBrokenTextIsSaved() {
        let broken = item("Første", extra: "<description>R&D <br> & more</description>")
        #expect(read(rss(broken, item("Anden"))).map(\.title) == ["Første", "Anden"])
    }

    @Test("A mixed outlet marks its paid articles", arguments: [
        ("<acc:access>Closed</acc:access>", true), ("<acc:access>open</acc:access>", false), ("<category>Premium</category>", true), ("<category>Premiumbiler</category>", false), ("<ekstra>true</ekstra>", true), ("", false),
    ])
    func paywall(extra: String, isPaid: Bool) {
        #expect(read(rss(item(extra: extra)), access: .mixed).first?.paywalled == isPaid)
        #expect(read(rss(item(extra: extra)), access: .free).first?.paywalled == false)
        #expect(read(rss(item(extra: extra)), access: .paid).first?.paywalled == true)
    }

    @Test func theAddressCanMarkAPaidArticle() {
        #expect(read(rss(item(link: "https://borsloggen.example/plus/a")), access: .mixed).first?.paywalled == true)
        #expect(read(rss(item(link: "https://borsloggen.example/surplus/a")), access: .mixed).first?.paywalled == false)
    }

    @Test func theSectionComesFromCategoriesAndAddress() {
        let url = URL(string: "https://borsloggen.example/erhverv/politik-og-bolig")!
        #expect(NewsTopic.of(categories: nil, url: url, fallback: .economy) == .business)
        #expect(NewsTopic.of(categories: "Shipping\nPolitik", url: url, fallback: .economy) == .shipping)
        #expect(NewsTopic.of(categories: "Vejret", url: URL(string: "https://borsloggen.example/politik")!, fallback: .world) == .world)
    }
}

struct NewsListTests {
    private let now = day(2026, 11, 12, 12)

    private func item(_ title: String, _ source: String, paid: Bool = false, story: Int, outlets: [String], score: Double = 1, image: Bool = false) -> NewsItem {
        var headline = headline(title, source, at: now, image: image, paywalled: paid)
        headline.story = story
        headline.outlets = outlets
        headline.score = score
        return .external(headline)
    }

    @Test func aStoryShowsOnceAndAFreeOutletTakesOverFromAPaidOne() {
        let items = [item("Paid version", "Børsloggen", paid: true, story: 1, outlets: ["Børsloggen", "Morgenkursen"]), item("Free version", "Morgenkursen", story: 1, outlets: ["Børsloggen", "Morgenkursen"])]
        #expect(NewsItem.visible(items, hiddenSources: "", hiddenTopics: "").map(\.title) == ["Paid version"])
        #expect(NewsItem.visible(items, hiddenSources: "", hiddenTopics: "", freeOnly: true).map(\.title) == ["Free version"])
    }

    @Test func aHiddenOutletNeverLeads() {
        Demo.register()
        let items = [item("A", "Børsloggen", story: 1, outlets: ["Børsloggen", "Morgenkursen"]), item("B", "Morgenkursen", story: 1, outlets: ["Børsloggen", "Morgenkursen"])]
        let visible = NewsItem.visible(items, hiddenSources: NewsSource.storing(hidden: ["Børsloggen"]), hiddenTopics: "")
        #expect(visible.map(\.title) == ["B"])
        #expect(visible.first?.outlets == ["Morgenkursen"])
    }

    @Test func theTopStoriesOpenWithAPicture() {
        let items = [item("Plain", "Børsloggen", story: 1, outlets: [], score: 3), item("Pictured", "Morgenkursen", story: 2, outlets: [], score: 2, image: true), item("Old", "Morgenkursen", story: 3, outlets: [], score: 0)]
        #expect(NewsItem.topStories(items, count: 2).map(\.title) == ["Pictured", "Plain"])
        #expect(NewsItem.topStories(items, count: 5).map(\.title) == ["Pictured", "Plain"])
    }
}
