import Charts
import SwiftUI

struct CompanyView: View {
    let company: Company
    @Environment(\.locale) private var locale
    @State private var profile: CompanyProfile?
    @State private var history: [PricePoint] = []
    @State private var feeds: CompanyFeeds?
    @State private var error: (any Error)?
    @State private var hasLoaded = false

    private var hero: Presentation? {
        feeds?.presentations.items.filter(\.isLiveOrUpcoming).min { $0.liveTime < $1.liveTime }
    }

    private var isClient: Bool? {
        guard let profile, let feeds, feeds.hasLoaded else { return nil }
        return profile.isClient || feeds.hasHCAContent
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header

                if let hero {
                    HeroCard(presentation: hero)
                }

                if let profile {
                    if let price = profile.price {
                        PriceSection(profile: profile, price: price, history: history)
                    }
                    KeyFigures(profile: profile)
                    AboutSection(profile: profile)
                    UpcomingEvents(events: profile.upcomingEvents, companyName: company.name)
                } else if hasLoaded {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: error.map { Text($0.localizedDescription) })
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                }

                if let feeds {
                    sections(feeds)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await load()
        }
        .task {
            if !hasLoaded {
                await load()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            CompanyAvatar(company: company, size: 60)
            VStack(alignment: .leading, spacing: 6) {
                Text(company.name)
                    .font(.title2.weight(.bold))
                if let listing = profile?.listing {
                    Text(listing)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let isClient {
                    CoverageBadge(isClient: isClient)
                }
            }
        }
    }

    @ViewBuilder
    private func sections(_ feeds: CompanyFeeds) -> some View {
        let day = Date.FormatStyle.dateTime.day().month(.abbreviated).year().locale(locale)

        CompanySection(title: "News", feed: feeds.comments, destination: { ReportTimelinePage(title: "News", feed: feeds.comments) }) { comment in
            NavigationLink {
                ReportDetailView(report: comment, showsImage: false)
            } label: {
                ContentCard(imageURL: nil, title: comment.title, caption: comment.createdAt.formatted(day))
            }
        }

        CompanySection(title: "Presentations", feed: feeds.presentations, hidden: hero.map { [$0.id] } ?? [], destination: { VideoLibrary(title: "Presentations", feed: feeds.presentations, showsCompany: false) }) { presentation in
            NavigationLink {
                PresentationDetailView(presentation: presentation)
            } label: {
                ContentCard(
                    imageURL: presentation.imgUrl,
                    title: presentation.title,
                    caption: presentation.liveTime.formatted(day),
                    isLive: presentation.isLive == true,
                    isSignedUp: SignUps.shared.isUpcoming(presentation)
                )
            }
        }

        CompanySection(title: "Videos", feed: feeds.videos, destination: { VideoLibrary(title: "Videos", feed: feeds.videos, showsCompany: false) }) { video in
            NavigationLink {
                PresentationDetailView(presentation: video)
            } label: {
                ContentCard(imageURL: video.imgUrl, title: video.title, caption: video.liveTime.formatted(day))
            }
        }

        CompanySection(title: "Research", feed: feeds.research, destination: { ResearchLibrary(title: "Research", feed: feeds.research, showsCompany: false) }) { report in
            NavigationLink {
                ReportDetailView(report: report)
            } label: {
                ContentCard(imageURL: report.imgUrl, title: report.title, caption: report.createdAt.formatted(day))
            }
        }

        CompanySection(title: "Announcements", feed: feeds.announcements, destination: { ReportTimelinePage(title: "Announcements", feed: feeds.announcements, symbol: "megaphone") }) { announcement in
            NavigationLink {
                ReportDetailView(report: announcement, showsImage: false)
            } label: {
                ContentCard(imageURL: nil, title: announcement.title, caption: announcement.createdAt.formatted(day))
            }
        }
    }

    private func load() async {
        guard let slug = company.slug else { return }
        let feeds = self.feeds ?? CompanyFeeds(slug: slug, language: locale.language.languageCode?.identifier ?? "da")
        self.feeds = feeds

        async let profileLoad = InderesAPI.companyProfile(slug)
        async let historyLoad = InderesAPI.priceHistory(slug)
        async let contentLoad: Void = feeds.reload()

        do {
            profile = try await profileLoad
            error = nil
        } catch is CancellationError {
        } catch let error as URLError where error.code == .cancelled {
        } catch {
            self.error = error
        }
        if let history = try? await historyLoad {
            self.history = history
        }
        await contentLoad
        hasLoaded = true
    }
}

private struct CompanyFeeds {
    let comments: Feed<Report>
    let presentations: Feed<Presentation>
    let videos: Feed<Presentation>
    let research: Feed<Report>
    let announcements: Feed<Report>

