import Foundation

nonisolated struct ChartSeries {
    struct Measure {
        let percent: Double
        let amount: Double
        let interval: TimeInterval
    }

    struct MACD {
        let line: [Double?]
        let signal: [Double?]
        let histogram: [Double?]
    }

    let dates: [Date]
    let values: [Double]

    var count: Int { values.count }

    var medianSpacing: TimeInterval {
        guard dates.count > 1 else { return 0 }
        let gaps = zip(dates.dropFirst(), dates).map { $0.timeIntervalSince($1) }.sorted()
        return gaps[gaps.count / 2]
    }

    var isDaily: Bool { medianSpacing >= 12 * 3600 }

    var high: (index: Int, value: Double)? {
        values.indices.max { values[$0] < values[$1] }.map { ($0, values[$0]) }
    }

    var low: (index: Int, value: Double)? {
        values.indices.min { values[$0] < values[$1] }.map { ($0, values[$0]) }
    }

    var average: Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    var periodReturn: Double? {
        guard let first = values.first, let last = values.last, first > 0 else { return nil }
        return (last / first - 1) * 100
    }

    var volatility: Double? {
        guard isDaily, values.count >= 10, let first = dates.first, let span = dates.last?.timeIntervalSince(first), span > 0 else { return nil }
        let returns = zip(values.dropFirst(), values).compactMap { current, previous -> Double? in
            previous > 0 && current > 0 ? log(current / previous) : nil
        }
        guard returns.count >= 5 else { return nil }
        let mean = returns.reduce(0, +) / Double(returns.count)
        let variance = returns.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(returns.count - 1)
        let periodsPerYear = Double(values.count - 1) * 365.25 * 86400 / span
        return sqrt(variance) * sqrt(periodsPerYear) * 100
    }

    var maxDrawdown: Double? {
        guard var peak = values.first, peak > 0 else { return nil }
        var worst = 0.0
        for value in values {
            peak = max(peak, value)
            worst = min(worst, (value / peak - 1) * 100)
        }
        return worst
    }

    func sma(_ period: Int) -> [Double?] {
        var result = [Double?](repeating: nil, count: values.count)
        guard values.count >= period else { return result }
        var sum = 0.0
        for index in values.indices {
            sum += values[index]
            if index >= period {
                sum -= values[index - period]
            }
            if index >= period - 1 {
                result[index] = sum / Double(period)
            }
        }
        return result
    }

    func ema(_ period: Int, of input: [Double]? = nil) -> [Double] {
        let source = input ?? values
        guard let first = source.first else { return [] }
        let weight = 2 / Double(period + 1)
        var result = [first]
        for value in source.dropFirst() {
            result.append(value * weight + result[result.count - 1] * (1 - weight))
        }
        return result
    }

    func rsi(_ period: Int = 14) -> [Double?] {
        var result = [Double?](repeating: nil, count: values.count)
        guard values.count > period else { return result }
        var gain = 0.0
        var loss = 0.0
        for index in 1...period {
            let move = values[index] - values[index - 1]
            if move > 0 { gain += move } else { loss -= move }
        }
        gain /= Double(period)
        loss /= Double(period)
        result[period] = Self.strength(gain: gain, loss: loss)
        if values.count > period + 1 {
            for index in (period + 1)..<values.count {
                let move = values[index] - values[index - 1]
                gain = (gain * Double(period - 1) + max(move, 0)) / Double(period)
                loss = (loss * Double(period - 1) + max(-move, 0)) / Double(period)
                result[index] = Self.strength(gain: gain, loss: loss)
            }
        }
        return result
    }

    private static func strength(gain: Double, loss: Double) -> Double {
        gain + loss == 0 ? 50 : 100 * gain / (gain + loss)
    }

    func macd(fast: Int = 12, slow: Int = 26, signal: Int = 9) -> MACD {
        let count = values.count
        guard count >= slow + signal else {
            let empty = [Double?](repeating: nil, count: count)
            return MACD(line: empty, signal: empty, histogram: empty)
        }
        let fastLine = ema(fast)
        let slowLine = ema(slow)
        let difference = zip(fastLine, slowLine).map { $0 - $1 }
        let valid = Array(difference[(slow - 1)...])
        let signalValid = ema(signal, of: valid)
        var line = [Double?](repeating: nil, count: count)
        var signalLine = [Double?](repeating: nil, count: count)
        var histogram = [Double?](repeating: nil, count: count)
        for offset in valid.indices {
            let index = slow - 1 + offset
            line[index] = valid[offset]
            if offset >= signal - 1 {
                signalLine[index] = signalValid[offset]
                histogram[index] = valid[offset] - signalValid[offset]
            }
        }
        return MACD(line: line, signal: signalLine, histogram: histogram)
    }

    func change(from start: Int, to end: Int) -> Measure? {
        let (a, b) = (min(start, end), max(start, end))
        guard values.indices.contains(a), values.indices.contains(b), values[a] > 0 else { return nil }
        return Measure(percent: (values[b] / values[a] - 1) * 100, amount: values[b] - values[a], interval: dates[b].timeIntervalSince(dates[a]))
    }

    func nearest(to date: Date) -> Int? {
        dates.indices.min { abs(dates[$0].timeIntervalSince(date)) < abs(dates[$1].timeIntervalSince(date)) }
    }

    func indices(for range: ClosedRange<Date>) -> (Int, Int)? {
        guard let a = nearest(to: range.lowerBound), let b = nearest(to: range.upperBound) else { return nil }
        return (a, b)
    }
}
