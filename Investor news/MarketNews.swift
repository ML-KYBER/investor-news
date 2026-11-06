import SwiftUI

struct Headline: Identifiable {
    let source: String
    let title: String
    let url: URL
    let date: Date
    let imageURL: URL?

    var id: URL { url }
}

struct Outlet: Identifiable {
    let name: String
    let domain: String
    let url: URL

    var id: String { name }

    static let all = [
        Outlet(name: "Nordnet", domain: "nordnet.dk", url: URL(string: "https://www.nordnet.dk/markedet/nyheder")!),
        Outlet(name: "Saxo", domain: "home.saxo", url: URL(string: "https://www.home.saxo/da-dk/insights")!),
        Outlet(name: "Avanza", domain: "placera.se", url: URL(string: "https://www.placera.se/")!),
    ]
}

struct NewsSource: Identifiable {
    let name: String
    let feed: URL
    let logo: String
    let color: Color

    var id: String { name }

    static let hiddenKey = "hiddenNewsSources"

    static let all = [
        NewsSource(name: "Børsen", feed: URL(string: "https://borsen.dk/rss/investor")!, logo: "NewsLogoBorsen", color: Color(red: 1, green: 0.314, blue: 0.451)),
        NewsSource(name: "Finans", feed: URL(string: "https://feeds.finans.dk/seneste")!, logo: "NewsLogoFinans", color: Color(red: 0.937, green: 0.91, blue: 0.863)),
        NewsSource(name: "DR Penge", feed: URL(string: "https://www.dr.dk/nyheder/service/feeds/penge")!, logo: "NewsLogoDR", color: .black),
        NewsSource(name: "Berlingske", feed: URL(string: "https://www.berlingske.dk/content/rss")!, logo: "NewsLogoBerlingske", color: Color(red: 0.059, green: 0.165, blue: 0.278)),
        NewsSource(name: "Jyllands-Posten", feed: URL(string: "https://feeds.jp.dk/jp/seneste")!, logo: "NewsLogoJP", color: Color(red: 0.133, green: 0.149, blue: 0.169)),
        NewsSource(name: "BT", feed: URL(string: "https://www.bt.dk/bt/seneste/rss")!, logo: "NewsLogoBT", color: Color(red: 0.941, green: 0.196, blue: 0.157)),
    ]

    static func named(_ name: String) -> NewsSource? {
        all.first { $0.name == name }
    }

    static func hidden(in stored: String) -> Set<String> {
        Set(stored.split(separator: "\n").map(String.init))
    }
}

enum MarketNews {
    static func latest() async -> [Headline] {
        await withTaskGroup(of: [Headline].self) { group in
            for source in NewsSource.all {
                group.addTask { await headlines(from: source.feed, source: source.name) }
            }
            var merged: [Headline] = []
            for await items in group {
                merged += items
            }
            let rank = Dictionary(uniqueKeysWithValues: NewsSource.all.enumerated().map { ($1.name, $0) })
            return merged.sorted { ($0.date, rank[$1.source] ?? 0) > ($1.date, rank[$0.source] ?? 0) }
        }
    }

    static func unique(_ headlines: [Headline]) -> [Headline] {
        var seen = Set<String>()
        return headlines.filter { seen.insert($0.title.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")).inserted }
    }

    private static func headlines(from url: URL, source: String) async -> [Headline] {
        guard let data = try? await URLSession.shared.data(from: url).0 else { return [] }
        let reader = RSSReader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        parser.parse()
        return reader.items.compactMap { item in
            guard let title = item["title"]?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
                  let link = item["link"].flatMap({ URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
                  let date = item["pubDate"].flatMap(date(from:))
            else {
                return nil
            }
            return Headline(source: source, title: title, url: link, date: date, imageURL: item["image"].flatMap { URL(string: $0) })
        }
    }

    private static func date(from string: String) -> Date? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        for format in ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz"] {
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
    private var text = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if elementName == "item" {
            item = [:]
        } else if ["media:thumbnail", "media:content", "enclosure"].contains(elementName),
                  item != nil, item?["image"] == nil,
                  let url = attributeDict["url"],
                  attributeDict["type"].map({ $0.hasPrefix("image") }) ?? true {
            item?["image"] = url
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
        if elementName == "item", let item {
            items.append(item)
            self.item = nil
        } else if item != nil, item?[elementName] == nil {
            item?[elementName] = text
        }
    }
}
