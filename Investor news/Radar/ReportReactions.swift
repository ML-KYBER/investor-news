import SwiftUI

struct ReportReactions {
    let events: [CalendarEvent]

    var count: Int {
        events.count
    }

    var averageMove: Double? {
        let moves = events.compactMap(\.marketReaction).map { abs($0) * 100 }
        guard !moves.isEmpty else { return nil }
        return moves.reduce(0, +) / Double(moves.count)
    }

    var last: CalendarEvent? {
        events.last
    }

    func line(locale: Locale) -> String? {
        guard count >= 2, let averageMove else { return nil }
        let L = Localizer(locale: locale)
        return L("Last \(count) reports moved the share ±\(L.percent(averageMove)) on the day")
    }
}

@Observable
final class ReactionStore {
    static let shared = ReactionStore()

    private(set) var reactions: [String: ReportReactions] = [:]
    private var loadedAt: [String: Date] = [:]
    private var running: [String: Task<ReportReactions?, Never>] = [:]

    func load(slug: String, instrument: Int) async -> ReportReactions? {
        if let at = loadedAt[slug], at.timeIntervalSinceNow > -6 * 3600, let known = reactions[slug] {
            return known
        }
        if let task = running[slug] {
            return await task.value
        }
        let task = Task { try? await InderesAPI.reportReactions(instrument: instrument) }
        running[slug] = task
        let result = await task.value
        running[slug] = nil
        if let result {
            reactions[slug] = result
            loadedAt[slug] = .now
        }
        return result
    }
}

extension InderesAPI {
    static func reportReactions(instrument: Int) async throws -> ReportReactions {
        let style = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .year, value: -3, to: .now) ?? .now
        let yesterday = calendar.date(byAdding: .day, value: -1, to: .now) ?? .now
        let query = """
            query($filter: CalendarEventFilter) {
              calendarEvents(first: 20, filter: $filter) { edges { node { date type period marketReaction } } }
            }
            """
        let filter = ReactionsVariables.Filter(instrumentInsref: instrument, date_gte: start.formatted(style), date_lte: yesterday.formatted(style), type: ["INTERIM_REPORT", "ANNUAL_REPORT"])
        let payload: ReactionsPayload = try await send(query: query, variables: ReactionsVariables(filter: filter))
        let events = payload.calendarEvents.edges.map(\.node).filter { $0.marketReaction != nil }.sorted { $0.date < $1.date }
        return ReportReactions(events: events)
    }
}

private struct ReactionsVariables: Encodable {
    struct Filter: Encodable {
        let instrumentInsref: Int
        let date_gte: String
        let date_lte: String
        let type: [String]
    }

    let filter: Filter
}

private struct ReactionsPayload: Decodable {
    let calendarEvents: InderesAPI.Connection<CalendarEvent>
}

struct ReactionCard: View {
    let profile: CompanyProfile
    let slug: String?
    @State private var store = ReactionStore.shared
    @Environment(\.locale) private var locale

    var body: some View {
        if let slug, let reactions = store.reactions[slug], reactions.count >= 2, let average = reactions.averageMove {
            let L = Localizer(locale: locale)
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Results days")
                VStack(alignment: .leading, spacing: 16) {
                    Text(verbatim: sentence(reactions, average: average, L: L))
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(reactions.events.suffix(8)) { event in
                            let move = (event.marketReaction ?? 0) * 100
                            VStack(spacing: 4) {
                                Text(verbatim: L.signed(move))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(move >= 0 ? Color.green : Color.red)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(move >= 0 ? Color.green : Color.red)
                                    .frame(height: max(6, min(56, abs(move) * 2.8)))
                                Text(verbatim: event.periodLabel ?? "")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: sentence(reactions, average: average, L: L)))
                }
                .panel()
            }
        }
    }

    private func sentence(_ reactions: ReportReactions, average: Double, L: Localizer) -> String {
        var parts: [String] = []
        if let next = profile.upcomingEvents.first(where: { $0.type?.hasSuffix("REPORT") == true }), let day = next.day {
            parts.append(L("Next report \(L.day(day).lowercased())."))
        }
        parts.append(L("The last \(reactions.count) reports moved the share ±\(L.percent(average)) on the day on average."))
        if let last = reactions.last, let move = last.marketReaction {
            parts.append(L("Last time \(L.signed(move * 100)) (\(last.periodLabel ?? "")).") )
        }
        return parts.joined(separator: " ")
    }
}
