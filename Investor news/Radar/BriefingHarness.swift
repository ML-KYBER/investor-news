#if DEBUG
import FoundationModels
import SwiftUI

enum BriefingHarness {
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-briefingDump")
    }

    static func runIfRequested() async {
        guard isRequested else { return }
        try? await Task.sleep(for: .seconds(2))
        let arguments = ProcessInfo.processInfo.arguments
        let original = UserDefaults.standard.string(forKey: RadarProfile.key)
        var locales = [Locale(identifier: "da_DK")]
        if arguments.contains("-english") {
            locales = arguments.contains("-onlyEnglish") ? [Locale(identifier: "en_GB")] : locales + [Locale(identifier: "en_GB")]
        }
        let profiles = RadarProfile.allCases.filter { arguments.contains("-only-\($0.rawValue)") || !arguments.contains(where: { $0.hasPrefix("-only-") }) }
        emit(["type": "start", "time": Date.now.ISO8601Format(), "availability": "\(SystemLanguageModel.default.availability)"])
        for locale in locales {
            for profile in profiles {
                UserDefaults.standard.set(profile.rawValue, forKey: RadarProfile.key)
                let started = Date.now
                BriefingStore.shared.start(locale: locale, force: true)
                try? await Task.sleep(for: .milliseconds(300))
                while BriefingStore.shared.phase != .idle {
                    try? await Task.sleep(for: .milliseconds(250))
                }
                let seconds = -started.timeIntervalSinceNow
                let universe = Universe.shared
                emit(["type": "facts", "locale": locale.identifier, "profile": profile.rawValue, "universeProfile": universe.profile.rawValue, "facts": universe.facts.map(describe)])
                if let briefing = BriefingStore.shared.briefing, let data = try? JSONEncoder().encode(briefing), let object = try? JSONSerialization.jsonObject(with: data) {
                    emit(["type": "briefing", "locale": locale.identifier, "profile": profile.rawValue, "seconds": seconds, "note": BriefingStore.shared.note.map { String(localized: $0) } ?? "", "briefing": object])
                }
            }
        }
        if let original {
            UserDefaults.standard.set(original, forKey: RadarProfile.key)
        } else {
            UserDefaults.standard.removeObject(forKey: RadarProfile.key)
        }
        emit(["type": "done"])
        exit(0)
    }

    private static func describe(_ fact: Fact) -> [String: Any] {
        [
            "id": fact.id,
            "kind": fact.ref.kind.rawValue,
            "ring": fact.ring.rawValue,
            "line": fact.line,
            "source": fact.ref.source,
            "date": fact.ref.date.ISO8601Format(),
            "weight": fact.weight,
            "detail": fact.detail ?? "",
            "routine": fact.isRoutine,
            "telling": fact.isTelling,
        ]
    }

    private static func emit(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), let text = String(data: data, encoding: .utf8) else { return }
        print("HARNESS " + text)
        fflush(stdout)
    }
}
#else
enum BriefingHarness {
    static func runIfRequested() async {}
}
#endif
