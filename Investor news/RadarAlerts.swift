import BackgroundTasks
import SwiftUI
import UserNotifications

enum RadarAlerts {
    static let key = "radarAlerts"
    static let task = "io.github.ml-kyber.investornews.radar"
    private static let seenKey = "radarAlertsSeen"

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
        await check(notify: false)
        schedule()
        return true
    }

    static func disable() {
        UserDefaults.standard.set(false, forKey: key)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: task)
    }

    static func schedule() {
        guard isOn else { return }
        let request = BGAppRefreshTaskRequest(identifier: task)
        request.earliestBeginDate = .now.addingTimeInterval(20 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func runInBackground() async {
        schedule()
        await check()
    }

    static func check(notify: Bool = true) async {
        guard isOn else { return }
        let companies = Watchlist.stored()
        let slugs = companies.compactMap(\.slug)
        guard !slugs.isEmpty else { return }
        let language = UserDefaults.standard.string(forKey: "language") ?? AppLanguage.preferred.rawValue
        let locale = (AppLanguage(rawValue: language) ?? .danish).locale
        func text(_ value: String.LocalizationValue) -> String {
            String(localized: LocalizedStringResource(value, locale: locale))
        }
        let today = Calendar.current.startOfDay(for: .now)
        async let found = try? InderesAPI.radar(slugs)
        async let calendar = try? InderesAPI.calendarEvents(from: today, through: today)
        let details = await found ?? [:]
        let events = await calendar ?? []
        let stamp = today.formatted(.iso8601.year().month().day())

        var alerts: [RadarAlert] = []
        for company in companies {
            guard let slug = company.slug, let detail = details[slug] else { continue }
            if let change = detail.defaultInstrument?.priceData?.diff1dPercentage, abs(change) >= 5 {
                let value = (abs(change) / 100).formatted(.percent.precision(.fractionLength(1)).locale(locale))
                alerts.append(RadarAlert(id: "move-\(slug)-\(stamp)-\(change > 0 ? "up" : "down")", company: company, subtitle: nil, body: change > 0 ? text("Up \(value) today") : text("Down \(value) today")))
            }
            for announcement in detail.announcements.preferring(language) where announcement.report.createdAt.timeIntervalSinceNow > -86_400 {
                alerts.append(RadarAlert(id: "announcement-\(announcement.id)", company: company, subtitle: text("Company announcement"), body: announcement.report.title))
            }
        }
        for event in events where event.type?.hasSuffix("REPORT") == true {
            guard let slug = event.company?.slug, let company = companies.first(where: { $0.slug == slug }) else { continue }
            alerts.append(RadarAlert(id: "event-\(event.id)", company: company, subtitle: nil, body: text("\(event.event.title(locale: locale)) today")))
        }

        var seen = UserDefaults.standard.dictionary(forKey: seenKey) as? [String: Date] ?? [:]
        seen = seen.filter { $0.value.timeIntervalSinceNow > -8 * 86_400 }
        for alert in alerts where seen[alert.id] == nil {
            seen[alert.id] = .now
            if notify {
                await post(alert)
            }
        }
        UserDefaults.standard.set(seen, forKey: seenKey)
    }

    private struct RadarAlert {
        let id: String
        let company: Company
        let subtitle: String?
        let body: String
    }

    private static func post(_ alert: RadarAlert) async {
        let content = UNMutableNotificationContent()
        content.title = alert.company.name
        if let subtitle = alert.subtitle {
            content.subtitle = subtitle
        }
        content.body = alert.body
        content.sound = .default
        content.threadIdentifier = alert.company.slug ?? "radar"
        content.userInfo = ["radarSlug": alert.company.slug ?? ""]
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: alert.id, content: content, trigger: nil))
    }
}
