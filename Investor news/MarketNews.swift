import SwiftUI

struct Headline: Identifiable {
    let source: String
    let title: String
    let url: URL
    let date: Date
    let imageURL: URL?
    let topic: NewsTopic
    var frontPage: Int?

    var id: URL { url }

    var key: String {
        title.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

struct NewsFeed {
    let url: URL
    let topic: NewsTopic
}

struct NewsSource: Identifiable {
    enum Region: CaseIterable {
        case danish, trade, nordic, international

        var title: LocalizedStringKey {
            switch self {
            case .danish: "Danish media"
            case .trade: "Trade media"
            case .nordic: "Nordic media"
            case .international: "International media"
            }
        }
    }

    let name: String
    let feed: URL?
    let logo: String
    let color: Color
    let topic: NewsTopic
    var region = Region.danish
    var sections: [NewsFeed] = []
    var frontPage: URL?
    var isDefault = true

    var id: String { name }

    var feeds: [NewsFeed] {
        (feed.map { [NewsFeed(url: $0, topic: topic)] } ?? []) + sections
    }

    static let hiddenKey = "hiddenNewsSources"

    static let hca = NewsSource(name: "HCA", feed: nil, logo: "NewsLogoHCA", color: .accentColor, topic: .economy)

    static let all: [NewsSource] = [
        hca,
        NewsSource(name: "Børsen", feed: URL(string: "https://borsen.dk/rss/investor"), logo: "NewsLogoBorsen", color: Color(red: 1, green: 0.314, blue: 0.451), topic: .economy, frontPage: URL(string: "https://borsen.dk/rss")),
        NewsSource(name: "Finans", feed: URL(string: "https://feeds.finans.dk/seneste"), logo: "NewsLogoFinans", color: Color(red: 0.937, green: 0.91, blue: 0.863), topic: .business, frontPage: URL(string: "https://feeds.finans.dk/topnyheder")),
        NewsSource(name: "DR Penge", feed: URL(string: "https://www.dr.dk/nyheder/service/feeds/penge"), logo: "NewsLogoDR", color: .black, topic: .economy),
        NewsSource(name: "Euroinvestor", feed: URL(string: "https://www.euroinvestor.dk/news-sitemap.xml"), logo: "NewsLogoEuroinvestor", color: Color(red: 1, green: 0.863, blue: 0.592), topic: .economy),
        NewsSource(name: "Berlingske", feed: URL(string: "https://www.berlingske.dk/content/rss"), logo: "NewsLogoBerlingske", color: Color(red: 0.059, green: 0.165, blue: 0.278), topic: .denmark),
        NewsSource(name: "Jyllands-Posten", feed: URL(string: "https://feeds.jp.dk/jp/seneste"), logo: "NewsLogoJP", color: Color(red: 0.133, green: 0.149, blue: 0.169), topic: .denmark),
        NewsSource(name: "BT", feed: URL(string: "https://www.bt.dk/bt/seneste/rss"), logo: "NewsLogoBT", color: Color(red: 0.941, green: 0.196, blue: 0.157), topic: .denmark),
        NewsSource(name: "DR Nyheder", feed: URL(string: "https://www.dr.dk/nyheder/service/feeds/indland"), logo: "NewsLogoDR", color: .black, topic: .denmark, sections: [section("https://www.dr.dk/nyheder/service/feeds/udland", .world), section("https://www.dr.dk/nyheder/service/feeds/politik", .politics)], isDefault: false),
        NewsSource(name: "Politiken", feed: URL(string: "https://politiken.dk/rss/senestenyt.rss"), logo: "NewsLogoPolitiken", color: .white, topic: .denmark, isDefault: false),
        NewsSource(name: "ShippingWatch", feed: URL(string: "https://shippingwatch.dk/rss/seneste.rss"), logo: "NewsLogoShippingWatch", color: .white, topic: .shipping, region: .trade),
        NewsSource(name: "FinansWatch", feed: URL(string: "https://finanswatch.dk/rss/seneste.rss"), logo: "NewsLogoFinansWatch", color: .white, topic: .banking, region: .trade),
        NewsSource(name: "EnergiWatch", feed: URL(string: "https://energiwatch.dk/rss/seneste.rss"), logo: "NewsLogoEnergiWatch", color: .white, topic: .energy, region: .trade),
        NewsSource(name: "MedWatch", feed: URL(string: "https://medwatch.dk/rss/seneste.rss"), logo: "NewsLogoMedWatch", color: .white, topic: .health, region: .trade),
        NewsSource(name: "EjendomsWatch", feed: URL(string: "https://ejendomswatch.dk/rss/seneste.rss"), logo: "NewsLogoEjendomsWatch", color: .white, topic: .realEstate, region: .trade, isDefault: false),
        NewsSource(name: "ITWatch", feed: URL(string: "https://itwatch.dk/rss/seneste.rss"), logo: "NewsLogoITWatch", color: .white, topic: .tech, region: .trade, isDefault: false),
        NewsSource(name: "Altinget", feed: URL(string: "https://www.altinget.dk/rss"), logo: "NewsLogoAltinget", color: Color(red: 44 / 255, green: 44 / 255, blue: 164 / 255), topic: .politics, region: .trade, isDefault: false),
        NewsSource(name: "CNBC", feed: URL(string: "https://www.cnbc.com/id/10000664/device/rss/rss.html"), logo: "NewsLogoCNBC", color: Color(red: 0, green: 0.333, blue: 0.58), topic: .economy, region: .international),
        NewsSource(name: "BBC", feed: URL(string: "https://feeds.bbci.co.uk/news/business/rss.xml"), logo: "NewsLogoBBC", color: .black, topic: .business, region: .international, isDefault: false),
    ]

    private static func section(_ string: String, _ topic: NewsTopic) -> NewsFeed {
        NewsFeed(url: URL(string: string)!, topic: topic)
    }

    static func named(_ name: String) -> NewsSource? {
        all.first { $0.name == name }
    }

    static func hidden(in stored: String) -> Set<String> {
        let lines = Set(stored.split(separator: "\n").map(String.init))
        return Set(all.filter { $0.isDefault ? lines.contains($0.name) : !lines.contains("+" + $0.name) }.map(\.name))
    }

    static func storing(hidden: Set<String>) -> String {
        all.compactMap { source -> String? in
            if source.isDefault {
                return hidden.contains(source.name) ? source.name : nil
            }
            return hidden.contains(source.name) ? nil : "+" + source.name
        }
        .sorted()
        .joined(separator: "\n")
    }
}

enum NewsTopic: String, CaseIterable, Identifiable {
    case economy, business, announcements, banking, shipping, energy, health, realEstate, tech, crypto, politics, denmark, world, culture

    static let hiddenKey = "hiddenNewsTopics"

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .economy: "Economy"
        case .business: "Business"
        case .announcements: "Company announcements"
        case .banking: "Banking and finance"
        case .shipping: "Shipping"
        case .energy: "Energy"
        case .health: "Pharma and biotech"
        case .realEstate: "Real estate"
        case .tech: "Tech"
        case .crypto: "Crypto"
        case .politics: "Politics"
        case .denmark: "Denmark"
        case .world: "World"
        case .culture: "Sport and culture"
        }
    }

