import Foundation
import UIKit

struct WidgetItem: Decodable {
    struct Company: Decodable {
        let name: String
        let squareLogoUrl: String?
    }

    struct Name: Decodable {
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
    static func presentations() async throws -> (upcoming: [WidgetItem], recent: [WidgetItem]) {
        let fields = "edges { node { ... on VideoInterface { id title liveTime isLive imgUrl } ... on Content { companies { name squareLogoUrl } } } }"
        let query = """
            {
              upcoming: videos(first: 3, upcoming: true, order: {field: liveTime, direction: ASC}, publishers: ["HC Andersen Capital"], types: [WEBCAST]) { \(fields) }
              recent: videos(first: 2, upcoming: false, order: {field: liveTime, direction: DESC}, publishers: ["HC Andersen Capital"], types: [WEBCAST]) { \(fields) }
            }
            """
        let data: PresentationsData = try await send(query)
        return (data.upcoming.items, data.recent.items)
    }

    static func latest() async throws -> [WidgetItem] {
        let query = """
            {
              feedContent(first: 20, filter: {types: [ANALYST_COMMENT, COMPANY_REPORT, VIDEO], regions: [DENMARK], hideUpcomingVideos: true}) {
                edges { node { __typename ... on Content { id title createdAt publishers { name } companies { name squareLogoUrl } } } }
              }
            }
            """
        let data: LatestData = try await send(query)
        return data.feedContent.items.filter(\.isHCA)
    }

    static func moves(slugs: [String]) async throws -> [String: Double] {
        guard !slugs.isEmpty else { return [:] }
        let body = slugs.enumerated().map { index, slug in
            "c\(index): company(companySlug: \"\(slug)\") { defaultInstrument { priceData { diff1dPercentage } } }"
        }.joined(separator: " ")
        let data: [String: MoveCompany?] = try await send("{ \(body) }")
        var result: [String: Double] = [:]
        for (index, slug) in slugs.enumerated() {
            if let change = (data["c\(index)"] ?? nil)?.defaultInstrument?.priceData?.diff1dPercentage {
                result[slug] = change
            }
        }
        return result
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
        guard let string, let url = URL(string: string),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data)
        else { return nil }
        let scale = min(1, pixels / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return image.preparingThumbnail(of: size) ?? image
    }

    private static func send<Payload: Decodable>(_ query: String) async throws -> Payload {
        var request = URLRequest(url: URL(string: "https://www.inderes.dk/api/graphql")!)
        request.httpMethod = "POST"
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
