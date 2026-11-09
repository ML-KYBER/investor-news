import SwiftUI

struct SeasonEvent: Identifiable, Decodable {
    struct Instrument: Decodable {
        struct PriceData: Decodable {
            let lastPrice: Double?
            let diff1dPercentage: Double?
        }

        let symbol: String?
        let priceData: PriceData?
        let company: CompanySummary?
    }

    let id: String
    let date: String
    let type: String?
    let period: String?
    let marketReaction: Double?
    let instrument: Instrument?
    let relatedAnalystComment: Report?

    var event: CalendarEvent {
        CalendarEvent(date: date, type: type, period: period)
    }

    var day: Date? {
        event.day
    }

    var company: CompanySummary? {
        instrument?.company
    }

    var reaction: Double? {
        marketReaction.map { $0 * 100 }
    }
}

extension InderesAPI {
    static func seasonEvents(from start: Date, through end: Date) async throws -> [SeasonEvent] {
        let style = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        let query = """
            query($after: String, $filter: CalendarEventFilter) {
              calendarEvents(first: 30, after: $after, filter: $filter) {
                pageInfo { hasNextPage endCursor }
                edges { node { id date type period marketReaction instrument { symbol priceData { lastPrice diff1dPercentage } company { id name slug squareLogoUrl isCoveredBy } } relatedAnalystComment { ... on Content { id title createdAt imgUrl htmlBody authors { name slug } publishers { name } companies { name slug squareLogoUrl } } } } }
              }
            }
            """
        var items: [SeasonEvent] = []
        var cursor: String?
        for _ in 0..<14 {
            let variables = SeasonVariables(after: cursor, filter: .init(regions: ["DENMARK"], date_gte: start.formatted(style), date_lte: end.formatted(style), type: ["INTERIM_REPORT", "ANNUAL_REPORT"]))
            let payload: SeasonPayload = try await send(query: query, variables: variables)
            let page = payload.calendarEvents.page
            items += page.items
            guard let next = page.nextCursor else { break }
            cursor = next
        }
        var seen = Set<String>()
        return items.filter { seen.insert($0.id).inserted && $0.company != nil }
    }
}

private struct SeasonVariables: Encodable {
    struct Filter: Encodable {
        let regions: [String]
        let date_gte: String
        let date_lte: String
        let type: [String]
    }

    let after: String?
    let filter: Filter
}

private struct SeasonPayload: Decodable {
    let calendarEvents: InderesAPI.Connection<SeasonEvent>
}

@Observable
final class SeasonStore {
    static let shared = SeasonStore()

    private(set) var events: [SeasonEvent] = []
    private(set) var hasLoaded = false
    private var loadedAt: Date?

    func load(force: Bool = false) async {
        if !force, let loadedAt, loadedAt > .now.addingTimeInterval(-300) { return }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let start = calendar.date(byAdding: .day, value: -42, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 35, to: today) ?? today
        if let value = try? await InderesAPI.seasonEvents(from: start, through: end) {
            events = value
            loadedAt = .now
        }
        hasLoaded = true
    }

    var period: String? {
        let today = Calendar.current.startOfDay(for: .now)
        let near = events.filter { event in
            guard let day = event.day else { return false }
            return abs(day.timeIntervalSince(today)) < 30 * 86_400
        }
        return Dictionary(grouping: near.compactMap(\.period)) { $0 }.max { $0.value.count < $1.value.count }?.key
    }

    var periodLabel: String? {
        guard let period else { return nil }
        let parts = period.split(separator: "-")
        if parts.count == 2, parts[1].hasPrefix("Q") {
            return "\(parts[1]) \(parts[0])"
        }
        return period
    }
}

enum SeasonFilter: String, CaseIterable, Identifiable {
    case all, c25, clients, watchlist

    var id: String { rawValue }

    var title: Text {
        switch self {
        case .all: Text("All")
        case .c25: Text(verbatim: "C25")
        case .clients: Text("HCA clients")
        case .watchlist: Text("Your stocks")
        }
    }
}

