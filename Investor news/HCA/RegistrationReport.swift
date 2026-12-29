import Foundation

struct Registrant: Identifiable {
    let id: Int
    let answers: [String: String]
    let registeredAt: Date?
    let watchedLive: Bool
    let watchedRecording: Bool
    var watched: ClosedRange<Double>?
}

struct AudiencePoint: Identifiable {
    let minute: Double
    let viewers: Int

    var id: Double { minute }
}

struct DayCount: Identifiable {
    let day: Date
    let count: Int

    var id: Date { day }
}

struct RegistrationReport {
    let fieldTitles: [String]
    let registrants: [Registrant]
    let firstNameTitle: String?
    let lastNameTitle: String?
    let emailTitle: String?
    let companyTitle: String?
    var countryTitle: String?
    var minutes = 0.0

    var watchedLive: Int { registrants.filter(\.watchedLive).count }
    var watchedRecording: Int { registrants.filter(\.watchedRecording).count }
    var attended: Int { registrants.filter { $0.watchedLive || $0.watchedRecording }.count }

    var attendanceRate: Double {
        registrants.isEmpty ? 0 : Double(attended) / Double(registrants.count)
    }

    var perDay: [DayCount] {
        let calendar = Calendar.current
        let days = Dictionary(grouping: registrants.compactMap(\.registeredAt)) { calendar.startOfDay(for: $0) }
        return days.map { DayCount(day: $0.key, count: $0.value.count) }.sorted { $0.day < $1.day }
    }

    var averageMinutes: Double? {
        let times = registrants.compactMap(\.watched).map { $0.upperBound - $0.lowerBound }
        return times.isEmpty ? nil : times.reduce(0, +) / Double(times.count)
    }

    var audience: [AudiencePoint] {
        let times = registrants.compactMap(\.watched)
        guard !times.isEmpty, minutes > 0 else { return [] }
        return (0...30).map { step in
            let minute = minutes * Double(step) / 30
            return AudiencePoint(minute: minute, viewers: times.filter { $0.contains(minute) }.count)
        }
    }

    var companies: [(name: String, count: Int)] {
        counts(companyTitle)
    }

    var countries: [(name: String, count: Int)] {
        counts(countryTitle)
    }

    private func counts(_ title: String?) -> [(name: String, count: Int)] {
        guard let title else { return [] }
        let names = registrants.compactMap { $0.answers[title]?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return Dictionary(grouping: names) { $0 }
            .map { (name: $0.key, count: $0.value.count) }
            .sorted { $0.count == $1.count ? $0.name < $1.name : $0.count > $1.count }
    }

    func name(of registrant: Registrant) -> String {
        let parts = [firstNameTitle, lastNameTitle].compactMap { $0.flatMap { registrant.answers[$0] } }.filter { !$0.isEmpty }
        return parts.isEmpty ? (emailTitle.flatMap { registrant.answers[$0] } ?? "-") : parts.joined(separator: " ")
    }
}
