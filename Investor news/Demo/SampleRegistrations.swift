import Foundation

enum SampleRegistrations {
    private static let firstNames = ["Alma", "Birk", "Clara", "Ebbe", "Freja", "Gorm", "Hedda", "Ivar", "Karla", "Linus", "Maja", "Otto", "Runa", "Sander", "Tilde", "Viggo"]
    private static let lastNames = ["Agerlund", "Birkmose", "Dalvang", "Egelykke", "Fjordhøj", "Granly", "Havnlund", "Klintvang", "Lyngdal", "Møllehave", "Norddal", "Skovlyst"]
    private static let companies = ["Private investor", "Private investor", "Private investor", "Asset manager", "Pension fund", "Family office", "Bank", "Press", "Student"]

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
        let title = String(localized: LocalizedStringResource("Sample presentation", locale: locale))
        return Presentation(id: Demo.samplePrefix + "statistics", title: title, imgUrl: nil, liveTime: presentation.liveTime, isLive: false, videoEmbedUrl: nil, htmlBody: nil, publishers: nil, companies: nil, pageUrl: nil)
    }

    static func report(eventID: String, liveTime: Date) -> RegistrationReport {
        var generator = Generator(state: eventID.utf8.reduce(5381) { $0 &* 33 &+ UInt64($1) })
        let hasStarted = liveTime < .now
        let end = min(liveTime, .now)
        let registrants = (0..<Int.random(in: 48...96, using: &generator)).map { index -> Registrant in
            let first = firstNames.randomElement(using: &generator) ?? ""
            let last = lastNames.randomElement(using: &generator) ?? ""
            let daysBefore = 14 * pow(Double.random(in: 0...1, using: &generator), 2)
            let watchedLive = hasStarted && Double.random(in: 0...1, using: &generator) < 0.55
            let watchedRecording = hasStarted && Double.random(in: 0...1, using: &generator) < 0.3
            return Registrant(
                id: index,
                answers: [
                    "First name": first,
                    "Last name": last,
                    "Email": "guest\(index + 1)@example.com",
                    "Company": companies.randomElement(using: &generator) ?? "",
                ],
                registeredAt: end.addingTimeInterval(-daysBefore * 86400),
                watchedLive: watchedLive,
                watchedRecording: watchedRecording
            )
        }
        .sorted { ($0.registeredAt ?? .distantPast) > ($1.registeredAt ?? .distantPast) }
        return RegistrationReport(
            fieldTitles: ["First name", "Last name", "Email", "Company"],
            registrants: registrants,
            firstNameTitle: "First name",
            lastNameTitle: "Last name",
            emailTitle: "Email",
            companyTitle: "Company"
        )
    }
}
