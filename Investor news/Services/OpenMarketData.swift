import Foundation

struct MarketQuote: Identifiable {
    enum Kind {
        case currency, rate, price(String)
    }

    enum Group {
        case currencies, rates, commodities
    }

    let id: String
    let name: String
    var localizedName: LocalizedStringResource?
    let value: Double
    let previous: Double?
    let date: Date?
    let kind: Kind
    let group: Group
    let source: String

    var change: Double? {
        guard let previous, previous != 0 else { return nil }
        switch kind {
        case .rate: return (value - previous) * 100
        default: return (value - previous) / previous * 100
        }
    }
}

enum OpenMarketData {
    static func all() async -> [MarketQuote] {
        async let currencies = currencies()
        async let danish = danishRates()
        async let yields = yields()
        async let brent = brent()
        async let bitcoin = bitcoin()
        return await currencies + danish + yields + brent + bitcoin
    }

    static func currencies() async -> [MarketQuote] {
        let url = "https://data-api.ecb.europa.eu/service/data/EXR/D.USD+SEK+NOK+GBP+CHF+JPY+DKK.EUR.SP00.A?lastNObservations=2&format=csvdata&detail=dataonly"
        let rows = await csv(url, separator: ",")
        var series: [String: [(date: Date, value: Double)]] = [:]
        for row in rows {
            guard let currency = row["CURRENCY"], let date = row["TIME_PERIOD"].flatMap(isoDay), let value = row["OBS_VALUE"].flatMap({ Double($0) }) else { continue }
            series[currency, default: []].append((date, value))
        }
        let sorted = series.mapValues { $0.sorted { $0.date < $1.date } }
        guard let krone = sorted["DKK"], let lastKrone = krone.last else { return [] }
        var quotes: [MarketQuote] = []
        if let dollar = sorted["USD"], let last = dollar.last {
            quotes.append(MarketQuote(id: "EURUSD", name: "EUR/USD", value: last.value, previous: dollar.dropLast().last?.value, date: last.date, kind: .currency, group: .currencies, source: "ECB"))
        }
        quotes.append(MarketQuote(id: "EURDKK", name: "EUR/DKK", value: lastKrone.value, previous: krone.dropLast().last?.value, date: lastKrone.date, kind: .currency, group: .currencies, source: "ECB"))
        for code in ["USD", "SEK", "NOK", "GBP", "CHF", "JPY"] {
            guard let values = sorted[code], let last = values.last, last.value > 0 else { continue }
            let unit = code == "JPY" ? 100.0 : 1
            let previous = zip(krone, values).dropLast().last.map { $0.0.value / $0.1.value * unit }
            quotes.append(MarketQuote(id: code + "DKK", name: (code == "JPY" ? "100 JPY" : code) + "/DKK", value: lastKrone.value / last.value * unit, previous: previous, date: last.date, kind: .currency, group: .currencies, source: "ECB"))
        }
        let order = ["USDDKK", "EURDKK", "EURUSD", "SEKDKK", "NOKDKK", "GBPDKK", "CHFDKK", "JPYDKK"]
        return quotes.sorted { (order.firstIndex(of: $0.id) ?? 99) < (order.firstIndex(of: $1.id) ?? 99) }
    }

    static func danishRates() async -> [MarketQuote] {
        let url = "https://api.statbank.dk/v1/data/DNRENTD/CSV?lang=da&INSTRUMENT=OFONAA,DESNAA&LAND=DK&OPGOER=E&Tid=(-n%2B5)"
        let rows = await csv(url, separator: ";")
        var series: [String: [(date: Date, value: Double)]] = [:]
        for row in rows {
            guard let instrument = row["INSTRUMENT"], let date = row["TID"].flatMap(statbankDay),
                  let value = row["INDHOLD"].flatMap({ Double($0.replacingOccurrences(of: ",", with: ".")) })
            else { continue }
            series[instrument.contains("DESTR") ? "DESTR" : "FOLIO", default: []].append((date, value))
        }
        var quotes: [MarketQuote] = []
        if let folio = series["FOLIO"]?.sorted(by: { $0.date < $1.date }), let last = folio.last {
            quotes.append(MarketQuote(id: "DKPOLICY", name: "Nationalbanken", localizedName: "Nationalbank rate", value: last.value, previous: folio.dropLast().last?.value, date: last.date, kind: .rate, group: .rates, source: "Danmarks Statistik"))
        }
        if let destr = series["DESTR"]?.sorted(by: { $0.date < $1.date }), let last = destr.last {
            quotes.append(MarketQuote(id: "DESTR", name: "DESTR", value: last.value, previous: destr.dropLast().last?.value, date: last.date, kind: .rate, group: .rates, source: "Danmarks Statistik"))
        }
        return quotes
    }

    static func yields() async -> [MarketQuote] {
        async let treasury = treasury()
        async let euro = euroYield()
        return await euro + treasury
    }

