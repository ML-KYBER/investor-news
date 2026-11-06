import SwiftUI
import WidgetKit

struct TodayView: View {
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @State private var day = Calendar.current.startOfDay(for: .now)
    @State private var content = DayContent()
    @State private var isPickingDate = false
    @State private var search = GlobalSearch()
    @State private var calendarEvents: [Date: [MarketEvent]] = [:]
    @State private var headlines: [Headline] = []

    private var interval: DateInterval {
        DateInterval(start: day, end: Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day)
    }

    private var isToday: Bool {
        Calendar.current.isDateInToday(day)
    }

    private var latestDate: Date {
        Calendar.current.date(byAdding: .month, value: 2, to: .now) ?? .now
    }

    private var title: Text {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return Text("Today") }
        if calendar.isDateInYesterday(day) { return Text("Yesterday") }
        if calendar.isDateInTomorrow(day) { return Text("Tomorrow") }
        return Text(day.formatted(.dateTime.day().month(.wide).locale(locale)))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    sections
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(Color(.canvas))
            .searchResults(search)
            .pageTitle(title)
            .expandingSearch(text: $search.query, prompt: "Search companies and content") {
                if !isToday {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Today") {
                            day = Calendar.current.startOfDay(for: .now)
                        }
                    }
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isPickingDate = true
                    } label: {
                        Image(systemName: "calendar")
                    }
                    .accessibilityLabel("Choose date")
                }
            }
            .task(id: search.query) {
                await search.update()
            }
            .sheet(isPresented: $isPickingDate) {
                DatePicker("Date", selection: $day, in: ...latestDate, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .padding()
                    .presentationDetents([.medium])
            }
            .onChange(of: day) {
                let start = Calendar.current.startOfDay(for: day)
                if start != day {
                    day = start
                }
                isPickingDate = false
            }
            .refreshable {
                await refresh()
            }
            .task(id: day) {
                if content.loadedDays.contains(interval.start) {
                    await refresh()
                } else {
                    async let market: Void = loadMarket()
                    await content.load(interval)
                    await market
                }
                while isToday {
                    try? await Task.sleep(for: .seconds(60))
                    if Task.isCancelled { return }
                    await refresh()
                }
            }
            .onChange(of: scenePhase) {
                if scenePhase == .active && isToday {
                    Task { await refresh() }
                }
            }
        }
    }

    private func loadMarket() async {
        let day = day
        if let events = try? await InderesAPI.calendarEvents(on: day) {
            calendarEvents[day] = events
        }
        if Calendar.current.isDateInToday(day) {
            let latest = await MarketNews.latest()
            if !latest.isEmpty {
                headlines = latest
            }
        }
    }

    private func refresh() async {
        await loadMarket()
        let fresh = DayContent()
        await fresh.load(interval)
        guard fresh.error == nil else { return }
        let newest = content.comments.items.first?.id
        content = fresh
        if fresh.comments.items.first?.id != newest {
            WidgetCenter.shared.reloadTimelines(ofKind: "Latest")
        }
    }

    @ViewBuilder
    private var sections: some View {
        let dayPresentations = content.presentations(on: interval)
        let hero = isToday ? dayPresentations.first { $0.isLive == true } ?? dayPresentations.first { $0.liveTime > .now } : nil
        let presentations = dayPresentations.filter { $0.id != hero?.id }
        let episodes = content.morgenbors.items(on: interval)
        let comments = content.comments.items(on: interval)
        let reports = content.reports.items(on: interval)
        let events = calendarEvents[day] ?? []
        let news = isToday ? headlines.filter { Calendar.current.isDateInToday($0.date) } : []

        VStack(alignment: .leading, spacing: 4) {
            Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            if let summary = summary(presentations: dayPresentations.count, hasEpisode: !episodes.isEmpty, events: events) {
                Text(verbatim: summary)
                    .font(.title3.weight(.semibold))
            }
        }
        .padding(.horizontal, 4)

        if let hero {
            HeroCard(presentation: hero)
        }

        if hero == nil && presentations.isEmpty && episodes.isEmpty && comments.isEmpty && reports.isEmpty && events.isEmpty && news.isEmpty {
            Group {
                if let error = content.error, !content.isLoading {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error.localizedDescription))
                } else if content.loadedDays.contains(interval.start) && !content.isLoading {
                    ContentUnavailableView("Nothing published", systemImage: "calendar", description: Text("No HC Andersen Capital content on this day."))
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, minHeight: 300)
        }

        let programme = (presentations + episodes).sorted { $0.liveTime < $1.liveTime }
        if !programme.isEmpty {
            let episodeIDs = Set(episodes.map(\.id))
            TodayCard(title: isToday ? "Today's programme" : "Programme") {
                DividedRows(items: programme) { presentation in
                    NavigationLink {
                        PresentationDetailView(presentation: presentation)
                    } label: {
                        ProgrammeRow(presentation: presentation, isEpisode: episodeIDs.contains(presentation.id))
                    }
                    .buttonStyle(.plain)
                }
            }
        }

        CalendarSection(events: events, isToday: isToday, presentations: dayPresentations)

        NewsSection(items: (comments.map(NewsItem.hca) + news.map(NewsItem.external)).sorted { ($0.date, $1.rank) > ($1.date, $0.rank) })

        if !reports.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Research")
                Shelf(fraction: 2) {
                    ForEach(reports) { report in
                        NavigationLink {
                            ReportDetailView(report: report)
                        } label: {
                            ReportTile(report: report)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.top, 8)
        }
    }

    private func summary(presentations: Int, hasEpisode: Bool, events: [MarketEvent]) -> String? {
        let listed = events.filter { $0.company != nil }
        let reports = listed.filter { EventGroup(type: $0.type) == .reports }.count
        let meetings = listed.filter { EventGroup(type: $0.type) == .meetings }.count
        var parts: [String] = []
        if presentations > 0 {
            parts.append(String(localized: LocalizedStringResource("\(presentations) presentations", locale: locale)))
        }
        if reports > 0 {
            parts.append(String(localized: LocalizedStringResource("\(reports) reports", locale: locale)))
        }
        if meetings > 0 {
            parts.append(String(localized: LocalizedStringResource("\(meetings) general meetings", locale: locale)))
        }
        if hasEpisode {
            parts.append("Morgenbørs")
        }
        guard !parts.isEmpty else { return nil }
        let formatter = ListFormatter()
        formatter.locale = locale
        return formatter.string(from: parts)
    }
}

