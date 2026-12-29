import ActivityKit
import Foundation

nonisolated struct LiveEventAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {}

    let id: String
    let title: String
    let company: String?
    let isMorgenbors: Bool
    let start: Date
    let language: String

    var isSample: Bool {
        id.hasPrefix("sample-")
    }

    var url: URL? {
        URL(string: "hca://content/\(id)")
    }
}