    private static func treasury() async -> [MarketQuote] {
        let year = Calendar(identifier: .gregorian).component(.year, from: .now)
        var rows: [[String: String]] = []
        for candidate in [year, year - 1] {
            rows = await csv("https://home.treasury.gov/resource-center/data-chart-center/interest-rates/daily-treasury-rates.csv/\(candidate)/all?type=daily_treasury_yield_curve&field_tdr_date_value=\(candidate)&page&_format=csv", separator: ",")
            if rows.count >= 2 { break }
        }
        let dated = rows.compactMap { row -> (date: Date, row: [String: String])? in
            guard let date = row["Date"].flatMap(usDay) else { return nil }
            return (date, row)
        }
        .sorted { $0.date > $1.date }
        guard let latest = dated.first else { return [] }
        let previous = dated.dropFirst().first
        return [("10 Yr", "US10Y", "US 10Y"), ("2 Yr", "US2Y", "US 2Y")].compactMap { column, id, name in
            guard let value = latest.row[column].flatMap({ Double($0) }) else { return nil }
            return MarketQuote(id: id, name: name, localizedName: id == "US10Y" ? "US 10-year" : "US 2-year", value: value, previous: previous?.row[column].flatMap({ Double($0) }), date: latest.date, kind: .rate, group: .rates, source: "US Treasury")
        }
    }

    private static func euroYield() async -> [MarketQuote] {
        let rows = await csv("https://data-api.ecb.europa.eu/service/data/YC/B.U2.EUR.4F.G_N_A.SV_C_YM.SR_10Y?lastNObservations=2&format=csvdata&detail=dataonly", separator: ",")
        let values = rows.compactMap { row -> (date: Date, value: Double)? in
            guard let date = row["TIME_PERIOD"].flatMap(isoDay), let value = row["OBS_VALUE"].flatMap({ Double($0) }) else { return nil }
            return (date, value)
        }
        .sorted { $0.date < $1.date }
        guard let last = values.last else { return [] }
        return [MarketQuote(id: "EU10Y", name: "EUR 10Y", localizedName: "Euro area 10-year", value: last.value, previous: values.dropLast().last?.value, date: last.date, kind: .rate, group: .rates, source: "ECB")]
    }

    static func brent() async -> [MarketQuote] {
        let start = Date.now.addingTimeInterval(-30 * 86_400).formatted(.iso8601.year().month().day())
        let rows = await csv("https://fred.stlouisfed.org/graph/fredgraph.csv?id=DCOILBRENTEU&cosd=\(start)", separator: ",")
        let values = rows.compactMap { row -> (date: Date, value: Double)? in
            guard let date = row["observation_date"].flatMap(isoDay), let value = row["DCOILBRENTEU"].flatMap({ Double($0) }) else { return nil }
            return (date, value)
        }
        .sorted { $0.date < $1.date }
        guard let last = values.last else { return [] }
        return [MarketQuote(id: "BRENT", name: "Brent", localizedName: "Brent oil", value: last.value, previous: values.dropLast().last?.value, date: last.date, kind: .price("USD"), group: .commodities, source: "EIA via FRED")]
    }

    static func bitcoin() async -> [MarketQuote] {
        struct Stats: Decodable {
            let open: String
            let last: String
        }
        guard let url = URL(string: "https://api.exchange.coinbase.com/products/BTC-USD/stats"),
              let data = try? await URLSession.shared.data(from: url).0,
              let stats = try? JSONDecoder().decode(Stats.self, from: data),
              let last = Double(stats.last)
        else { return [] }
        return [MarketQuote(id: "BTC", name: "Bitcoin", value: last, previous: Double(stats.open), date: .now, kind: .price("USD"), group: .commodities, source: "Coinbase")]
    }

    private static func csv(_ address: String, separator: Character) async -> [[String: String]] {
        guard let url = URL(string: address),
              let data = try? await URLSession.shared.data(from: url).0,
              let text = String(data: data, encoding: .utf8)
        else { return [] }
        let lines = text.replacingOccurrences(of: "\u{FEFF}", with: "").split(whereSeparator: \.isNewline)
        guard let header = lines.first else { return [] }
        let keys = header.split(separator: separator, omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\" ")) }
        return lines.dropFirst().map { line in
            let values = line.split(separator: separator, omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\" ")) }
            return Dictionary(zip(keys, values), uniquingKeysWith: { first, _ in first })
        }
    }

    private static func isoDay(_ string: String) -> Date? {
        try? Date(string, strategy: Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }

    private static func statbankDay(_ string: String) -> Date? {
        isoDay(string.replacingOccurrences(of: "M", with: "-").replacingOccurrences(of: "D", with: "-"))
    }

    private static func usDay(_ string: String) -> Date? {
        let parts = string.split(separator: "/")
        guard parts.count == 3 else { return nil }
        return isoDay("\(parts[2])-\(parts[0])-\(parts[1])")
    }
}