struct ResultsSeasonView: View {
    @State private var store = SeasonStore.shared
    @State private var desk = MarketDesk.shared
    @State private var watchlist = Watchlist.shared
    @State private var filter = SeasonFilter.all
    @State private var showsGainers = true
    @Environment(\.locale) private var locale

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let events = filtered(store.events)
        let todays = events.filter { $0.day.map { calendar.isDate($0, inSameDayAs: today) } == true }
        let reported = events.filter { ($0.day ?? .distantFuture) < today }
        let upcoming = events.filter { ($0.day ?? .distantPast) > today }
        let reacted = reported.filter { $0.reaction != nil }
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(SeasonFilter.allCases) { entry in
                            Chip(title: entry.title, isOn: filter == entry) {
                                withAnimation(.snappy) {
                                    filter = entry
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()

                if store.hasLoaded || !store.events.isEmpty {
                    summary(reported: reported.count + todays.count, total: events.count, reacted: reacted, next: upcoming)

                    if !todays.isEmpty {
                        section(Text("Today"), events: todays)
                    }

                    if reacted.count > 1 {
                        reactions(reacted)
                    }

                    if !upcoming.isEmpty {
                        days(Text("Coming up"), events: upcoming, newestFirst: false)
                    }

                    if !reported.isEmpty {
                        days(Text("Reported"), events: reported, newestFirst: true)
                    }

                    if events.isEmpty {
                        Text("No results in this period.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }

                    Text("Reaction is the share's move on the report day. Reports from the last six weeks and the next five, from Inderes.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Results season"))
        .refreshable {
            await store.load(force: true)
            await desk.reloadStocks()
        }
        .task {
            await store.load()
            if desk.stocks.isEmpty {
                await desk.reloadStocks()
            }
            await desk.loadGroup(.c25)
        }
    }

    private func filtered(_ events: [SeasonEvent]) -> [SeasonEvent] {
        switch filter {
        case .all:
            return events
        case .c25:
            let symbols = Set((desk.stocks(in: .c25) ?? []).compactMap(\.symbol))
            return events.filter { $0.instrument?.symbol.map { symbols.contains($0) } ?? false }
        case .clients:
            return events.filter { $0.company?.isClient == true }
        case .watchlist:
            return events.filter { watchlist.contains($0.company?.slug) }
        }
    }

    private func summary(reported: Int, total: Int, reacted: [SeasonEvent], next: [SeasonEvent]) -> some View {
        let changes = reacted.compactMap(\.reaction)
        let up = changes.filter { $0 > 0 }.count
        let down = changes.filter { $0 < 0 }.count
        let average = changes.isEmpty ? nil : changes.reduce(0, +) / Double(changes.count)
        let first = next.sorted { ($0.day ?? .distantFuture) < ($1.day ?? .distantFuture) }
        let nextDay = first.first?.day
        let nextNames = first.filter { $0.day == nextDay }.compactMap(\.company?.name)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: store.periodLabel ?? "")
                    .font(.system(.title, design: .rounded).weight(.bold))
                Spacer(minLength: 8)
                Text("\(reported) of \(total) reported")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: Double(reported), total: Double(max(total, 1)))
                .tint(.accentColor)
            HStack(spacing: 14) {
                Label("\(up) rose", systemImage: "arrow.up")
                    .foregroundStyle(.green)
                Label("\(down) fell", systemImage: "arrow.down")
                    .foregroundStyle(.red)
                Spacer(minLength: 8)
                if let average {
                    Text("Average \(CompanyFormat.percent(average, locale: locale, signed: true))")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            if let nextDay, !nextNames.isEmpty {
                Divider()
                Label {
                    Text("Next: \(list(nextNames)) \(Browse.dayInline(nextDay, locale: locale))")
                } icon: {
                    Image(systemName: "calendar")
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
        .panel()
    }

    private func reactions(_ reacted: [SeasonEvent]) -> some View {
        let sorted = reacted.sorted { ($0.reaction ?? 0) > ($1.reaction ?? 0) }
        let list = showsGainers ? Array(sorted.filter { ($0.reaction ?? 0) > 0 }.prefix(6)) : Array(sorted.reversed().filter { ($0.reaction ?? 0) < 0 }.prefix(6))
        let scale = list.map { abs($0.reaction ?? 0) }.max() ?? 0
        return VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Biggest reactions")
            Picker("Reactions", selection: $showsGainers) {
                Text("Rose most").tag(true)
                Text("Fell most").tag(false)
            }
            .pickerStyle(.segmented)
            if !list.isEmpty {
                BarRows(items: list) { event in
                    let change = event.reaction ?? 0
                    ReactionRow(event: event)
                        .modifier(DataBar(ratio: scale > 0 ? abs(change) / scale : 0, color: change >= 0 ? .green : .red))
                }
            }
        }
    }

    private func section(_ title: Text, events: [SeasonEvent]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            title
                .font(.title3.weight(.bold))
                .padding(.horizontal, 4)
            rows(events)
        }
    }

    private func days(_ title: Text, events: [SeasonEvent], newestFirst: Bool) -> some View {
        let grouped = Dictionary(grouping: events) { $0.day ?? .distantPast }
        let keys = grouped.keys.sorted { newestFirst ? $0 > $1 : $0 < $1 }
        return VStack(alignment: .leading, spacing: 14) {
            title
                .font(.title3.weight(.bold))
                .padding(.horizontal, 4)
            ForEach(keys, id: \.self) { day in
                VStack(alignment: .leading, spacing: 10) {
                    GroupHeading(title: Text(verbatim: heading(day)))
                    rows(grouped[day] ?? [])
                }
            }
        }
    }

    private func rows(_ events: [SeasonEvent]) -> some View {
        let sorted = events.sorted { a, b in
            if (a.company?.isClient == true) != (b.company?.isClient == true) {
                return a.company?.isClient == true
            }
            return (a.company?.name ?? "").localizedCaseInsensitiveCompare(b.company?.name ?? "") == .orderedAscending
        }
        return VStack(spacing: 12) {
            ForEach(Array(sorted.enumerated()), id: \.element.id) { index, event in
                if index > 0 {
                    Divider()
                }
                SeasonRow(event: event, change: change(for: event), webcast: webcast(for: event))
            }
        }
        .panel()
    }

    private func change(for event: SeasonEvent) -> Double? {
        if let day = event.day, Calendar.current.isDateInToday(day), let slug = event.company?.slug {
            return desk.stocks.first { $0.company?.slug == slug }?.dayChange ?? event.reaction
        }
        return event.reaction
    }

    private func webcast(for event: SeasonEvent) -> Presentation? {
        guard let slug = event.company?.slug, let day = event.day else { return nil }
        return desk.presentations.first { presentation in
            Calendar.current.isDate(presentation.liveTime, inSameDayAs: day) && presentation.companies?.contains { $0.slug == slug } == true
        }
    }

    private func heading(_ day: Date) -> String {
        let text = day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private func list(_ names: [String]) -> String {
        var shown = Array(names.prefix(3))
        if names.count > 3 {
            shown.append(String(localized: LocalizedStringResource("\(names.count - 3) more", locale: locale)))
        }
        let formatter = ListFormatter()
        formatter.locale = locale
        return formatter.string(from: shown) ?? shown.joined(separator: ", ")
    }
}

private struct ReactionRow: View {
    let event: SeasonEvent
    @Environment(\.locale) private var locale

    var body: some View {
        if let summary = event.company {
            NavigationLink {
                CompanyView(company: summary.company)
            } label: {
                HStack(spacing: 12) {
                    CompanyAvatar(company: summary.company, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: summary.name)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if let day = event.day {
                            Text(verbatim: Browse.dayInline(day, locale: locale))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let reaction = event.reaction {
                        PercentChange(percent: reaction)
                            .font(.subheadline)
                    }
                }
                .padding(.vertical, 4)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct SeasonRow: View {
    let event: SeasonEvent
    let change: Double?
    let webcast: Presentation?
    @Environment(\.locale) private var locale

    var body: some View {
        if let summary = event.company {
            VStack(alignment: .leading, spacing: 8) {
                NavigationLink {
                    CompanyView(company: summary.company)
                } label: {
                    HStack(spacing: 12) {
                        CompanyAvatar(company: summary.company, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(verbatim: summary.name)
                                    .font(.headline)
                                    .lineLimit(1)
                                if summary.isClient {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.caption)
                                        .foregroundStyle(.tint)
                                        .accessibilityLabel(Text("HCA client"))
                                }
                            }
                            Text(verbatim: caption)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if let change {
                            PercentChange(percent: change)
                                .font(.subheadline)
                        }
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if let comment = event.relatedAnalystComment {
                    NavigationLink {
                        ReportDetailView(report: comment, showsImage: false)
                    } label: {
                        link(Text(verbatim: comment.title), symbol: "text.bubble.fill")
                    }
                    .buttonStyle(.plain)
                }
                if let webcast {
                    NavigationLink {
                        PresentationDetailView(presentation: webcast)
                    } label: {
                        link(webcast.hasTranscript ? Text("Presentation and transcript") : Text("Presentation"), symbol: "play.rectangle.fill")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var caption: String {
        let kind = event.type == "ANNUAL_REPORT" ? String(localized: LocalizedStringResource("Annual report", locale: locale)) : String(localized: LocalizedStringResource("Interim report", locale: locale))
        return [event.event.periodLabel, kind].compactMap { $0 }.joined(separator: ", ")
    }

    private func link(_ title: Text, symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .font(.caption)
            title
                .font(.caption.weight(.semibold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.tint)
        .padding(.leading, 48)
        .contentShape(.rect)
    }
}
