import Foundation

struct Headline: Identifiable {
    let source: String
    let title: String
    let url: URL
    let date: Date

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

enum MarketNews {
    private static let feeds = [
        (source: "Børsen", url: URL(string: "https://borsen.dk/rss/investor")!),
    ]

    static func latest() async -> [Headline] {
        var lists = Array(repeating: [Headline](), count: feeds.count)
        await withTaskGroup(of: (Int, [Headline]).self) { group in
            for (index, feed) in feeds.enumerated() {
                group.addTask { (index, await headlines(from: feed.url, source: feed.source).sorted { $0.date > $1.date }) }
            }
            for await (index, items) in group {
                lists[index] = items
            }
        }
        var merged: [Headline] = []
        for row in 0..<(lists.map(\.count).max() ?? 0) {
            for list in lists where row < list.count {
                merged.append(list[row])
            }
        }
        return merged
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
            return Headline(source: source, title: title, url: link, date: date)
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
