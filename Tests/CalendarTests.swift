import EventKit
import Foundation
import Testing
@testable import InvestorNews

private nonisolated final class FakeStore: EKEventStore {
    var held: [EKCalendar] = []
    var dates: [EKEvent] = []
    var refuses = false
    private var pending: [EKEvent] = []
    private var asked: [EKCalendar] = []

    override func calendars(for entityType: EKEntityType) -> [EKCalendar] { held }

    override func calendar(withIdentifier identifier: String) -> EKCalendar? {
        held.first { $0.calendarIdentifier == identifier }
    }

    override func removeCalendar(_ calendar: EKCalendar, commit: Bool) throws {
        held.removeAll { $0 === calendar }
        dates.removeAll { $0.calendar === calendar }
    }

    override func predicateForEvents(withStart startDate: Date, end endDate: Date, calendars: [EKCalendar]?) -> NSPredicate {
        asked = calendars ?? held
        return NSPredicate(value: true)
    }

    override func events(matching predicate: NSPredicate) -> [EKEvent] {
        dates.filter { date in asked.contains { $0 === date.calendar } }
    }

    override func remove(_ event: EKEvent, span: EKSpan, commit: Bool) throws {
        pending.append(event)
    }

    override func commit() throws {
        if refuses { throw CocoaError(.userCancelled) }
        dates.removeAll { date in pending.contains { $0 === date } }
        pending = []
    }

    override func reset() {
        pending = []
    }

    func add(_ title: String) -> EKCalendar {
        let calendar = EKCalendar(for: .event, eventStore: self)
        calendar.title = title
        held.append(calendar)
        return calendar
    }

    func write(_ title: String, in calendar: EKCalendar, url: URL? = nil) {
        let event = EKEvent(eventStore: self)
        event.title = title
        event.calendar = calendar
        event.url = url
        dates.append(event)
    }
}

struct CalendarTests {
    private let store = FakeStore()
    private let settings: UserDefaults
    private var own: OwnCalendar { OwnCalendar(store: store, settings: settings) }

    init() {
        let name = "CalendarTests-" + UUID().uuidString
        settings = UserDefaults(suiteName: name)!
        settings.removePersistentDomain(forName: name)
    }

    @Test func aCalendarIsNotTakenForItsNameAlone() {
        let personal = store.add(OwnCalendar.title)
        store.write("Dentist", in: personal)
        #expect(own.find() == nil)
        settings.set("an id that is gone", forKey: OwnCalendar.key)
        #expect(own.find() == nil)
    }

    @Test func theCalendarWithTheAppsDatesIsFoundAgain() {
        let personal = store.add(OwnCalendar.title)
        store.write("Dentist", in: personal)
        let other = store.add("Work")
        store.write("Copied results", in: other, url: OwnCalendar.url(for: "event-1"))
        let mine = store.add(OwnCalendar.title)
        store.write("Tindvik: Results", in: mine, url: OwnCalendar.url(for: "event-1"))
        settings.set("an id that is gone", forKey: OwnCalendar.key)
        #expect(own.find() === mine)
        #expect(settings.string(forKey: OwnCalendar.key) == mine.calendarIdentifier)
    }

    @Test func turningOffRemovesOnlyTheAppsDates() throws {
        let mine = store.add(OwnCalendar.title)
        settings.set(mine.calendarIdentifier, forKey: OwnCalendar.key)
        store.write("Tindvik: Results", in: mine, url: OwnCalendar.url(for: "event-1"))
        store.write("Dentist", in: mine)
        store.write("Flight", in: mine, url: URL(string: "https://travel.example/calendar/1"))
        store.write("Copied results", in: store.add("Work"), url: OwnCalendar.url(for: "event-1"))
        try own.clear()
        #expect(store.dates.map(\.title) == ["Dentist", "Flight", "Copied results"])
        #expect(store.held.contains { $0 === mine })
        #expect(own.find() === mine)
    }

    @Test func aRefusedRemovalIsReportedAndTakesNothing() {
        let mine = store.add(OwnCalendar.title)
        settings.set(mine.calendarIdentifier, forKey: OwnCalendar.key)
        store.write("Tindvik: Results", in: mine, url: OwnCalendar.url(for: "event-1"))
        store.write("Dentist", in: mine)
        store.refuses = true
        #expect(throws: CocoaError.self) { try own.clear() }
        store.refuses = false
        #expect(store.dates.count == 2)
    }

    @Test(arguments: ["event-42", "pay-Novo-Nordisk/2026-11-12/42", "event-Ørsted og 50 %"])
    func aDateCarriesItsKey(key: String) {
        let calendar = store.add(OwnCalendar.title)
        store.write("Results", in: calendar, url: OwnCalendar.url(for: key))
        #expect(store.dates.first.flatMap(OwnCalendar.key) == key)
    }

    @Test(arguments: [nil, "https://calendar/event-1", "hca://company/event-1"])
    func otherAddressesAreNotTheApps(address: String?) {
        let calendar = store.add(OwnCalendar.title)
        store.write("Dentist", in: calendar, url: address.flatMap(URL.init(string:)))
        #expect(store.dates.first.flatMap(OwnCalendar.key) == nil)
    }
}
