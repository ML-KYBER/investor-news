import Foundation
import Testing
@testable import InvestorNews

struct ValuationTests {
    private var steady: ValuationInputs {
        ValuationInputs(revenue: 1000, growth: 0, margin: 10, tax: 20, reinvestment: 25, wacc: 10, terminalGrowth: 0, netDebt: 100, shares: 10, price: 40)
    }

    @Test func aSteadyCompanyIsWorthItsCashDividedByTheRate() {
        let result = steady.result()
        #expect(result.years.allSatisfy { isClose($0.freeCashFlow, 60) })
        #expect(isClose(result.enterpriseValue, 600))
        #expect(isClose(result.equityValue, 500))
        #expect(isClose(result.perShare, 50))
        #expect(isClose(result.upside, 25))
    }

    @Test func oneGrowthRateForEverGivesTheGrowthFormula() {
        var inputs = steady
        inputs.growth = 2
        inputs.terminalGrowth = 2
        inputs.wacc = 8
        #expect(isClose(inputs.result().enterpriseValue, 60 * 1.02 / 0.06, within: 0.0001))
    }

    @Test func thePriceCanBeReadBackAsGrowth() throws {
        var inputs = steady
        inputs.growth = 7
        inputs.price = try #require(inputs.result().perShare)
        #expect(isClose(inputs.impliedGrowth(), 7, within: 0.0001))
        inputs.price = 1_000_000
        #expect(inputs.impliedGrowth() == nil)
    }

    @Test func theModelSurvivesInputsAtTheEdge() throws {
        var inputs = steady
        inputs.wacc = 3
        inputs.terminalGrowth = 5
        #expect(try #require(inputs.result().perShare).isFinite)
        inputs.shares = 0
        #expect(inputs.result().perShare == nil)
        #expect(inputs.result().upside == nil)
        #expect(inputs.impliedGrowth() == nil)
    }

    @Test func theTableFallsWithTheRateAndRisesWithGrowth() {
        let table = steady.sensitivity(waccs: [7, 8, 9], growths: [1, 2, 3]).map { $0.compactMap { $0 } }
        for row in table {
            #expect(row.count == 3 && row == row.sorted())
        }
        for column in 0..<3 {
            #expect(table[0][column] > table[1][column] && table[1][column] > table[2][column])
        }
    }

    @Test func theStartingPointComesFromTheFigures() throws {
        Demo.register()
        let statements = try #require(SampleCompany.statements(SampleCompany.slug))
        let inputs = ValuationInputs.defaults(statements: statements, price: 142, shares: 24_000_000)
        #expect(isClose(inputs.revenue, 1_992_000_000, within: 1))
        #expect(inputs.growth == 14.5)
        #expect(inputs.margin == 10.5)
        #expect(isClose(inputs.netDebt, 210_000_000, within: 1))
        #expect(!inputs.usesEstimates)
        let own = OwnEstimate(year: 2026, revenue: 2191.2, ebit: 219.12, eps: nil, updatedAt: .now)
        let estimated = ValuationInputs.defaults(statements: statements, price: 142, shares: 24_000_000, estimates: [own])
        #expect(estimated.growth == 10)
        #expect(estimated.margin == 10)
        #expect(estimated.usesEstimates)
    }

    @Test func peersAreMeasuredByTheirMedianAndWithoutLosses() throws {
        #expect(PeerMultiples.median([30, 10, -5, 20, .infinity]) == 20)
        #expect(PeerMultiples.median([10, 20]) == 15)
        #expect(PeerMultiples.median([-1]) == nil)
        let stocks = [stock("own", sector: "Energy", price: 100, eps: 1), stock("a", sector: "Energy", price: 100, eps: 10), stock("a", sector: "Energy", price: 100, eps: 1), stock("b", sector: "Energy", price: 100, eps: 5), stock("c", sector: "Health", price: 100, eps: 1)]
        let peers = try #require(PeerMultiples.build(stocks: stocks, sector: "Energy", excluding: "own"))
        #expect(peers.count == 2)
        #expect(peers.priceToEarnings == 15)
        #expect(PeerMultiples.build(stocks: stocks, sector: "Health", excluding: nil) == nil)
    }
}

struct StatementTests {
    private func row(_ year: Int, _ quarter: Int? = nil, revenue: Double?, ebit: Double? = nil, eps: Double? = nil) -> FinancialYear {
        FinancialYear(year: year, quarter: quarter, currency: "DKK", revenue: revenue, ebitda: nil, ebitReported: ebit, ebitPercent: nil, ptp: nil, netIncome: nil, epsReported: eps, dividend: nil, dividendYield: nil, pe: nil, evEbit: nil, evEbitda: nil, evSales: nil, pb: nil, roe: nil, roi: nil, equityRatio: nil, gearingRatio: nil, marketCap: nil, enterpriseValue: nil, sharesTotal: nil, sharePrice: nil)
    }

    @Test func aQuarterIsComparedWithTheSameQuarterTheYearBefore() {
        let statements = Statements.build([row(2026, 1, revenue: 120), row(2025, 4, revenue: 200), row(2025, 1, revenue: 100)])
        #expect(statements.quarters.map(\.label) == ["Q1 25", "Q4 25", "Q1 26"])
        #expect(isClose(statements.quarters.last?.revenueGrowth, 20))
        #expect(statements.quarters[1].revenueGrowth == nil)
    }

    @Test func aMissingYearAndALossGiveNoGrowth() {
        let statements = Statements.build([row(2022, revenue: 100, ebit: -5), row(2023, revenue: 110, ebit: 10), row(2025, revenue: 130, ebit: 12)])
        #expect(isClose(statements.years[1].revenueGrowth, 10))
        #expect(statements.years[1].ebitGrowth == nil)
        #expect(statements.years[2].revenueGrowth == nil)
    }

    @Test func theLastTwelveMonthsNeedFourQuarters() {
        let quarters = (1...4).map { row(2025, $0, revenue: 100, ebit: 10) }
        #expect(isClose(Statements.build(quarters).trailing?.figures.revenue, 400))
        #expect(isClose(Statements.build(quarters).trailing?.ebitMargin, 0.1))
        #expect(Statements.build(Array(quarters.dropLast())).trailing == nil)
        #expect(Statements.build(quarters.dropLast() + [row(2025, 4, revenue: nil)]).trailing?.figures.revenue == nil)
    }

    @Test("A surprise is measured from the estimate, also below zero", arguments: [(100.0, 110.0, 10.0), (100, 90, -10), (-50, -40, 20), (-50, -60, -20), (-50, 10, 120)])
    func surprise(estimate: Double, actual: Double, expected: Double) {
        #expect(isClose(EstimateScore(year: 2025, metric: .eps, estimate: estimate, actual: actual).surprise, expected))
    }

    @Test func estimatesAreInMillionsAndResultsAreNot() {
        let years = Statements.build([row(2025, revenue: 1_764_000_000, ebit: 154_000_000, eps: 4.5)]).years
        let scores = EstimateScore.scores(estimates: [OwnEstimate(year: 2025, revenue: 1764, ebit: 140, eps: nil, updatedAt: .now), OwnEstimate(year: 2026, revenue: 2000, ebit: nil, eps: nil, updatedAt: .now)], years: years)
        #expect(scores.map(\.metric) == [.revenue, .ebit])
        #expect(isClose(scores.first?.surprise, 0))
        #expect(isClose(scores.last?.surprise, 10))
    }
}
