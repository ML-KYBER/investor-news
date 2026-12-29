import Foundation

enum SampleRegistrations {
    private static let firstNames = ["Alma", "Birk", "Clara", "Ebbe", "Freja", "Gorm", "Hedda", "Ivar", "Karla", "Linus", "Maja", "Otto", "Runa", "Sander", "Tilde", "Viggo", "Aino", "Elsa", "Eskil", "Signe"]
    private static let lastNames = ["Agerlund", "Birkmose", "Dalvang", "Egelykke", "Fjordhøj", "Granly", "Havnlund", "Klintvang", "Lyngdal", "Møllehave", "Norddal", "Skovlyst", "Tangmose", "Vestergran"]
    private static let companies = weighted([("Private investor", 9), ("Asset manager", 4), ("Pension fund", 2), ("Family office", 2), ("Bank", 2), ("Press", 1), ("Student", 1)])
    private static let countries = weighted([("DK", 26), ("SE", 5), ("NO", 3), ("FI", 2), ("GB", 2), ("DE", 1), ("NL", 1)])

    private static func weighted(_ entries: [(String, Int)]) -> [String] {
        entries.flatMap { Array(repeating: $0.0, count: $0.1) }
    }

    private struct Generator: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var value = state
            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }
    }

    static func presentation(for presentation: Presentation, locale: Locale) -> Presentation {
        if presentation.isSample {
            return presentation
        }
        let title = String(localized: LocalizedStringResource("Sample presentation", locale: locale))
        return Presentation(id: Demo.samplePrefix + "statistics", title: title, imgUrl: nil, liveTime: presentation.liveTime, isLive: false, videoEmbedUrl: nil, htmlBody: nil, publishers: nil, companies: nil, pageUrl: nil)
    }

    static func report(eventID: String, liveTime: Date) -> RegistrationReport {
        var generator = Generator(state: eventID.utf8.reduce(5381) { $0 &* 33 &+ UInt64($1) })
        let hasStarted = liveTime < .now
        let end = min(liveTime, .now)
        let minutes = eventID == SampleEvents.recordingID ? SampleTranscript.duration / 60 : 45
        var people = firstNames.flatMap { first in lastNames.map { (first: first, last: $0) } }
        people.shuffle(using: &generator)
        let count = hasStarted ? Int.random(in: 150...190, using: &generator) : Int.random(in: 64...110, using: &generator)
        let registrants = people.prefix(count).enumerated().map { index, person -> Registrant in
            let watchedLive = hasStarted && Double.random(in: 0...1, using: &generator) < 0.58
            let watchedRecording = hasStarted && Double.random(in: 0...1, using: &generator) < 0.27
            let joined = max(0, Double.random(in: -0.12...0.12, using: &generator)) * minutes
            let stayed = Double.random(in: 0...1, using: &generator) < 0.62 ? 1 : Double.random(in: 0.35...1, using: &generator)
            return Registrant(
                id: index,
                answers: [
                    "First name": person.first,
                    "Last name": person.last,
                    "Email": "guest\(index + 1)@example.com",
                    "Company": companies.randomElement(using: &generator) ?? "",
                    "Country": countries.randomElement(using: &generator) ?? "",
                ],
                registeredAt: end.addingTimeInterval(-daysBefore(using: &generator) * 86400),
                watchedLive: watchedLive,
                watchedRecording: watchedRecording,
                watched: watchedLive ? joined...max(joined, stayed * minutes) : nil
            )
        }
        .sorted { ($0.registeredAt ?? .distantPast) > ($1.registeredAt ?? .distantPast) }
        return RegistrationReport(
            fieldTitles: ["First name", "Last name", "Email", "Company", "Country"],
            registrants: registrants,
            firstNameTitle: "First name",
            lastNameTitle: "Last name",
            emailTitle: "Email",
            companyTitle: "Company",
            countryTitle: "Country",
            minutes: minutes
        )
    }

    private static func daysBefore(using generator: inout Generator) -> Double {
        let share = Double.random(in: 0...1, using: &generator)
        let spread = Double.random(in: 0...1, using: &generator)
        if share < 0.3 { return 18 + spread * 2 }
        if share < 0.5 { return 6.5 + spread * 1.5 }
        if share < 0.75 { return 21 * spread }
        return 2.5 * spread * spread
    }
}
