import Foundation

struct Transcript: Decodable {
    struct Speaker: Decodable {
        let speakerId: String
        let name: String
    }

    struct Sentence: Decodable {
        let start: Double
        let end: Double
        let text: String
    }

    struct Segment: Decodable {
        let speakerId: String?
        let sentences: [Sentence]
    }

    let speakers: [Speaker]?
    let segments: [Segment]

    func name(of segment: Segment) -> String? {
        guard let id = segment.speakerId, let speaker = speakers?.first(where: { $0.speakerId == id }) else { return nil }
        return speaker.name.hasPrefix("Unknown") ? nil : speaker.name
    }

    var text: String {
        segments.compactMap { segment in
            let sentence = segment.sentences.map(\.text).joined(separator: " ")
            guard !sentence.isEmpty else { return nil }
            return (name(of: segment).map { $0 + ": " } ?? "") + sentence
        }
        .joined(separator: "\n")
    }

    var minutes: Int {
        Int((segments.flatMap(\.sentences).map(\.end).max() ?? 0) / 60)
    }

    var names: [String] {
        (speakers ?? []).map(\.name).filter { !$0.hasPrefix("Unknown") }
    }
}

struct TranscriptHit: Identifiable {
    let presentation: Presentation
    let highlights: [String]

    var id: String { presentation.id }
}

nonisolated struct TranscriptInsight: Codable {
    struct Quote: Codable, Identifiable {
        let text: String
        let speaker: String?
        let start: Double?

        var id: String { text }
    }

    struct Exchange: Codable, Identifiable {
        let asker: String?
        let question: String
        let answerer: String?
        let answer: String
        let start: Double

        var id: Double { start }
    }

    var quotes: [Quote] = []
    var tone: String?
    var toneReason: String?
    var guidance: [GuidanceLine] = []
    var exchanges: [Exchange] = []
    var createdAt = Date.now
}
