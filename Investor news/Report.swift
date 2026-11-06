import Foundation

struct Company: Codable, Hashable {
    let name: String
    let slug: String?
    let squareLogoUrl: URL?
}

struct Report: Identifiable, Decodable, Published {
    struct Name: Decodable {
        let name: String
    }

    let id: String
    let title: String
    let createdAt: Date
    let imgUrl: URL?
    let htmlBody: String?
    let authors: [Name]?
    let publishers: [Name]?
    let companies: [Company]?
    let reportUrl: URL?
    var lang: String?

    var company: Company? {
        companies?.first { $0.squareLogoUrl != nil }
    }
}
