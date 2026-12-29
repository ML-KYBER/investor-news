import Foundation
@testable import InvestorNews

let danish = Locale(identifier: "da_DK")
let english = Locale(identifier: "en_GB")

func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

func plain(_ text: String) -> String {
    text.replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{2212}", with: "-")
}

func isClose(_ a: Double?, _ b: Double, within tolerance: Double = 0.000001) -> Bool {
    a.map { abs($0 - b) <= tolerance } ?? false
}

func headline(_ title: String, _ source: String = "Morgenkursen", at date: Date, topic: NewsTopic = .economy, image: Bool = false, frontPage: Int? = nil, companies: [String] = [], paywalled: Bool? = false) -> Headline {
    let id = UUID().uuidString
    var headline = Headline(source: source, title: title, url: URL(string: "https://\(id).example/")!, date: date, imageURL: image ? URL(string: "https://\(id).example/picture") : nil, topic: topic, paywalled: paywalled)
    headline.frontPage = frontPage
    headline.companies = companies
    return headline
}

private func decode<Value: Decodable>(_ json: [String: Any?]) -> Value {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .secondsSince1970
    return try! decoder.decode(Value.self, from: JSONSerialization.data(withJSONObject: json.compactMapValues { $0 }))
}

func announcement(_ title: String, at date: Date, category: String? = nil, direction: String? = nil, slug: String = "tindvik", lang: String = "da", id: String = UUID().uuidString) -> Announcement {
    decode([
        "id": id, "title": title, "createdAt": date.timeIntervalSince1970, "category": category, "guidanceDirection": direction, "lang": lang,
        "companies": [["name": slug, "slug": slug]],
    ])
}

func stock(_ slug: String, change: Double? = nil, sector: String? = nil, cap: Double? = nil, turnover: Double? = nil, price: Double? = nil, eps: Double? = nil) -> DanishStock {
    let prices: [String: Any?] = ["lastPrice": price, "diff1dPercentage": change, "marketCap": cap, "dailyTurnover": turnover, "tradeCurrency": "DKK"]
    let company: [String: Any?] = ["id": slug, "name": slug, "slug": slug, "sector": sector.map { ["sectorname": $0] }]
    return decode([
        "id": UUID().uuidString, "name": slug,
        "priceData": prices.compactMapValues { $0 },
        "fundamentalData": eps.map { ["eps": $0] },
        "company": company.compactMapValues { $0 },
    ])
}

func event(_ type: String, slug: String, dividend: Double? = nil) -> MarketEvent {
    decode(["id": UUID().uuidString, "date": "2026-11-12", "type": type, "dividend": dividend, "instrument": ["company": ["id": slug, "name": slug, "slug": slug]]])
}

func index(value: Double, change: Double, at date: Date, history: [(Date, Double)]) -> MarketIndex {
    decode([
        "id": "OMXC25", "name": "C25", "symbol": "OMXC25",
        "priceData": ["livePrice": value, "diff1dprc": change, "updatedAt": date.timeIntervalSince1970],
        "priceHistory": ["data": history.map { ["date": $0.0.timeIntervalSince1970, "value": $0.1] }],
    ])
}