    var symbol: String {
        switch self {
        case .economy: "chart.line.uptrend.xyaxis"
        case .business: "building.2"
        case .announcements: "megaphone"
        case .banking: "banknote"
        case .shipping: "ferry"
        case .energy: "bolt"
        case .health: "cross.vial"
        case .realEstate: "house"
        case .tech: "cpu"
        case .crypto: "bitcoinsign.circle"
        case .politics: "building.columns"
        case .denmark: "flag"
        case .world: "globe.europe.africa"
        case .culture: "theatermasks"
        }
    }

    private var keywords: Set<String> {
        switch self {
        case .economy: ["økonomi", "okonomi", "investor", "aktier", "finans", "penge", "markets", "markeder", "råvarer", "raavarer", "valuta", "privatøkonomi", "economy", "economics"]
        case .business: ["erhverv", "business", "virksomheder", "ledelse", "karriere", "companies"]
        case .announcements: ["fondsboersmeddelelser", "fondsbørsmeddelelser", "selskabsmeddelelser"]
        case .banking: ["bank", "banker", "banking", "pension", "forsikring", "realkredit", "finanssektor", "kapitalforvaltning"]
        case .shipping: ["shipping", "søfart", "soefart", "rederier", "havne", "logistik", "transport", "maritime"]
        case .energy: ["energi", "energy", "klima", "olie", "gas", "vind", "climate", "oil", "forsyning"]
        case .health: ["medicinal", "pharma", "biotek", "biotech", "sundhed", "health", "lifescience", "life-science", "medico"]
        case .realEstate: ["ejendomme", "ejendom", "bolig", "boliger", "byggeri", "property", "real-estate"]
        case .tech: ["tech", "teknologi", "technology", "it", "ai", "digital", "software"]
        case .crypto: ["krypto", "crypto", "bitcoin", "cryptocurrency"]
        case .politics: ["politik", "politics", "christiansborg", "valg"]
        case .denmark: ["indland", "danmark", "samfund", "krimi"]
        case .world: ["internationalt", "international", "udland", "world"]
        case .culture: ["sport", "fodbold", "håndbold", "kultur", "litteratur", "underholdning", "danske kendte", "danske-kendte", "musik", "film", "livsstil"]
        }
    }

