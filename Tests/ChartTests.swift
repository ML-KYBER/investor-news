import CoreGraphics
import Foundation
import Testing
@testable import InvestorNews

struct ChartTests {
    private func series(_ values: [Double], every hours: Double = 24) -> ChartSeries {
        ChartSeries(dates: values.indices.map { day(2026, 1, 5).addingTimeInterval(Double($0) * hours * 3600) }, values: values)
    }

    private func tradingDays(_ count: Int) -> [Date] {
        var date = day(2026, 1, 5)
        var dates: [Date] = []
        while dates.count < count {
            if !Calendar.current.isDateInWeekend(date) {
                dates.append(date)
            }
            date = Calendar.current.date(byAdding: .day, value: 1, to: date)!
        }
        return dates
    }

    @Test func theMovingAverageStartsWhenItsPeriodIsFull() {
        #expect(series([1, 2, 3, 4, 10]).sma(3) == [nil, nil, 2, 3, 17.0 / 3])
        #expect(series([1, 2]).sma(3) == [nil, nil])
    }

    @Test func theStrengthIndexMatchesThePublishedExample() {
        let closes = [
            44.3389, 44.0902, 44.1497, 43.6124, 44.3278, 44.8264, 45.0955, 45.4245, 45.8433, 46.0826, 45.8931, 46.0328, 45.6140, 46.2820, 46.2820, 46.0028, 46.0328,
            46.4116, 46.2222, 45.6439, 46.2122, 46.2521, 45.7137, 46.4515, 45.7835, 45.3548, 44.0288, 44.1783, 44.2181, 44.5672, 43.4205, 42.6628, 43.1314,
        ]
        let result = series(closes).rsi()
        #expect(result.prefix(14).allSatisfy { $0 == nil })
        #expect(isClose(result[14], 70.53, within: 0.01))
        #expect(isClose(result[15], 66.32, within: 0.01))
        #expect(isClose(result[32], 37.77, within: 0.05))
    }

    @Test func theStrengthIndexHasItsEndsAndItsMiddle() {
        #expect(series((0..<20).map(Double.init)).rsi().last == 100)
        #expect(series((0..<20).map { 100 - Double($0) }).rsi().last == 0)
        #expect(series(Array(repeating: 50, count: 20)).rsi().last == 50)
    }

    @Test func aSteadyClimbHasAConstantMomentum() throws {
        let macd = series((0..<400).map(Double.init)).macd()
        #expect(isClose(try #require(macd.line.last), 7, within: 0.0001))
        #expect(isClose(try #require(macd.histogram.last), 0, within: 0.0001))
        #expect(macd.line.firstIndex { $0 != nil } == 25)
        #expect(macd.signal.firstIndex { $0 != nil } == 33)
        #expect(series((0..<34).map(Double.init)).macd().line.allSatisfy { $0 == nil })
    }

    @Test func theDrawdownIsTheDeepestFallFromAPeak() {
        #expect(isClose(series([100, 120, 90, 130, 65, 200]).maxDrawdown, -50))
        #expect(series([1, 2, 3]).maxDrawdown == 0)
    }

    @Test func aYearOfTradingDaysIsNotAYearOfCalendarDays() throws {
        let dates = tradingDays(261)
        let values = dates.indices.map { $0.isMultiple(of: 2) ? 100 : 101.0 }
        let daily = log(1.01) * sqrt(261.0 / 260)
        let volatility = try #require(ChartSeries(dates: dates, values: values).volatility)
        #expect(isClose(volatility, daily * sqrt(261) * 100, within: 0.2))
        #expect(series(values, every: 1).volatility == nil)
    }

    @Test func theMeasureReadsTheSameFromBothEnds() {
        let chart = series([100, 110, 99])
        #expect(isClose(chart.change(from: 2, to: 0)?.percent, -1))
        #expect(isClose(chart.change(from: 0, to: 2)?.amount, -1))
        #expect(chart.change(from: 0, to: 3) == nil)
        #expect(chart.nearest(to: day(2026, 1, 6, 13)) == 2)
    }

    @Test func theMapFillsItsFrameInProportion() {
        let weights = [60.0, 25, 10, 4, 1]
        let rect = CGRect(x: 10, y: 20, width: 300, height: 200)
        let frames = Treemap.frames(for: weights, in: rect)
        #expect(frames.count == weights.count)
        for (frame, weight) in zip(frames, weights) {
            #expect(isClose(frame.width * frame.height, 60_000 * weight / 100, within: 0.01))
            #expect(rect.insetBy(dx: -0.01, dy: -0.01).contains(frame))
        }
        for (index, frame) in frames.enumerated() {
            #expect(frames.dropFirst(index + 1).allSatisfy { other in
                let shared = frame.intersection(other)
                return shared.isNull || shared.width * shared.height < 0.01
            })
        }
        #expect(Treemap.frames(for: [0, 0], in: rect).allSatisfy { $0.size == .zero })
    }
}

struct PortfolioTests {
    private let start = day(2026, 1, 1)
    private let moves = (0..<30).map { [0.01, -0.02, 0.015, 0.003, -0.007][$0 % 5] }

    private func prices(_ moves: [Double]) -> [PricePoint] {
        var price = 100.0
        var points = [PricePoint(price: price, date: day(2026, 1, 5))]
        for (index, move) in moves.enumerated() {
            price *= 1 + move
            points.append(PricePoint(price: price, date: day(2026, 1, 6 + index)))
        }
        return points
    }

    @Test func aPortfolioThatMovesTwiceAsMuchHasABetaOfTwo() {
        #expect(isClose(PortfolioMath.beta(moves.map { $0 * 2 }, market: moves), 2))
        #expect(isClose(PortfolioMath.correlation(moves, moves.map { -$0 }), -1))
        #expect(PortfolioMath.beta(Array(moves.prefix(19)), market: Array(moves.prefix(19))) == nil)
        #expect(PortfolioMath.beta(moves, market: Array(repeating: 0, count: 30)) == nil)
    }

    @Test func theDrawdownKnowsItsDates() {
        let curve = [100.0, 120, 90, 130, 65, 70].enumerated().map { PricePoint(price: $0.element, date: day(2026, 1, 5 + $0.offset)) }
        let drawdown = PortfolioMath.drawdown(curve)
        #expect(isClose(drawdown?.percent, -50))
        #expect(drawdown?.from == day(2026, 1, 8))
        #expect(drawdown?.to == day(2026, 1, 9))
    }

    @Test func theReportWeighsTheHoldingsAndLeavesOutShortHistories() throws {
        let report = try #require(PortfolioMath.report(
            values: [("a", "A", 600), ("b", "B", 300), ("c", "C", 80), ("d", "D", 20)],
            histories: ["a": prices(moves), "b": prices(moves.map { $0 * 2 }), "c": prices(Array(moves.prefix(5)))],
            market: prices(moves),
            since: start
        ))
        #expect(isClose(report.largest.value, 60))
        #expect(isClose(report.topThreeShare, 98))
        #expect(report.excluded == 2)
        #expect(report.days == 30)
        #expect(isClose(report.beta, 4.0 / 3, within: 0.0001))
        #expect(report.volatilities.map(\.slug) == ["b", "a"])
        #expect(PortfolioMath.report(values: [("a", "A", 0)], histories: [:], market: [], since: start) == nil)
    }
}