    init(slug: String, language: String) {
        comments = Feed { cursor in try await InderesAPI.companyComments(slug, after: cursor) }
        presentations = Feed { cursor in try await InderesAPI.companyPresentations(slug, after: cursor) }
        videos = Feed { cursor in try await InderesAPI.companyVideos(slug, after: cursor) }
        research = Feed { cursor in try await InderesAPI.companyReports(slug, after: cursor) }
        announcements = Feed { cursor in try await InderesAPI.companyAnnouncements(slug, language: language, after: cursor) }
    }

    var hasLoaded: Bool {
        presentations.hasLoaded && research.hasLoaded
    }

    var hasHCAContent: Bool {
        !presentations.items.isEmpty || !research.items.isEmpty
    }

    func reload() async {
        await withDiscardingTaskGroup { group in
            group.addTask { @MainActor in await comments.reload() }
            group.addTask { @MainActor in await presentations.reload() }
            group.addTask { @MainActor in await videos.reload() }
            group.addTask { @MainActor in await research.reload() }
            group.addTask { @MainActor in await announcements.reload() }
        }
    }
}

private struct CompanySection<Item: Identifiable, Row: View, Destination: View>: View {
    let title: LocalizedStringKey
    let feed: Feed<Item>
    var hidden: [Item.ID] = []
    @ViewBuilder let destination: () -> Destination
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        let items = feed.items.filter { !hidden.contains($0.id) }
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.title3.weight(.bold))
                    Spacer()
                    if items.count > 2 || feed.canLoadMore {
                        NavigationLink {
                            destination()
                        } label: {
                            Text("Show all")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                }
                ForEach(Array(items.prefix(2).enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Divider()
                    }
                    row(item)
                        .buttonStyle(.plain)
                }
            }
            .panel()
        }
    }
}

private struct PriceSection: View {
    let profile: CompanyProfile
    let price: Double
    let history: [PricePoint]
    @Environment(\.locale) private var locale

    private var data: CompanyProfile.Instrument.PriceData? {
        profile.defaultInstrument?.priceData
    }

    private var currency: String {
        data?.tradeCurrency ?? "DKK"
    }

