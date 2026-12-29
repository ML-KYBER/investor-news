import XCTest

final class CompanyTour: Tour {
    func testPage() {
        page("company/Novo-Nordisk", settle: 10)
        shoot("company/page", "A company page")
        scroll(to: "Why is the stock moving?")
        shoot("company/why-it-moves", "Why the stock is moving")
        scroll(to: "Returns")
        shoot("company/returns", "Returns and key figures")
        scroll(to: "Results days")
        shoot("company/results-days", "How the share reacted to results, and the media")
    }

    func testChartTools() {
        page("company/Novo-Nordisk", settle: 9)
        tap("Chart tools", settle: 2)
        shoot("company/chart-tools", "The chart tools")
        tap("Chart tools", settle: 1)
    }

    func testAlerts() {
        page("company/Novo-Nordisk", settle: 9)
        tap("Price alerts")
        shoot("company/price-alerts", "Alerts on a price")
    }

    func testClient() {
        page("companies", settle: 7)
        tap(beginning: "Bang", settle: 10)
        shoot("company/client", "A company HCA covers")
        scroll(to: "Presentations")
        shoot("company/client-content", "Presentations and research on the page")
    }

    func testSample() {
        page("company/sample-tindvik", settle: 7)
        shoot("company/sample", "The invented company")
    }

    func testTools() {
        page("tools/Novo-Nordisk", settle: 6)
        shoot("company/tools", "Tools for one company")
    }

    func testShareholders() {
        page("tools/DSV", settle: 6)
        tap(beginning: "Shareholders", settle: 3)
        shoot("company/shareholders", "The largest shareholders")
    }

    func testDividends() {
        page("tools/DSV", settle: 6)
        tap(beginning: "Dividends", settle: 3)
        shoot("company/dividends", "Dividends year by year")
    }

    func testReturnCalculator() {
        page("company/Novo-Nordisk", settle: 8)
        tap("Tools", settle: 3)
        scroll()
        tap(beginning: "Return calculator", settle: 3)
        shoot("company/return-calculator", "If you had invested")
    }

    func testAgainstMarket() {
        page("company/Novo-Nordisk", settle: 8)
        tap("Tools", settle: 3)
        scroll()
        tap(beginning: "Compare with C25", settle: 5)
        shoot("company/against-the-market", "Against the market")
    }

    func testStatements() {
        page("statements/sample-tindvik")
        shoot("company/statements", "Financial statements of the invented company")
        tap("Quarters")
        shoot("company/statements-quarters", "The same by quarter")
    }

    func testValuation() {
        page("valuation", settle: 6)
        shoot("company/valuation", "A valuation of the invented company")
        scroll(to: "Projection")
        shoot("company/valuation-projection", "Five years ahead")
        scroll(to: "Sensitivity")
        shoot("company/valuation-sensitivity", "How much the assumptions matter")
    }

    func testEstimates() {
        page("estimates/sample-tindvik")
        shoot("company/estimates", "Your own estimates")
    }
}