@Observable
private final class DayContent {
    let upcoming = Backlog(ascending: true, date: { (presentation: Presentation) in presentation.liveTime }) { cursor in
        try await InderesAPI.presentations(upcoming: true, after: cursor)
    }
    let past = Backlog(date: { (presentation: Presentation) in presentation.liveTime }) { cursor in
        try await InderesAPI.presentations(upcoming: false, after: cursor)
    }
    let morgenbors = Backlog(date: { (episode: Presentation) in episode.liveTime }) { cursor in
        try await InderesAPI.morgenborsEpisodes(after: cursor)
    }
    let comments = Backlog(date: { (comment: Report) in comment.createdAt }) { cursor in
        try await InderesAPI.comments(after: cursor)
    }
    let reports = Backlog(date: { (report: Report) in report.createdAt }) { cursor in
        try await InderesAPI.reports(after: cursor)
    }
    private(set) var isLoading = false
    private(set) var loadedDays: Set<Date> = []
    private(set) var error: (any Error)?

    func load(_ day: DateInterval) async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let upcomingLoad: Void = upcoming.load(through: day)
            async let pastLoad: Void = past.load(through: day)
            async let morgenborsLoad: Void = morgenbors.load(through: day)
            async let commentsLoad: Void = comments.load(through: day)
            async let reportsLoad: Void = reports.load(through: day)
            _ = try await (upcomingLoad, pastLoad, morgenborsLoad, commentsLoad, reportsLoad)
            error = nil
            loadedDays.insert(day.start)
        } catch is CancellationError {
        } catch let error as URLError where error.code == .cancelled {
        } catch {
            self.error = error
        }
    }

    func presentations(on day: DateInterval) -> [Presentation] {
        var seen = Set<String>()
        return (past.items(on: day) + upcoming.items(on: day))
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.liveTime < $1.liveTime }
    }
}

private struct CalendarSection: View {
    let events: [MarketEvent]
    let isToday: Bool
    let presentations: [Presentation]