    private var points: [PricePoint] {
        guard let updatedAt = data?.updatedAt, let last = history.last, updatedAt > last.date else { return history }
        return history + [PricePoint(price: price, date: updatedAt)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(price.formatted(.currency(code: currency).precision(.fractionLength(2...4)).locale(locale)))
                    .font(.largeTitle.weight(.bold))
                    .monospacedDigit()
                HStack(spacing: 6) {
                    if let percent = data?.diff1dPercentage {
                        PriceChange(percent: percent, amount: data?.diff1d)
                        Text("today")
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if let updatedAt = data?.updatedAt {
                        let format = Calendar.current.isDateInToday(updatedAt)
                            ? Date.FormatStyle.dateTime.hour().minute().locale(locale)
                            : Date.FormatStyle.dateTime.day().month(.abbreviated).locale(locale)
                        Text("Updated \(updatedAt.formatted(format))")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
            }

            if history.count > 1 {
                PriceChart(points: points, currency: currency)
            }
        }
        .panel()
    }
}

private struct PriceChange: View {
    let percent: Double
    var amount: Double?
    @Environment(\.locale) private var locale

    var body: some View {
        let isUp = percent >= 0
        let change = (percent / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale))
        HStack(spacing: 3) {
            Image(systemName: isUp ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                .font(.caption2)
            if let amount {
                Text("\(amount.formatted(.number.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale))) (\(change))")
            } else {
                Text(change)
            }
        }
        .fontWeight(.semibold)
        .monospacedDigit()
        .foregroundStyle(isUp ? .green : .red)
    }
}

private struct PriceChart: View {
    enum Period: CaseIterable, Identifiable {
        case month, quarter, year, fiveYears, all

        var id: Self { self }

        var title: LocalizedStringKey {
            switch self {
            case .month: "1M"
            case .quarter: "3M"
            case .year: "1Y"
            case .fiveYears: "5Y"
            case .all: "Max"
            }
        }

        func start(before end: Date) -> Date? {
            let calendar = Calendar.current
            switch self {
            case .month: return calendar.date(byAdding: .month, value: -1, to: end)
            case .quarter: return calendar.date(byAdding: .month, value: -3, to: end)
            case .year: return calendar.date(byAdding: .year, value: -1, to: end)
            case .fiveYears: return calendar.date(byAdding: .year, value: -5, to: end)
            case .all: return nil
            }
        }

        var axisFormat: Date.FormatStyle {
            switch self {
            case .month, .quarter: .dateTime.day().month(.abbreviated)
            case .year: .dateTime.month(.abbreviated)
            case .fiveYears, .all: .dateTime.year()
            }
        }
    }

    let points: [PricePoint]
    let currency: String
    @Environment(\.locale) private var locale
    @State private var period = Period.year
    @State private var selectedDate: Date?

    private var visible: [PricePoint] {
        guard let last = points.last else { return [] }
        let slice = period.start(before: last.date).map { start in points.filter { $0.date >= start } } ?? points
        let step = max(1, slice.count / 300)
        var sampled = stride(from: 0, to: slice.count, by: step).map { slice[$0] }
        if let final = slice.last, sampled.last?.date != final.date {
            sampled.append(final)
        }
        return sampled
    }

    var body: some View {
        let visible = visible
        let selected = selectedDate.flatMap { date in
            visible.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        }
        let prices = visible.map(\.price)
        let low = prices.min() ?? 0
        let high = prices.max() ?? 1
        let padding = max((high - low) * 0.08, high * 0.005)

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if let selected {
                    Text(selected.price.formatted(.currency(code: currency).precision(.fractionLength(2...4)).locale(locale)))
                        .fontWeight(.semibold)
                        .monospacedDigit()
                    Text(selected.date.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))
                        .foregroundStyle(.secondary)
                } else if let first = visible.first, let last = visible.last, first.price > 0 {
                    PriceChange(percent: (last.price / first.price - 1) * 100)
                    let since: LocalizedStringKey = "Since \(first.date.formatted(.dateTime.year().locale(locale)))"
                    Text(period == .all ? since : period.summary)
                        .foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)

            Chart {
                ForEach(visible) { point in
                    AreaMark(
                        x: .value("Date", point.date),
                        yStart: .value("Price", low - padding),
                        yEnd: .value("Price", point.price)
                    )
                    .foregroundStyle(LinearGradient(colors: [Color.accentColor.opacity(0.18), Color.accentColor.opacity(0)], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Date", point.date), y: .value("Price", point.price))
                        .foregroundStyle(Color.accentColor)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                if let selected {
                    RuleMark(x: .value("Date", selected.date))
                        .foregroundStyle(.secondary.opacity(0.3))
                    PointMark(x: .value("Date", selected.date), y: .value("Price", selected.price))
                        .foregroundStyle(Color.accentColor)
                        .symbolSize(70)
                }
            }
            .chartYScale(domain: (low - padding)...(high + padding))
            .chartXSelection(value: $selectedDate)
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(.secondary.opacity(0.2))
                    AxisValueLabel()
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: period.axisFormat.locale(locale))
                }
            }
            .frame(height: 220)

            Picker("Period", selection: $period) {
                ForEach(Period.allCases) { period in
                    Text(period.title).tag(period)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}

private extension PriceChart.Period {
    var summary: LocalizedStringKey {
        switch self {
        case .month: "Past month"
        case .quarter: "Past 3 months"
        case .year: "Past year"
        case .fiveYears: "Past 5 years"
        case .all: "Max"
        }
    }
}

private struct KeyFigures: View {
    let profile: CompanyProfile
    @Environment(\.locale) private var locale

    private var figures: [(value: String, label: LocalizedStringKey)] {
        let data = profile.defaultInstrument?.priceData
        let returns = profile.defaultInstrument?.returns
        let currency = data?.tradeCurrency ?? "DKK"
        let compact = FloatingPointFormatStyle<Double>(locale: locale).notation(.compactName).precision(.fractionLength(0...1))
        let price = FloatingPointFormatStyle<Double>(locale: locale).precision(.fractionLength(2...4))
        let change = FloatingPointFormatStyle<Double>.Percent(locale: locale).sign(strategy: .always()).precision(.fractionLength(1))

        var figures: [(value: String, label: LocalizedStringKey)] = []
        if let marketCap = profile.marketData?.marketCap ?? data?.marketCap {
            figures.append((marketCap.formatted(compact), "Market value (\(currency))"))
        }
        if let shares = profile.marketData?.numberOfShares {
            figures.append((Double(shares).formatted(compact), "Shares"))
        }
        if let high = data?.yearHighPrice {
            figures.append((high.formatted(price), "52-week high"))
        }
        if let low = data?.yearLowPrice {
            figures.append((low.formatted(price), "52-week low"))
        }
        if let ytd = returns?.ytd {
            figures.append(((ytd / 100).formatted(change), "Year to date"))
        }
        if let year = returns?.year {
            figures.append(((year / 100).formatted(change), "1 year"))
        }
        return figures
    }

    var body: some View {
        let figures = figures
        if !figures.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("Key figures")
                    .font(.title3.weight(.bold))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(figures.indices, id: \.self) { index in
                        StatTile(value: figures[index].value, label: figures[index].label)
                    }
                }
            }
            .panel()
        }
    }
}

private struct UpcomingEvents: View {
    let events: [CalendarEvent]
    let companyName: String
    @Environment(\.locale) private var locale
    @State private var adding: CalendarEvent?

