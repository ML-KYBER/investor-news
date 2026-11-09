import Foundation

nonisolated struct Company: Codable, Hashable {
    let name: String
    let slug: String?
    let squareLogoUrl: URL?
}

nonisolated struct Report: Identifiable, Codable, Published {
    nonisolated struct Name: Codable {
        let name: String
        var slug: String? = nil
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
    var preview: String? = nil

    var company: Company? {
        companies?.first { $0.squareLogoUrl != nil }
    }
}
