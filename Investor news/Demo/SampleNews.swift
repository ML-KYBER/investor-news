import SwiftUI

nonisolated enum SampleImage {
    private static let scheme = "sample-image"

    static func url(_ name: String) -> URL? {
        URL(string: scheme + "://" + name)
    }

    static func name(in url: URL?) -> String? {
        guard let url, url.scheme == scheme else { return nil }
        return url.host()
    }
}

nonisolated extension Headline {
    var isSample: Bool {
        url.host()?.hasSuffix(SampleNews.domain) == true
    }
}

nonisolated struct SampleFacts: Sendable {
    struct Move: Sendable {
        let slug: String
        let name: String
        let change: Double
        let price: Double
        let currency: String
        let turnover: Double
        let sector: String?
    }

    struct Notice: Sendable {
        enum Kind: Sendable {
            case results, outlook, buyback, managers, other
        }

        let id: String
        let slug: String
        let name: String
        let title: String
        let date: Date
        let kind: Kind
        let sector: String?
    }

    struct Quote: Sendable {
        let id: String
        let value: Double
        let change: Double?
        let date: Date
    }

    var moves: [Move] = []
    var notices: [Notice] = []
    var quotes: [Quote] = []
    var index: Double?
    var session = Date.now
}

nonisolated enum SampleNews {
    static let domain = ".example"

    static let outlets = [
        outlet("Børsloggen", 0x0B5D4E, .denmark, .mixed),
        outlet("Morgenkursen", 0x9B1C2E, .denmark, .mixed),
        outlet("Erhvervskompasset", 0x1F4E8C, .denmark, .free),
        outlet("Affärsfyren", 0xC7522A, .sweden, .free),
        outlet("Finanstinden", 0x3B3F8F, .norway, .free),
        outlet("Pörssimajakka", 0x0F6E84, .finland, .free),
        outlet("The Foreland Ledger", 0x1D2B3A, .uk, .mixed),
        outlet("Wexmoor Markets", 0x7A4B12, .us, .free),
    ]

    private static func outlet(_ name: String, _ hex: Int, _ country: NewsCountry, _ access: NewsAccess) -> NewsSource {
        let color = Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
        return NewsSource(name: name, feed: URL(string: address(name)), color: color, topic: .economy, country: country, access: access, isSample: true)
    }

    private static func address(_ name: String) -> String {
        let plain = name.replacingOccurrences(of: "ø", with: "oe").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        return "https://" + plain.split(separator: " ").joined(separator: "-") + domain + "/"
    }

    private struct Item {
        let story: String
        let titles: [String]
        let topic: NewsTopic
        let image: String?
        let date: Date
        let outlets: Int
        var lead: Int?
        var start: Int?
        var spacing: TimeInterval = 9 * 60
    }

    static func headlines(facts: SampleFacts, isDanish: Bool, now: Date = .now) -> [Headline] {
        let items = moves(facts, isDanish: isDanish, now: now) + market(facts, isDanish: isDanish, now: now) + notices(facts, isDanish: isDanish) + stories(isDanish: isDanish, now: now)
        var headlines: [Headline] = []
        var leadImages = Set<String>()
        var fixed = Set<URL>()
        for item in items {
            let seed = item.start ?? hash(item.story)
            let isLeading = item.lead != nil && item.image.map { leadImages.insert($0).inserted } == true
            for place in 0..<min(item.outlets, outlets.count) {
                let outlet = outlets[(seed + place * 3) % outlets.count]
                let date = item.date.addingTimeInterval(Double(place) * item.spacing + Double((seed / 7 + place * 5) % 8) * 60)
                guard date <= now, let url = URL(string: address(outlet.name) + item.story) else { continue }
                let hasImage = item.lead == nil ? place == 0 || (seed + place) % 3 != 0 : isLeading && place == 0
                if isLeading, place == 0 {
                    fixed.insert(url)
                }
                var headline = Headline(
                    source: outlet.name,
                    title: item.titles[place % item.titles.count],
                    url: url,
                    date: date,
                    imageURL: hasImage ? item.image.flatMap(SampleImage.url) : nil,
                    topic: item.topic,
                    paywalled: outlet.access == .mixed && (seed + place) % 4 == 0
                )
                headline.frontPage = item.lead
                headlines.append(headline)
            }
        }
        return spread(headlines.sorted { $0.date > $1.date }, keeping: fixed)
    }

    private static func moves(_ facts: SampleFacts, isDanish: Bool, now: Date) -> [Item] {
        let picked = facts.moves
            .filter { abs($0.change) >= 1 && $0.turnover >= 3_000_000 && $0.price >= 10 }
            .sorted { abs($0.change) * log10($0.turnover) > abs($1.change) * log10($1.turnover) }
            .prefix(10)
        let calendar = Calendar.current
        let close = calendar.date(bySettingHour: 17, minute: 5, second: 0, of: facts.session) ?? facts.session
        let start = max(opening(facts.session), min(close, Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 600).rounded(.down) * 600).addingTimeInterval(-3000)))
        let day = stamp(facts.session)
        return picked.enumerated().map { place, move in
            Item(
                story: "move/\(move.slug)/\(day)",
                titles: moveTitles(move, isDanish: isDanish),
                topic: topic(of: move.sector),
                image: image(of: move.sector, seed: hash(move.slug)),
                date: start.addingTimeInterval(Double(place % 4) * 150),
                outlets: [6, 5, 4, 4, 3, 3, 2, 2, 2, 1][place],
                lead: place < 4 ? place * 2 : nil,
                start: place + 1,
                spacing: 6 * 60
            )
        }
    }

    private static func opening(_ session: Date) -> Date {
        Calendar.current.date(bySettingHour: 9, minute: 1, second: 0, of: session) ?? session
    }

    static func moveTitles(_ move: SampleFacts.Move, isDanish: Bool) -> [String] {
        let name = move.name
        let size = percent(abs(move.change), isDanish: isDanish)
        let price = amount(move.price, currency: move.currency, isDanish: isDanish)
        let isUp = move.change >= 0
        return isDanish
            ? ["\(name) \(isUp ? "stiger" : "falder") \(size) til \(price)", "Aktien i \(name) er \(isUp ? "steget" : "faldet") \(size) til \(price)", "\(name) er \(isUp ? "oppe" : "nede") med \(size) til \(price)", "\(name) \(isUp ? "op" : "ned") \(size) til \(price)"]
            : ["\(name) \(isUp ? "rises" : "falls") \(size) to \(price)", "Shares in \(name) are \(isUp ? "up" : "down") \(size) at \(price)", "\(name) \(isUp ? "gains" : "loses") \(size) to \(price)", "\(name) \(isUp ? "up" : "down") \(size) at \(price)"]
    }

    private static func amount(_ value: Double, currency: String, isDanish: Bool) -> String {
        let number = value.formatted(.number.precision(.fractionLength(value < 100 ? 1 : 0)).locale(Locale(identifier: isDanish ? "da_DK" : "en_GB")))
        guard isDanish, currency == "DKK" else { return currency + " " + number }
        return number + " kr."
    }

    private static func market(_ facts: SampleFacts, isDanish: Bool, now: Date) -> [Item] {
        var items: [Item] = []
        let calendar = Calendar.current
        let close = calendar.date(bySettingHour: 17, minute: 10, second: 0, of: facts.session) ?? facts.session
        if let index = facts.index {
            items.append(Item(
                story: "index/" + stamp(facts.session),
                titles: indexTitles(index, isDanish: isDanish),
                topic: .economy,
                image: "news-4",
                date: max(opening(facts.session), min(close, now.addingTimeInterval(-2400))),
                outlets: 5,
                lead: 1
            ))
        }
        for quote in facts.quotes {
            let value = quote.value
            let titles: [String]
            let topic: NewsTopic
            var image = "news-7"
            switch quote.id {
            case "BTC":
                guard let change = quote.change else { continue }
                let size = percent(abs(change), isDanish: isDanish)
                let isUp = change >= 0
                titles = isDanish
                    ? ["Bitcoin er \(isUp ? "oppe" : "nede") med \(size) det seneste døgn", "Bitcoin \(isUp ? "stiger" : "falder") \(size) det seneste døgn"]
                    : ["Bitcoin is \(isUp ? "up" : "down") \(size) in 24 hours", "Bitcoin \(isUp ? "rises" : "falls") \(size) in the last 24 hours"]
                topic = .crypto
                image = "news-10"
            case "EURUSD":
                let number = value.formatted(.number.precision(.fractionLength(4)).locale(Locale(identifier: isDanish ? "da_DK" : "en_GB")))
                titles = isDanish ? ["En euro koster \(number) dollar i ECB's seneste kurs", "ECB's seneste kurs: en euro koster \(number) dollar"] : ["One euro costs \(number) dollars at the latest ECB rate", "Latest ECB rate: one euro costs \(number) dollars"]
                topic = .economy
            case "DKPOLICY":
                let number = percent(value, isDanish: isDanish, digits: 2)
                titles = isDanish ? ["Nationalbankens rente er \(number)"] : ["The rate at Danmarks Nationalbank is \(number)"]
                topic = .banking
            default:
                continue
            }
            let date = quote.id == "BTC" ? now.addingTimeInterval(-900) : calendar.date(bySettingHour: 16, minute: 20, second: 0, of: quote.date) ?? quote.date
            guard now.timeIntervalSince(date) < 6 * 86_400 else { continue }
            items.append(Item(story: "quote/\(quote.id)/" + stamp(date), titles: titles, topic: topic, image: image, date: min(date, now.addingTimeInterval(-900)), outlets: 2))
        }
        return items
    }

    static func indexTitles(_ change: Double, isDanish: Bool) -> [String] {
        guard abs(change) >= 0.05 else {
            return isDanish
                ? ["København: Eliteindekset C25 er næsten uændret", "Eliteindekset C25 står stort set stille i København", "Det danske eliteindeks C25 rokker sig knap"]
                : ["Copenhagen: C25 index is little changed", "The C25 index is almost flat in Copenhagen", "Danish blue chip index C25 barely moves"]
        }
        let size = percent(abs(change), isDanish: isDanish)
        let isUp = change > 0
        return isDanish
            ? ["København: Eliteindekset C25 \(isUp ? "stiger" : "falder") \(size)", "Eliteindekset C25 er \(isUp ? "oppe" : "nede") med \(size) i København", "Det danske eliteindeks C25 \(isUp ? "stiger" : "falder") \(size)"]
            : ["Copenhagen: C25 index \(isUp ? "rises" : "falls") \(size)", "The C25 index is \(isUp ? "up" : "down") \(size) in Copenhagen", "Danish blue chip index C25 \(isUp ? "rises" : "falls") \(size)"]
    }

    private static func notices(_ facts: SampleFacts, isDanish: Bool) -> [Item] {
        var perDay: [String: (loud: Int, quiet: Int)] = [:]
        var seen = Set<String>()
        let loud: (SampleFacts.Notice) -> Bool = { $0.kind != .buyback && $0.kind != .managers }
        return facts.notices.sorted { $0.date > $1.date }.compactMap { notice in
            let day = stamp(notice.date)
            guard seen.insert(day + notice.slug + "\(notice.kind)").inserted else { return nil }
            var count = perDay[day] ?? (0, 0)
            guard loud(notice) ? count.loud < 8 : count.quiet < 4 else { return nil }
            if loud(notice) {
                count.loud += 1
            } else {
                count.quiet += 1
            }
            perDay[day] = count
            let seed = hash(notice.id)
            let isTelling = notice.kind == .results || notice.kind == .outlook
            return Item(
                story: "announcement/" + notice.id,
                titles: noticeTitles(notice, isDanish: isDanish),
                topic: isTelling ? .announcements : topic(of: notice.sector),
                image: loud(notice) ? image(of: notice.sector, seed: seed) : nil,
                date: notice.date.addingTimeInterval(Double(4 + seed % 20) * 60),
                outlets: isTelling ? 5 : loud(notice) ? 2 + seed % 2 : 1
            )
        }
    }

    static func noticeTitles(_ notice: SampleFacts.Notice, isDanish: Bool) -> [String] {
        let name = notice.name
        let title = clean(notice.title)
        let first = name.split(separator: " ").first.map(String.init) ?? name
        let isNamed = title.localizedCaseInsensitiveContains(first)
        let full = isNamed ? title : name + ": " + title
        let labelled = { (label: String, from: String) in isNamed ? label + ": " + title : "\(label) \(from) \(name): " + title }
        switch notice.kind {
        case .buyback:
            return isDanish ? ["\(name) melder om sit aktietilbagekøb", "Aktietilbagekøb: ny meddelelse fra \(name)"] : ["\(name) reports on its share buyback", "Share buyback: new announcement from \(name)"]
        case .managers:
            return isDanish ? ["\(name) melder om ledelsens handler med aktien", "Ledelsens handler: ny meddelelse fra \(name)"] : ["\(name) reports share transactions by its management", "Management transactions: new announcement from \(name)"]
        case .results:
            return isDanish ? [full, "Nyt regnskab fra \(name)", "\(name) har sendt sit regnskab ud", labelled("Regnskab", "fra")] : [full, "New report from \(name)", "\(name) has published its report", labelled("Report", "from")]
        case .outlook:
            return isDanish ? [full, "\(name) med nyt om forventningerne", "Nyt om forventningerne fra \(name)", labelled("Forventninger", "fra")] : [full, "\(name) with news on its outlook", "News on the outlook from \(name)", labelled("Outlook", "from")]
        case .other:
            return isDanish ? [full, labelled("Meddelelse", "fra"), "Kort nyt: " + full] : [full, labelled("Announcement", "from"), "In brief: " + full]
        }
    }

    private static func clean(_ title: String) -> String {
        var text = title
            .replacing(/^\d+\/\d{2,4}\s*[^\p{L}\d\s]\s*/, with: "")
            .replacing(/^\[[^\]]*\]\s*/, with: "")
            .replacing(/^[^:]{1,60} A\/S:\s*/, with: "")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        while text.hasSuffix(".") {
            text.removeLast()
        }
        guard text.count > 120 else { return text }
        let cut = text.prefix(117)
        return (cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? String(cut)) + "..."
    }

    private static func stories(isDanish: Bool, now: Date) -> [Item] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let number = calendar.dateComponents([.day], from: Date(timeIntervalSince1970: 0), to: today).day ?? 0
        var items: [Item] = []
        for back in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { continue }
            let first = number - back
            let slots: [(story: SampleStory, hour: Int, minute: Int)] = [
                (SampleStory.themes[first * 2 % SampleStory.themes.count], 5, 10),
                (SampleStory.companies[first * 2 % SampleStory.companies.count], 6, 35),
                (SampleStory.companies[(first * 2 + 1) % SampleStory.companies.count], 10, 40),
                (SampleStory.themes[(first * 2 + 1) % SampleStory.themes.count], 15, 25),
            ]
            for (place, slot) in slots.enumerated() {
                guard let date = calendar.date(bySettingHour: slot.hour, minute: slot.minute, second: 0, of: day) else { continue }
                let isCompany = SampleStory.companies.contains { $0.id == slot.story.id }
                items.append(Item(
                    story: "story/\(slot.story.id)/\(stamp(day))",
                    titles: isCompany ? slot.story.titles.map { $0(isDanish) } : [slot.story.titles[first % slot.story.titles.count](isDanish)],
                    topic: slot.story.topic,
                    image: slot.story.image,
                    date: date,
                    outlets: isCompany ? slot.story.titles.count + 1 : 1,
                    lead: back == 0 || (back == 1 && now < date.addingTimeInterval(20 * 3600)) ? 3 + place : nil,
                    spacing: 14 * 60
                ))
            }
        }
        return items
    }

    private static func spread(_ headlines: [Headline], keeping fixed: Set<URL>) -> [Headline] {
        var recent: [URL] = []
        return headlines.map { headline in
            guard let image = headline.imageURL else { return headline }
            guard recent.contains(image), !fixed.contains(headline.url) else {
                recent = Array((recent + [image]).suffix(3))
                return headline
            }
            var plain = Headline(source: headline.source, title: headline.title, url: headline.url, date: headline.date, imageURL: nil, topic: headline.topic, paywalled: headline.paywalled)
            plain.frontPage = headline.frontPage
            return plain
        }
    }

    private static func topic(of sector: String?) -> NewsTopic {
        let sector = (sector ?? "").lowercased()
        let table: [(String, NewsTopic)] = [
            ("health", .health), ("pharma", .health), ("financ", .banking), ("bank", .banking), ("insur", .banking), ("energy", .energy), ("utilit", .energy),
            ("technolog", .tech), ("communic", .tech), ("real estate", .realEstate), ("shipping", .shipping), ("transport", .shipping),
        ]
        return table.first { sector.contains($0.0) }?.1 ?? .business
    }

    private static func image(of sector: String?, seed: Int) -> String {
        let choices: [String] = switch topic(of: sector) {
        case .health: ["news-3"]
        case .banking: ["news-7", "news-6"]
        case .energy: ["news-2", "news-9"]
        case .tech: ["news-10"]
        case .realEstate: ["news-6"]
        case .shipping: ["news-5", "news-1"]
        default: ["news-8", "news-4", "news-6", "news-1"]
        }
        return choices[seed % choices.count]
    }

    private static func percent(_ value: Double, isDanish: Bool, digits: Int = 1) -> String {
        let number = value.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: isDanish ? "da_DK" : "en_GB")))
        return isDanish ? number + " pct." : number + "%"
    }

    private static func stamp(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04ld-%02ld-%02ld", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func hash(_ text: String) -> Int {
        var value: UInt32 = 2_166_136_261
        for byte in text.utf8 {
            value = (value ^ UInt32(byte)) &* 16_777_619
        }
        return Int(value % 1_000_003)
    }
}
