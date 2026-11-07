import Foundation
import Observation

nonisolated struct LiveEpisode: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let published: Date
    let duration: TimeInterval?
    let stream: URL
    let poster: URL?

    var channelID: String { "millionaerklubben-" + id }
}

@Observable
final class LiveShows {
    static let shared = LiveShows()

    private(set) var episodes: [LiveEpisode] = []
    private(set) var morgenbors: [Presentation] = []
    private(set) var hasLoaded = false
    private var loaded: Date?

    func refresh(force: Bool = false) async {
        if !force, let loaded, loaded.timeIntervalSinceNow > -1800 {
            return
        }
        async let latest = Millionaerklubben.latest()
        async let page = InderesAPI.morgenborsEpisodes(after: nil)
        if let fresh = try? await latest, !fresh.isEmpty {
            episodes = fresh
        }
        if let fresh = try? await page, !fresh.items.isEmpty {
            morgenbors = fresh.items
        }
        hasLoaded = true
        loaded = .now
    }
}