    var body: some View {
        if !events.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("Upcoming events")
                    .font(.title3.weight(.bold))
                ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                    if index > 0 {
                        Divider()
                    }
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.title(locale: locale))
                                .font(.headline)
                            if let day = event.day {
                                Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(locale)))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if event.day != nil {
                            Button {
                                adding = event
                            } label: {
                                Image(systemName: "calendar.badge.plus")
                            }
                            .buttonStyle(.glass)
                            .buttonBorderShape(.circle)
                            .accessibilityLabel("Add to calendar")
                        }
                    }
                }
            }
            .panel()
            .sheet(item: $adding) { event in
                if let day = event.day {
                    CalendarEventEditor(
                        title: companyName + ": " + event.title(locale: locale),
                        start: day,
                        end: day,
                        url: nil,
                        notes: nil,
                        isAllDay: true
                    )
                    .ignoresSafeArea()
                }
            }
        }
    }
}

private struct AboutSection: View {
    let profile: CompanyProfile
    @Environment(\.locale) private var locale

    var body: some View {
        let description = profile.description?.htmlPlainText ?? ""
        let analysts = (profile.analysts ?? []).map(\.name)
        let owners = Array((profile.topOwners?.holders ?? []).prefix(5))

        if !description.isEmpty || profile.website != nil || !analysts.isEmpty || !owners.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                Text("About")
                    .font(.title3.weight(.bold))

                if !description.isEmpty {
                    Text(description)
                }

                if let website = profile.website {
                    Link(destination: website) {
                        Label("Investor website", systemImage: "globe")
                            .font(.headline)
                    }
                }

                if !analysts.isEmpty {
                    LabeledContent(analysts.count == 1 ? LocalizedStringKey("Analyst") : LocalizedStringKey("Analysts"), value: joined(analysts))
                }

                if !owners.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Largest shareholders")
                            .font(.headline)
                        ForEach(owners.indices, id: \.self) { index in
                            if index > 0 {
                                Divider()
                            }
                            HStack {
                                Text(owners[index].name)
                                Spacer()
                                if let percent = owners[index].capitalPercent {
                                    Text((percent / 100).formatted(.percent.precision(.fractionLength(1)).locale(locale)))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .font(.subheadline)
                        }
                    }
                }
            }
            .panel()
        }
    }

    private func joined(_ names: [String]) -> String {
        let formatter = ListFormatter()
        formatter.locale = locale
        return formatter.string(from: names) ?? ""
    }
}

extension View {
    func panel() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
    }
}
