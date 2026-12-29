import EventKit
import SwiftUI

@Observable
final class CalendarSync {
    static let shared = CalendarSync()
    static let key = "calendarSync"

    private let store = EKEventStore()
    private var own: OwnCalendar { OwnCalendar(store: store) }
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

    var hasAccess: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    func enable() async -> Bool {
        if !hasAccess {
            guard (try? await store.requestFullAccessToEvents()) == true else { return false }
        }
        guard calendar() != nil else {
            isOn = false
            return false
        }
        isOn = true
        if RadarStore.shared.upcoming.isEmpty {
            await RadarStore.shared.load(Watchlist.shared.slugs)
        } else {
            await sync()
        }
        return true
    }

    func disable() -> Bool {
        isOn = false
        eventCount = 0
        guard hasAccess else { return UserDefaults.standard.string(forKey: OwnCalendar.key) == nil }
        do {
            try own.clear()
            return true
        } catch {
            return false
        }
    }

    func syncIfOn(radarLoaded: Bool = true) async {
        guard isOn, hasAccess else { return }
        await sync(radarLoaded: radarLoaded)
    }

    func sync(radarLoaded: Bool = true) async {
        guard hasAccess, let calendar = calendar() else { return }
        let language = UserDefaults.standard.string(forKey: "language") ?? AppLanguage.preferred.rawValue
        let locale = (AppLanguage(rawValue: language) ?? .danish).locale
        func text(_ value: String.LocalizationValue) -> String {
            String(localized: LocalizedStringResource(value, locale: locale))
        }
        let slugs = Set(Watchlist.shared.slugs)
        let style = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        var wanted: [String: Entry] = [:]
        for event in RadarStore.shared.upcoming {
            guard let company = event.company, let slug = company.slug, slugs.contains(slug), let day = event.event.day else { continue }
            let title = company.name + ": " + event.event.title(locale: locale)
            wanted["event-" + event.id] = Entry(title: title, start: day, end: day, isAllDay: true, notes: text("From Investor news"))
            if event.event.isDividend, let payment = event.event.payment, let amount = event.dividend {
                let money = amount.formatted(.currency(code: event.instrument?.priceData?.tradeCurrency ?? "DKK").locale(locale))
                wanted["pay-" + slug + "/" + day.formatted(style) + "/" + event.id] = Entry(title: company.name + ": " + text("Dividend of \(money) paid"), start: payment, end: payment, isAllDay: true, notes: text("From Investor news"))
            }
        }
        var presentationsLoaded = true
        do {
            let page = try await InderesAPI.presentations(upcoming: true, after: nil)
            for presentation in page.items where SignUps.shared.contains(presentation) && presentation.liveTime > .now {
                wanted["presentation-" + presentation.id] = Entry(title: presentation.title, start: presentation.liveTime, end: presentation.liveTime.addingTimeInterval(3600), isAllDay: false, notes: [text("HCA presentation"), presentation.shareURL?.absoluteString].compactMap { $0 }.joined(separator: "\n"))
            }
        } catch {
            presentationsLoaded = false
        }

        let now = Date.now
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-30 * 86_400), end: now.addingTimeInterval(180 * 86_400), calendars: [calendar])
        var existing: [String: EKEvent] = [:]
        for event in store.events(matching: predicate) {
            guard let key = OwnCalendar.key(of: event) else { continue }
            existing[key] = event
        }
        var changed = false
        for (key, entry) in wanted {
            let event = existing[key] ?? EKEvent(eventStore: store)
            if existing[key] == nil {
                event.calendar = calendar
                event.url = OwnCalendar.url(for: key)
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
        let today = Calendar.current.startOfDay(for: now)
        func keeps(_ key: String, _ event: EKEvent) -> Bool {
            if key.hasPrefix("presentation-") { return !presentationsLoaded }
            if !radarLoaded { return true }
            let parts = key.dropFirst(4).split(separator: "/", maxSplits: 2)
            guard key.hasPrefix("pay-"), parts.count == 3, let exDate = CalendarEvent.day(from: String(parts[1])), let start = event.startDate else { return false }
            return exDate < today && start >= today && slugs.contains(String(parts[0]))
        }
        var kept = 0
        for (key, event) in existing where wanted[key] == nil {
            if keeps(key, event) {
                kept += 1
            } else if (try? store.remove(event, span: .thisEvent, commit: false)) != nil {
                changed = true
            }
        }
        if changed {
            try? store.commit()
        }
        lastSynced = .now
        eventCount = wanted.count + kept
    }

    private func calendar() -> EKCalendar? {
        own.find() ?? own.make(color: UIColor(Color.accentColor).cgColor)
    }
}

struct CalendarSyncButton: View {
    @State private var sync = CalendarSync.shared
    @State private var isDenied = false
    @State private var isFailed = false
    @State private var isLeftBehind = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            isFailed = false
            if sync.isOn {
                withAnimation(.snappy) {
                    isLeftBehind = !sync.disable()
                }
            } else {
                Task {
                    let granted = await sync.enable()
                    withAnimation(.snappy) {
                        isDenied = !granted && !sync.hasAccess
                        isFailed = !granted && sync.hasAccess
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
        .accessibilityHint(Text(isDenied ? "Calendar access is off for the app. Turn it on in Settings." : isFailed ? "The Investor news calendar couldn't be created. Turn on iCloud for Calendar and try again." : "Keeps results, general meetings, dividends and your HCA sign-ups in the Calendar app."))
        .alert("Couldn't add to calendar", isPresented: $isFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The Investor news calendar couldn't be created. Turn on iCloud for Calendar and try again.")
        }
        .alert("Couldn't remove from calendar", isPresented: $isLeftBehind) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The dates are still in the Investor news calendar. Check that the app may use your calendar, then turn it on and off again.")
        }
    }
}
