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
    private var loaded: Date?

    func refresh(force: Bool = false) async {
        if !force, let loaded, loaded.timeIntervalSinceNow > -1800 {
            return
        }
        guard let fresh = try? await Millionaerklubben.latest(), !fresh.isEmpty else { return }
        episodes = fresh
        loaded = .now
    }
}
