import Foundation

nonisolated struct Presentation: Identifiable, Codable, Published {
    let id: String
    let title: String
    let imgUrl: URL?
    let liveTime: Date
    let isLive: Bool?
    let videoEmbedUrl: URL?
    let htmlBody: String?
    let publishers: [Report.Name]?
    let companies: [Company]?
    let pageUrl: String?

    var shareURL: URL? {
        pageUrl.flatMap { URL(string: "https://www.inderes.dk" + $0) }
    }

    var hasStarted: Bool {
        isLive == true || liveTime <= .now
    }

    var company: Company? {
        companies?.first { $0.squareLogoUrl != nil }
    }

    var isLiveOrUpcoming: Bool {
        isLive == true || liveTime > .now
    }
}
