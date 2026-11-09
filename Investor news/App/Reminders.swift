import Foundation
import Observation
import UserNotifications

enum ReminderResult {
    case scheduled(Date, beforeStart: Bool)
    case denied
    case tooLate
    case failed
}

enum Reminders {
    static func isScheduled(for presentation: Presentation) async -> Bool {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        return requests.contains { $0.identifier == identifier(for: presentation) }
    }

    static func schedule(for presentation: Presentation, locale: Locale) async -> ReminderResult {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .denied:
            return .denied
        case .notDetermined:
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return .denied }
        default:
            break
        }
        let early = presentation.liveTime.addingTimeInterval(-5 * 60)
        let beforeStart = early > .now.addingTimeInterval(10)
        let fireDate = beforeStart ? early : presentation.liveTime
        guard fireDate > .now.addingTimeInterval(10) else { return .tooLate }

        let content = UNMutableNotificationContent()
        content.title = presentation.title
        content.body = String(localized: beforeStart ? LocalizedStringResource("Starts in 5 minutes", locale: locale) : LocalizedStringResource("Starting now", locale: locale))
        content.sound = .default
        content.userInfo = ["contentID": presentation.id, "liveTime": presentation.liveTime.timeIntervalSince1970]
        var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        components.timeZone = Calendar.current.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: identifier(for: presentation), content: content, trigger: trigger)
        do {
            try await center.add(request)
            return .scheduled(fireDate, beforeStart: beforeStart)
        } catch {
            return .failed
        }
    }

    static func cancel(for presentation: Presentation) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier(for: presentation)])
    }

    static func reconcile(_ presentation: Presentation, locale: Locale) async {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        guard let request = requests.first(where: { $0.identifier == identifier(for: presentation) }) else { return }
        await update(request, for: presentation, locale: locale)
    }

    static func reconcile(_ presentations: [Presentation], locale: Locale) async {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) }
        for request in requests {
            let id = String(request.identifier.dropFirst(prefix.count))
            if let presentation = presentations.first(where: { $0.id == id }) {
                await update(request, for: presentation, locale: locale)
                continue
            }
            do {
                switch try await InderesAPI.content(id: id) {
                case .presentation(let presentation)?, .video(let presentation)?:
                    await update(request, for: presentation, locale: locale)
                default:
                    UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [request.identifier])
                }
            } catch {}
        }
    }

    private static func update(_ request: UNNotificationRequest, for presentation: Presentation, locale: Locale) async {
        guard !presentation.hasStarted else {
            cancel(for: presentation)
            return
        }
        guard request.content.userInfo["liveTime"] as? Double != presentation.liveTime.timeIntervalSince1970 else { return }
        let result = await schedule(for: presentation, locale: locale)
        if case .scheduled = result { return }
        cancel(for: presentation)
    }

    private static let prefix = "reminder-"

    private static func identifier(for presentation: Presentation) -> String {
        prefix + presentation.id
    }
}

@Observable
final class ReminderRouter {
    static let shared = ReminderRouter()

    var contentID: String?
    var radarSlug: String?
    var tab: AppTab?
}

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if let slug = response.notification.request.content.userInfo["radarSlug"] as? String, !slug.isEmpty {
            await MainActor.run {
                ReminderRouter.shared.radarSlug = slug
            }
            return
        }
        if response.notification.request.content.userInfo["tab"] as? String == "radar" {
            await MainActor.run {
                ReminderRouter.shared.tab = .radar
            }
            return
        }
        guard let id = response.notification.request.content.userInfo["contentID"] as? String else { return }
        await MainActor.run {
            ReminderRouter.shared.contentID = id
        }
    }
}
