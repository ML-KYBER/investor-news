import XCTest

final class NewsTour: Tour {
    func testFront() {
        tab("news", settle: 8)
        shoot("news/top-stories", "Top stories with the outlets that share each story")
        scroll(to: "Latest")
        shoot("news/latest", "The latest headlines as a timeline")
        scroll(2)
        shoot("news/themes", "Shelves by theme")
        scroll(to: "Sources")
        shoot("news/outlets", "Every outlet has its own page")
    }

    func testStocks() {
        tab("news", settle: 8)
        tap("Stocks", settle: 3)
        shoot("news/stock-news", "Only the stories about listed companies")
        tap("News")
    }

    func testPlay() {
        tab("news", settle: 8)
        tap("Play news", settle: 4)
        shoot("news/play", "The top stories one at a time")
    }

    func testStory() {
        page("coverage", settle: 8)
        shoot("news/coverage", "One story, six outlets")
    }

    func testArticle() {
        page("article/move", settle: 8)
        shoot("news/article-from-figures", "A sample article built from a real share price")
    }

    func testIllustrated() {
        page("article/story/grid", settle: 8)
        shoot("news/article", "A sample article about a general subject")
    }

    func testFilter() {
        page("filter", settle: 8)
        shoot("news/filter", "Filter by category")
    }

    func testSources() {
        page("sources", settle: 8)
        shoot("news/sources", "Choose outlets and country")
    }

    func testReading() {
        page("article/story/grid", settle: 8)
        app.navigationBars.buttons.element(boundBy: app.navigationBars.buttons.count - 1).tap()
        pause(1)
        page("article/story/buyback", settle: 8)
        app.navigationBars.buttons.element(boundBy: app.navigationBars.buttons.count - 1).tap()
        pause(1)
        page("reading")
        shoot("news/reading-list", "Saved articles on the reading list")
    }

    func testSearch() {
        page("search/novo", settle: 8)
        shoot("news/search", "One search across companies, news and transcripts")
    }
}