    static func of(categories: String?, url: URL, fallback: NewsTopic) -> NewsTopic {
        let words = Set((categories ?? "").split(separator: "\n").map { $0.lowercased() } + url.pathComponents.dropLast().map { $0.lowercased() })
        let order: [NewsTopic] = [.announcements, .crypto, .shipping, .energy, .health, .banking, .realEstate, .tech, .economy, .business, .culture, .politics, .world, .denmark]
        return order.first { !$0.keywords.isDisjoint(with: words) } ?? fallback
    }

    static func hidden(in stored: String) -> Set<NewsTopic> {
        Set(stored.split(separator: "\n").compactMap { NewsTopic(rawValue: String($0)) })
    }
}

enum MarketNews {
    static func latest() async -> [Headline] {
        let hidden = NewsSource.hidden(in: UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? "")
        let sources = NewsSource.all.filter { !hidden.contains($0.name) }
        let fronts = sources.filter { $0.frontPage != nil }
        var merged: [Headline] = []
        var frontLists = [[Headline]](repeating: [], count: fronts.count)
        await withTaskGroup(of: (Int?, [Headline]).self) { group in
            for source in sources {
                for feed in source.feeds {
                    group.addTask { (nil, await headlines(from: feed.url, source: source, topic: feed.topic)) }
                }
            }
            for (index, source) in fronts.enumerated() {
                guard let feed = source.frontPage else { continue }
                group.addTask { (index, await headlines(from: feed, source: source, topic: source.topic)) }
            }
            for await (index, items) in group {
                if let index {
                    frontLists[index] = items
                } else {
                    merged += items
                }
            }
        }
        var seen = Set<URL>()
        merged = merged.filter { seen.insert($0.url).inserted }
        for (index, list) in frontLists.enumerated() {
            for (position, headline) in list.enumerated() {
                let rank = position * fronts.count + index
                if let existing = merged.firstIndex(where: { $0.url == headline.url || $0.key == headline.key }) {
                    merged[existing].frontPage = rank
                } else {
                    var headline = headline
                    headline.frontPage = rank
                    merged.append(headline)
                }
            }
        }
        let rank = Dictionary(uniqueKeysWithValues: NewsSource.all.enumerated().map { ($1.name, $0) })
        return merged.sorted { ($0.date, rank[$1.source] ?? 0) > ($1.date, rank[$0.source] ?? 0) }
    }

    private static func headlines(from url: URL, source: NewsSource, topic: NewsTopic) async -> [Headline] {
        guard let data = try? await URLSession.shared.data(from: url).0 else { return [] }
        let cutoff = Date.now.addingTimeInterval(-4 * 86_400)
        let reader = RSSReader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        parser.parse()
        return reader.items.compactMap { item in
            guard let title = (item["title"] ?? item["news:title"])?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
                  let link = (item["link"] ?? item["loc"]).flatMap({ URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
                  let date = (item["pubDate"] ?? item["news:publication_date"]).flatMap(date(from:)),
                  date > cutoff
            else {
                return nil
            }
            return Headline(
                source: source.name,
                title: title,
                url: link,
                date: date,
                imageURL: (item["image"] ?? item["image:loc"]).flatMap { URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) },
                topic: NewsTopic.of(categories: item["category"], url: link, fallback: topic)
            )
        }
    }

    private static func date(from string: String) -> Date? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        for format in ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz", "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX", "yyyy-MM-dd'T'HH:mm:ssXXXXX"] {
            dateFormatter.dateFormat = format
            if let date = dateFormatter.date(from: trimmed) {
                return date
            }
        }
        return nil
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()
}

private nonisolated final class RSSReader: NSObject, XMLParserDelegate {
    private(set) var items: [[String: String]] = []
    private var item: [String: String]?
    private var itemElement: String?
    private var text = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if item == nil, elementName == "item" || elementName == "url" {
            item = [:]
            itemElement = elementName
        } else if ["media:thumbnail", "media:content", "enclosure"].contains(elementName),
                  item != nil,
                  let url = attributeDict["url"],
                  attributeDict["type"].map({ $0.hasPrefix("image") }) ?? true {
            let width = Int(attributeDict["width"] ?? "") ?? 0
            if item?["image"] == nil || width > Int(item?["imageWidth"] ?? "") ?? 0 {
                item?["image"] = url
                item?["imageWidth"] = String(width)
            }
        }
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        text += String(decoding: CDATABlock, as: UTF8.self)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == itemElement, let item {
            items.append(item)
            self.item = nil
            itemElement = nil
        } else if elementName == "category", item != nil {
            item?["category", default: ""] += text.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
        } else if item != nil, item?[elementName] == nil {
            item?[elementName] = text
        }
    }
}
