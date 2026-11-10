import Foundation
import WidgetKit

enum RadarShare {
    static let group = "group.io.github.ml-kyber.investornews"

    struct Payload: Codable {
        struct Point: Codable {
            let label: String
            let text: String
        }

        struct Company: Codable {
            let name: String
            let slug: String
            let logo: String?
        }

        let title: String
        let headline: String?
        let points: [Point]
        let watch: String?
        let createdAt: Date?
        let companies: [Company]
        let unread: Int?
    }

    static func update() {
        guard let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return }
        let language = UserDefaults.standard.string(forKey: "language") ?? AppLanguage.preferred.rawValue
        let locale = (AppLanguage(rawValue: language) ?? .danish).locale
        let briefing = BriefingStore.shared.briefing
        var title = (briefing?.variant ?? BriefingVariant.current()).title
        title.locale = locale
        let companies = Watchlist.shared.companies.compactMap { company in
            company.slug.map { Payload.Company(name: company.name, slug: $0, logo: company.squareLogoUrl?.absoluteString) }
        }
        let payload = Payload(
            title: String(localized: title),
            headline: briefing?.headline,
            points: briefing?.points.map { Payload.Point(label: $0.label, text: $0.text) } ?? [],
            watch: briefing?.watch,
            createdAt: briefing?.createdAt,
            companies: companies,
            unread: RadarInbox.shared.unread
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try? encoder.encode(payload).write(to: folder.appending(path: "radar.json"), options: .atomic)
        WidgetCenter.shared.reloadTimelines(ofKind: "Radar")
    }
}
