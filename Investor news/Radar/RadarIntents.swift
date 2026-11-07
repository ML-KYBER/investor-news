import AppIntents
import Foundation

struct ReadBriefingIntent: AppIntent {
    static let title: LocalizedStringResource = "Read my radar briefing"
    static let description = IntentDescription("Reads today's briefing about the companies you follow.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let data = UserDefaults.standard.data(forKey: "briefing.v5"), let briefing = try? JSONDecoder().decode(Briefing.self, from: data), Calendar.current.isDateInToday(briefing.createdAt) else {
            return .result(dialog: IntentDialog("There is no briefing for today yet. Open the app and the Radar tab builds one."))
        }
        var lines = [briefing.headline]
        lines += briefing.points.map { $0.label + ". " + $0.text }
        if let watch = briefing.watch, !watch.isEmpty {
            lines.append(watch)
        }
        let text = lines.joined(separator: " ")
        return .result(dialog: IntentDialog("\(text)"))
    }
}

struct OpenRadarIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Radar"
    static let description = IntentDescription("Opens the Radar tab with your briefing and the companies you follow.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        ReminderRouter.shared.tab = .radar
        return .result()
    }
}

struct RadarShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ReadBriefingIntent(),
            phrases: [
                "Read my briefing in \(.applicationName)",
                "What's on my radar in \(.applicationName)",
                "Morning briefing in \(.applicationName)",
            ],
            shortTitle: "Read briefing",
            systemImageName: "dot.radiowaves.left.and.right"
        )
        AppShortcut(
            intent: OpenRadarIntent(),
            phrases: [
                "Open Radar in \(.applicationName)",
            ],
            shortTitle: "Open Radar",
            systemImageName: "dot.radiowaves.left.and.right"
        )
    }
}
