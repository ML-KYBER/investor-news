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
    var transcript: TranscriptMark? = nil

    var hasTranscript: Bool {
        transcript != nil
    }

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

nonisolated struct TranscriptMark: Codable, Sendable {
    struct Speaker: Codable, Sendable {
        let speakerId: String?
    }

    let speakers: [Speaker]?
}
