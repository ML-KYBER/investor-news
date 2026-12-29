import Foundation

struct Registrant: Identifiable {
    let id: Int
    let answers: [String: String]
    let registeredAt: Date?
    let watchedLive: Bool
    let watchedRecording: Bool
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

    var companies: [(name: String, count: Int)] {
        guard let companyTitle else { return [] }
        let names = registrants.compactMap { $0.answers[companyTitle]?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return Dictionary(grouping: names) { $0 }
            .map { (name: $0.key, count: $0.value.count) }
            .sorted { $0.count == $1.count ? $0.name < $1.name : $0.count > $1.count }
    }

    func name(of registrant: Registrant) -> String {
        let parts = [firstNameTitle, lastNameTitle].compactMap { $0.flatMap { registrant.answers[$0] } }.filter { !$0.isEmpty }
        return parts.isEmpty ? (emailTitle.flatMap { registrant.answers[$0] } ?? "-") : parts.joined(separator: " ")
    }
}
