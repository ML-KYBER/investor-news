import EventKit

struct OwnCalendar {
    static let title = Demo.appName
    static let key = "calendarSyncIdentifier"
    private static let scheme = "hca"
    private static let host = "calendar"

    let store: EKEventStore
    var settings = UserDefaults.standard

    static func key(of event: EKEvent) -> String? {
        guard let url = event.url, url.scheme == scheme, url.host() == host else { return nil }
        return String(url.path().dropFirst()).removingPercentEncoding ?? ""
    }

    static func url(for key: String) -> URL? {
        URL(string: "\(scheme)://\(host)/" + (key.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? key))
    }

    func find() -> EKCalendar? {
        if let identifier = settings.string(forKey: Self.key), let calendar = store.calendar(withIdentifier: identifier) {
            return calendar
        }
        let named = store.calendars(for: .event).filter { $0.title == Self.title && $0.allowsContentModifications }
        guard let calendar = named.first(where: { !ownEvents(in: $0).isEmpty }) else { return nil }
        settings.set(calendar.calendarIdentifier, forKey: Self.key)
        return calendar
    }

    func make(color: CGColor) -> EKCalendar? {
        let iCloud = store.sources.first { $0.sourceType == .calDAV && $0.title == "iCloud" }
        let sources: [EKSource?] = [
            iCloud,
            store.defaultCalendarForNewEvents?.source,
            iCloud == nil ? store.sources.first(where: { $0.sourceType == .local }) : nil
        ]
        for source in sources.compactMap({ $0 }) {
            let calendar = EKCalendar(for: .event, eventStore: store)
            calendar.title = Self.title
            calendar.cgColor = color
            calendar.source = source
            if (try? store.saveCalendar(calendar, commit: true)) != nil {
                settings.set(calendar.calendarIdentifier, forKey: Self.key)
                return calendar
            }
        }
        return nil
    }

    func clear() throws {
        guard let calendar = find() else { return }
        do {
            for event in ownEvents(in: calendar) {
                try store.remove(event, span: .thisEvent, commit: false)
            }
            try store.commit()
        } catch {
            store.reset()
            throw error
        }
    }

    private func ownEvents(in calendar: EKCalendar) -> [EKEvent] {
        let year: TimeInterval = 365 * 86_400
        let predicate = store.predicateForEvents(withStart: .now.addingTimeInterval(-3 * year), end: .now.addingTimeInterval(year), calendars: [calendar])
        return store.events(matching: predicate).filter { Self.key(of: $0) != nil }
    }
}
