import Foundation

nonisolated enum NewsFeedReader {
    static func headlines(in data: Data, source: NewsSource, topic: NewsTopic, cutoff: Date) -> [Headline] {
        items(in: data).compactMap { item in
            guard let title = (item["title"] ?? item["news:title"]).map({ $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }), !title.isEmpty,
                  let link = (item["link"] ?? item["loc"]).flatMap({ URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
                  let date = (item["pubDate"] ?? item["news:publication_date"] ?? item["dc:date"]).flatMap(date(from:)),
                  date > cutoff
            else {
                return nil
            }
            return Headline(
                source: source.name,
                title: title,
                url: link,
                date: date,
                imageURL: (item["image"] ?? item["image:loc"]).flatMap { URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines).replacing("{representation}", with: "fs_p1334")) },
                topic: NewsTopic.of(categories: item["category"], url: link, fallback: topic),
                paywalled: source.isPaywalled(item, link: link)
            )
        }
    }

    private static func items(in data: Data) -> [[String: String]] {
        let reader = RSSReader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        if parser.parse() {
            return reader.items
        }
        let cleaned = String(decoding: data, as: UTF8.self).replacing(#/<(description|content:encoded)>.*?</(description|content:encoded)>/#.dotMatchesNewlines(), with: "")
        let retry = RSSReader()
        let second = XMLParser(data: Data(cleaned.utf8))
        second.delegate = retry
        second.parse()
        return retry.items.count > reader.items.count ? retry.items : reader.items
    }

    private static func date(from string: String) -> Date? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        for formatter in dateFormatters {
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }
        return nil
    }

    private static let dateFormatters = ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz", "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX", "yyyy-MM-dd'T'HH:mm:ssXXXXX"].map { format in
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }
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
