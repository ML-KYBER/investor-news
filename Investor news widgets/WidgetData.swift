import CryptoKit
import Foundation
import UIKit

struct WidgetItem: Codable {
    struct Company: Codable {
        let name: String
        let squareLogoUrl: String?
    }

    struct Name: Codable {
        let name: String
    }

    let typename: String?
    let id: String
    let title: String
    let createdAt: Date?
    let liveTime: Date?
    let isLive: Bool?
    let imgUrl: String?
    let publishers: [Name]?
    let companies: [Company]?

    enum CodingKeys: String, CodingKey {
        case typename = "__typename"
        case id, title, createdAt, liveTime, isLive, imgUrl, publishers, companies
    }

    var isHCA: Bool {
        publishers?.contains { $0.name == "HC Andersen Capital" } == true
    }

    var company: Company? {
        companies?.first { $0.squareLogoUrl != nil }
    }

    var url: URL? {
        URL(string: "hca://content/" + id)
    }
}

enum WidgetAPI {
    static func presentations() async throws -> (upcoming: [WidgetItem], recent: [WidgetItem], isFresh: Bool) {
        let fields = "edges { node { ... on VideoInterface { id title liveTime isLive imgUrl } ... on Content { companies { name squareLogoUrl } } } }"
        let query = """
            {
              upcoming: videos(first: 3, upcoming: true, order: {field: liveTime, direction: ASC}, publishers: ["HC Andersen Capital"], types: [WEBCAST]) { \(fields) }
              recent: videos(first: 2, upcoming: false, order: {field: liveTime, direction: DESC}, publishers: ["HC Andersen Capital"], types: [WEBCAST]) { \(fields) }
            }
            """
        let result = try await cached("presentations", maxAge: 86_400) { () async throws -> Presentations in
            let data: PresentationsData = try await send(query)
            return Presentations(upcoming: data.upcoming.items, recent: data.recent.items)
        }
        return (result.value.upcoming, result.value.recent, result.isFresh)
    }

    static func latest() async throws -> (items: [WidgetItem], isFresh: Bool) {
        let query = """
            {
              feedContent(first: 20, filter: {types: [ANALYST_COMMENT, COMPANY_REPORT, VIDEO], regions: [DENMARK], hideUpcomingVideos: true}) {
                edges { node { __typename ... on Content { id title createdAt publishers { name } companies { name squareLogoUrl } } } }
              }
            }
            """
        let result = try await cached("latest", maxAge: 86_400) { () async throws -> [WidgetItem] in
            let data: LatestData = try await send(query)
            return data.feedContent.items.filter(\.isHCA)
        }
        return (result.value, result.isFresh)
    }

    static func moves(slugs: [String]) async throws -> (moves: [String: Double], isFresh: Bool) {
        guard !slugs.isEmpty else { return ([:], true) }
        let body = slugs.enumerated().map { index, slug in
            "c\(index): company(companySlug: \"\(slug)\") { defaultInstrument { priceData { diff1dPercentage } } }"
        }.joined(separator: " ")
        let result = try await cached("moves", maxAge: 7200, sameDay: true) { () async throws -> [String: Double] in
            let data: [String: MoveCompany?] = try await send("{ \(body) }")
            var moves: [String: Double] = [:]
            for (index, slug) in slugs.enumerated() {
                if let change = (data["c\(index)"] ?? nil)?.defaultInstrument?.priceData?.diff1dPercentage {
                    moves[slug] = change
                }
            }
            return moves
        }
        let wanted = Set(slugs)
        return (result.value.filter { wanted.contains($0.key) }, result.isFresh)
    }

    private struct Presentations: Codable {
        let upcoming: [WidgetItem]
        let recent: [WidgetItem]
    }

    private struct Cached<Value: Codable>: Codable {
        let date: Date
        let value: Value
    }

    private static var cacheFolder: URL {
        let folder = URL.cachesDirectory.appending(path: "Widgets")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func cached<Value: Codable>(_ name: String, maxAge: TimeInterval, sameDay: Bool = false, fetch: () async throws -> Value) async throws -> (value: Value, isFresh: Bool) {
        let file = cacheFolder.appending(path: name + ".json")
        do {
            let value = try await fetch()
            if let data = try? JSONEncoder().encode(Cached(date: .now, value: value)) {
                try? data.write(to: file, options: .atomic)
            }
            pruneImages()
            return (value, true)
        } catch {
            guard let data = try? Data(contentsOf: file), let cached = try? JSONDecoder().decode(Cached<Value>.self, from: data),
                  cached.date.timeIntervalSinceNow > -maxAge, !sameDay || Calendar.current.isDateInToday(cached.date)
            else { throw error }
            return (cached.value, false)
        }
    }

    private static func pruneImages() {
        let cutoff = Date.now.addingTimeInterval(-30 * 86_400)
        let files = (try? FileManager.default.contentsOfDirectory(at: cacheFolder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files where file.pathExtension == "png" && ((try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .now) < cutoff {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private struct MoveCompany: Decodable {
        struct Instrument: Decodable {
            struct PriceData: Decodable {
                let diff1dPercentage: Double?
            }

            let priceData: PriceData?
        }

        let defaultInstrument: Instrument?
    }

    static func image(_ string: String?, pixels: CGFloat) async -> UIImage? {
        guard let string, let url = URL(string: string) else { return nil }
        let name = SHA256.hash(data: Data((string + "\n" + String(Int(pixels))).utf8)).map { String(format: "%02x", $0) }.joined()
        let file = cacheFolder.appending(path: name + ".png")
        guard let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 15)),
              let image = UIImage(data: data)
        else { return (try? Data(contentsOf: file)).flatMap { UIImage(data: $0) } }
        let scale = min(1, pixels / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let thumbnail = image.preparingThumbnail(of: size) ?? image
        if !FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) {
            try? thumbnail.pngData()?.write(to: file, options: .atomic)
        }
        return thumbnail
    }

    private static func send<Payload: Decodable>(_ query: String) async throws -> Payload {
        var request = URLRequest(url: URL(string: "https://www.inderes.dk/api/graphql")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query])
        let (data, _) = try await URLSession.shared.data(for: request)
        return try decoder.decode(Response<Payload>.self, from: data).data
    }

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let string = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string) {
                return date
            }
            return try Date.ISO8601FormatStyle().parse(string)
        }
        return decoder
    }()

    private struct Response<Payload: Decodable>: Decodable {
        let data: Payload
    }

    private struct Connection: Decodable {
        struct Edge: Decodable {
            let node: WidgetItem
        }

        let edges: [Edge]

        var items: [WidgetItem] {
            edges.map(\.node)
        }
    }

    private struct PresentationsData: Decodable {
        let upcoming: Connection
        let recent: Connection
    }

    private struct LatestData: Decodable {
        let feedContent: Connection
    }
}
