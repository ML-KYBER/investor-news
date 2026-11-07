import EventKit
import SwiftUI

@Observable
final class CalendarSync {
    static let shared = CalendarSync()
    static let key = "calendarSync"
    private static let calendarKey = "calendarSyncIdentifier"
    private static let scheme = "hca"
    private static let host = "calendar"

    private let store = EKEventStore()
    var isOn: Bool { didSet { UserDefaults.standard.set(isOn, forKey: Self.key) } }
    private(set) var lastSynced: Date?
    private(set) var eventCount = 0

    private struct Entry: Equatable {
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let notes: String?
    }

    init() {
        isOn = UserDefaults.standard.bool(forKey: Self.key)
    }

    static var isDenied: Bool {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .denied, .restricted, .writeOnly: true
        default: false
        }
    }

    private var hasAccess: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    func enable() async -> Bool {
        if !hasAccess {
            guard (try? await store.requestFullAccessToEvents()) == true else { return false }
        }
        isOn = true
        if RadarStore.shared.upcoming.isEmpty {
            await RadarStore.shared.load(Watchlist.shared.slugs)
        }
        await sync()
        return true
    }

    func disable() {
        isOn = false
        guard let identifier = UserDefaults.standard.string(forKey: Self.calendarKey), let calendar = store.calendar(withIdentifier: identifier) else { return }
        try? store.removeCalendar(calendar, commit: true)
        UserDefaults.standard.removeObject(forKey: Self.calendarKey)
        eventCount = 0
    }

    func syncIfOn() async {
        guard isOn, hasAccess else { return }
        await sync()
    }

    func sync() async {
        guard hasAccess, let calendar = calendar() else { return }
        let language = UserDefaults.standard.string(forKey: "language") ?? AppLanguage.preferred.rawValue
        let locale = (AppLanguage(rawValue: language) ?? .danish).locale
        func text(_ value: String.LocalizationValue) -> String {
            String(localized: LocalizedStringResource(value, locale: locale))
        }
        let slugs = Set(Watchlist.shared.slugs)
        var wanted: [String: Entry] = [:]
        for event in RadarStore.shared.upcoming {
            guard let company = event.company, let slug = company.slug, slugs.contains(slug), let day = event.event.day else { continue }
            let title = company.name + ": " + event.event.title(locale: locale)
            wanted["event-" + event.id] = Entry(title: title, start: day, end: day, isAllDay: true, notes: text("From Investor news"))
            if event.event.isDividend, let payment = event.event.payment, let amount = event.dividend {
                let money = amount.formatted(.currency(code: event.instrument?.priceData?.tradeCurrency ?? "DKK").locale(locale))
                wanted["pay-" + event.id] = Entry(title: company.name + ": " + text("Dividend of \(money) paid"), start: payment, end: payment, isAllDay: true, notes: text("From Investor news"))
            }
        }
        if let page = try? await InderesAPI.presentations(upcoming: true, after: nil) {
            for presentation in page.items where SignUps.shared.contains(presentation) && presentation.liveTime > .now {
                wanted["presentation-" + presentation.id] = Entry(title: presentation.title, start: presentation.liveTime, end: presentation.liveTime.addingTimeInterval(3600), isAllDay: false, notes: [text("HCA presentation"), presentation.shareURL?.absoluteString].compactMap { $0 }.joined(separator: "\n"))
            }
        }

        let now = Date.now
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-30 * 86_400), end: now.addingTimeInterval(180 * 86_400), calendars: [calendar])
        var existing: [String: EKEvent] = [:]
        for event in store.events(matching: predicate) {
            guard let url = event.url, url.scheme == Self.scheme, url.host() == Self.host else { continue }
            existing[String(url.path().dropFirst()).removingPercentEncoding ?? ""] = event
        }
        var changed = false
        for (key, entry) in wanted {
            let event = existing[key] ?? EKEvent(eventStore: store)
            if existing[key] == nil {
                event.calendar = calendar
                event.url = URL(string: "\(Self.scheme)://\(Self.host)/" + (key.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? key))
            }
            let current = Entry(title: event.title ?? "", start: event.startDate ?? .distantPast, end: event.endDate ?? .distantPast, isAllDay: event.isAllDay, notes: event.notes)
            guard existing[key] == nil || current != entry else { continue }
            event.title = entry.title
            event.startDate = entry.start
            event.endDate = entry.end
            event.isAllDay = entry.isAllDay
            event.notes = entry.notes
            if (try? store.save(event, span: .thisEvent, commit: false)) != nil {
                changed = true
            }
        }
        for (key, event) in existing where wanted[key] == nil {
            if (try? store.remove(event, span: .thisEvent, commit: false)) != nil {
                changed = true
            }
        }
        if changed {
            try? store.commit()
        }
        lastSynced = .now
        eventCount = wanted.count
    }

    private func calendar() -> EKCalendar? {
        if let identifier = UserDefaults.standard.string(forKey: Self.calendarKey), let calendar = store.calendar(withIdentifier: identifier) {
            return calendar
        }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = "Investor news"
        calendar.cgColor = UIColor(Color.accentColor).cgColor
        guard let source = store.defaultCalendarForNewEvents?.source ?? store.sources.first(where: { $0.sourceType == .calDAV }) ?? store.sources.first(where: { $0.sourceType == .local }) else { return nil }
        calendar.source = source
        guard (try? store.saveCalendar(calendar, commit: true)) != nil else { return nil }
        UserDefaults.standard.set(calendar.calendarIdentifier, forKey: Self.calendarKey)
        return calendar
    }
}

struct CalendarSyncButton: View {
    @State private var sync = CalendarSync.shared
    @State private var isDenied = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            if sync.isOn {
                withAnimation(.snappy) {
                    sync.disable()
                }
            } else {
                Task {
                    let granted = await sync.enable()
                    withAnimation(.snappy) {
                        isDenied = !granted
                    }
                    if !granted, let url = URL(string: UIApplication.openSettingsURLString), CalendarSync.isDenied {
                        openURL(url)
                    }
                }
            }
        } label: {
            Label(sync.isOn ? "In your calendar" : "Add to calendar", systemImage: sync.isOn ? "checkmark" : "calendar.badge.plus")
                .font(.subheadline.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityHint(Text(isDenied ? "Calendar access is off for the app. Turn it on in Settings." : "Keeps results, general meetings, dividends and your HCA sign-ups in the Calendar app."))
    }
}
