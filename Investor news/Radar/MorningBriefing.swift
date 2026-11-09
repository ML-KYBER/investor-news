import BackgroundTasks
import SwiftUI
import UserNotifications

enum MorningBriefing {
    static let key = "morningBriefing"
    static let task = "io.github.ml-kyber.investornews.briefing"

    static var isOn: Bool {
        UserDefaults.standard.bool(forKey: key)
    }

    static func enable() async -> Bool {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .denied:
            return false
        case .notDetermined:
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        default:
            break
        }
        UserDefaults.standard.set(true, forKey: key)
        schedule()
        return true
    }

    static func disable() {
        UserDefaults.standard.set(false, forKey: key)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: task)
    }

    static func schedule(now: Date = .now) {
        guard isOn else { return }
        let request = BGAppRefreshTaskRequest(identifier: task)
        request.earliestBeginDate = nextRun(after: now)
        try? BGTaskScheduler.shared.submit(request)
    }

    static let slots = [(hour: 7, minute: 0), (hour: 17, minute: 30)]

    static func nextRun(after now: Date) -> Date {
        let calendar = Calendar.current
        var day = calendar.startOfDay(for: now)
        for _ in 0..<8 {
            if !TradingDay.isClosed(day) {
                for slot in slots {
                    if let candidate = calendar.date(bySettingHour: slot.hour, minute: slot.minute, second: 0, of: day), candidate > now {
                        return candidate
                    }
                }
            }
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        }
        return day
    }

    static func isPostingTime(now: Date = .now) -> Bool {
        let calendar = Calendar.current
        guard !TradingDay.isClosed(now) else { return false }
        let minutes = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        return (minutes >= 6 * 60 + 30 && minutes < 9 * 60) || (minutes >= 17 * 60 + 15 && minutes < 20 * 60)
    }

    static func runInBackground() async {
        schedule()
        guard isOn else { return }
        let language = UserDefaults.standard.string(forKey: "language") ?? AppLanguage.preferred.rawValue
        let locale = (AppLanguage(rawValue: language) ?? .danish).locale
        let briefing = await withTaskGroup(of: Briefing?.self) { group in
            group.addTask {
                await BriefingStore.shared.buildInBackground(locale: locale)
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(25))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        guard let briefing, isPostingTime(), Calendar.current.isDateInToday(briefing.createdAt), briefing.variant == BriefingVariant.current() else { return }
        await post(briefing, locale: locale)
    }

    private static func post(_ briefing: Briefing, locale: Locale) async {
        var title = briefing.variant.title
        title.locale = locale
        let content = UNMutableNotificationContent()
        content.title = String(localized: title)
        content.body = ([briefing.headline] + briefing.points.prefix(1).map { $0.label + ": " + $0.text }).joined(separator: "\n")
        content.sound = .default
        content.threadIdentifier = "briefing"
        content.userInfo = ["tab": "radar"]
        let stamp = Date.now.formatted(.iso8601.year().month().day())
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "briefing-\(briefing.variant.rawValue)-\(stamp)", content: content, trigger: nil))
    }
}
