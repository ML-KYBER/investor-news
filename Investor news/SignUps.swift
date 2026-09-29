import Foundation
import Observation

@Observable
final class SignUps {
    static let shared = SignUps()

    private(set) var starts: [String: Date]

    private init() {
        let stored = UserDefaults.standard.dictionary(forKey: Self.key) as? [String: Double] ?? [:]
        starts = stored.mapValues { Date(timeIntervalSince1970: $0) }
    }

    func contains(_ presentation: Presentation) -> Bool {
        starts[presentation.id] != nil
    }

    func isUpcoming(_ presentation: Presentation) -> Bool {
        contains(presentation) && presentation.isLive != true && presentation.liveTime > .now
    }

    func add(_ presentation: Presentation) {
        starts[presentation.id] = presentation.liveTime
        UserDefaults.standard.set(starts.mapValues(\.timeIntervalSince1970), forKey: Self.key)
    }

    private static let key = "signedUpPresentations"
}
