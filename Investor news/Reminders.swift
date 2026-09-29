import Foundation
import UserNotifications

enum Reminders {
    static func isScheduled(for presentation: Presentation) async -> Bool {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        return requests.contains { $0.identifier == identifier(for: presentation) }
    }

    static func schedule(for presentation: Presentation, locale: Locale) async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let fireDate = presentation.liveTime.addingTimeInterval(-5 * 60)
        guard fireDate > .now else { return false }

        let content = UNMutableNotificationContent()
        content.title = presentation.title
        content.body = String(localized: LocalizedStringResource("Starts in 5 minutes", locale: locale))
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: fireDate.timeIntervalSinceNow, repeats: false)
        let request = UNNotificationRequest(identifier: identifier(for: presentation), content: content, trigger: trigger)
        return (try? await center.add(request)) != nil
    }

    static func cancel(for presentation: Presentation) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier(for: presentation)])
    }

    private static func identifier(for presentation: Presentation) -> String {
        "reminder-" + presentation.id
    }
}