    var body: some View {
        let listed = events.filter { $0.company != nil }.clientsFirst
        if !listed.isEmpty {
            let groups = EventGroup.allCases.compactMap { group -> (group: EventGroup, count: Int)? in
                let count = listed.filter { EventGroup(type: $0.type) == group }.count
                return count == 0 ? nil : (group: group, count: count)
            }
            TodayCard(title: isToday ? "Today's stock calendar" : "Stock calendar", showsAll: listed.count > 5) {
                DayCalendarPage(events: listed)
            } content: {
                VStack(alignment: .leading, spacing: 16) {
                    if listed.count > 3 {
                        LazyVGrid(columns: Browse.columns, spacing: 10) {
                            ForEach(groups, id: \.group) { entry in
                                EventCountTile(group: entry.group, count: entry.count, isTinted: true)
                            }
                        }
                    }
                    DividedRows(items: Array(listed.prefix(5))) { event in
                        if EventGroup(type: event.type) == .dividends {
                            DividendRow(event: event)
                        } else {
                            CalendarDayRow(event: event, webcast: presentations.webcast(for: event))
                        }
                    }
                }
            }
        }
    }
}

private struct NewsSection: View {
    let items: [NewsItem]
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""
    @AppStorage(NewsTopic.hiddenKey) private var hiddenTopics = ""
    @Environment(\.selectTab) private var selectTab

    var body: some View {
        let shown = NewsItem.visible(items, hiddenSources: hiddenSources, hiddenTopics: hiddenTopics)
        let top = NewsItem.topStories(shown, count: 4)
        if !items.isEmpty {
            TodayCard(title: "Top stories", showsAll: true, onShowAll: { selectTab(.news) }) {
                EmptyView()
            } content: {
                if shown.isEmpty {
                    Text("No news matches your filter")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    NewsPreview(items: top)
                }
            }
        }
    }
}

private struct MoversCard: View {
    let title: LocalizedStringKey
    let movers: [Mover]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(movers) { mover in
                if let company = mover.company, company.slug != nil {
                    NavigationLink {
                        CompanyView(company: company.company)
                    } label: {
                        row(mover, company: company.company)
                    }
                    .buttonStyle(.plain)
                } else {
                    row(mover, company: nil)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel()
    }

    private func row(_ mover: Mover, company: Company?) -> some View {
        HStack(spacing: 8) {
            if let company {
                CompanyAvatar(company: company, size: 26)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: company?.name ?? mover.name.trimmingCharacters(in: .whitespaces))
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                if let change = mover.priceData?.diff1dPercentage {
                    PercentChange(percent: change)
                        .font(.caption)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}

private struct TodayCard<Content: View, Destination: View>: View {
    let title: LocalizedStringKey
    var showsAll = false
    var onShowAll: (() -> Void)?
    @ViewBuilder let destination: () -> Destination
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.title3.weight(.bold))
                Spacer()
                if showsAll {
                    if let onShowAll {
                        Button(action: onShowAll) {
                            Text("Show all")
                                .font(.subheadline.weight(.semibold))
                        }
                    } else {
                        NavigationLink {
                            destination()
                        } label: {
                            Text("Show all")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                }
            }
            content()
        }
        .panel()
    }
}

extension TodayCard where Destination == EmptyView {
    init(title: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, showsAll: false, destination: { EmptyView() }, content: content)
    }
}

struct DividedRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Divider()
                }
                row(item)
            }
        }
    }
}

private struct ProgrammeRow: View {
    let presentation: Presentation
    let isEpisode: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            TimeTile(date: presentation.liveTime, isLive: presentation.isLive == true)
            Group {
                if isEpisode {
                    Image("MorgenborsCover")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 44, height: 44)
                        .clipShape(.rect(cornerRadius: 11))
                } else if let company = presentation.company {
                    CompanyAvatar(company: company, size: 44)
                } else {
                    Image(systemName: "tv")
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 11))
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(presentation.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                status
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }

    @ViewBuilder
    private var status: some View {
        if presentation.isLive == true {
            LiveBadge()
        } else if isEpisode {
            Text(verbatim: "Morgenbørs")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if SignUps.shared.isUpcoming(presentation) {
            SignedUpBadge()
        } else if presentation.liveTime > .now {
            Text("Starts in \(Text(presentation.liveTime, style: .relative))")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Label("Recording", systemImage: "play.rectangle")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct TimeTile: View {
    let date: Date
    let isLive: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let isPast = !isLive && date <= .now
        let color: Color = isLive ? .red : .accentColor
        Text(verbatim: date.formatted(.dateTime.hour().minute().locale(locale)))
            .font(.subheadline.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(isPast ? AnyShapeStyle(.secondary) : AnyShapeStyle(color))
            .frame(width: 58, height: 44)
            .background(isPast ? AnyShapeStyle(.quaternary.opacity(0.5)) : AnyShapeStyle(color.opacity(0.12)), in: .rect(cornerRadius: 12))
    }
}

#Preview {
    TodayView()
}
