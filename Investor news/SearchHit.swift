import Foundation

enum SearchHit: Identifiable, Decodable, Published {
    case presentation(Presentation)
    case video(Presentation)
    case comment(Report)
    case report(Report)

    private enum CodingKeys: String, CodingKey {
        case typename = "__typename"
    }

    init(from decoder: any Decoder) throws {
        switch try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .typename) {
        case "Webcast": self = .presentation(try Presentation(from: decoder))
        case "Video": self = .video(try Presentation(from: decoder))
        case "AnalystComment": self = .comment(try Report(from: decoder))
        default: self = .report(try Report(from: decoder))
        }
    }

    var isVideo: Bool {
        if case .video = self { return true }
        return false
    }

    var id: String {
        switch self {
        case .presentation(let item), .video(let item): item.id
        case .comment(let item), .report(let item): item.id
        }
    }

    var publishers: [Report.Name]? {
        switch self {
        case .presentation(let item), .video(let item): item.publishers
        case .comment(let item), .report(let item): item.publishers
        }
    }
}
