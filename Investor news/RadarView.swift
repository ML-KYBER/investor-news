import SwiftUI

struct RadarView: View {
    @State private var watchlist = Watchlist.shared
    @State private var desk = MarketDesk.shared
    @State private var news = NewsStore.shared
    @State private var radar = RadarStore.shared
    @State private var isAdding = false
    @State private var isPaneOnScreen = true
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase

    private var language: String {
        locale.language.languageCode?.identifier ?? "da"
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        BriefingPane {
                            withAnimation(.smooth) {
                                proxy.scrollTo("radar-content", anchor: .top)
                            }
                        }
                        .containerRelativeFrame(.vertical)
                        LazyVStack(alignment: .leading, spacing: 36) {
                            if watchlist.companies.isEmpty {
                                RadarIntro {
                                    isAdding = true
                                }
                            } else {
                                WatchlistSection()
                                AskRadarField()
                                UniverseSection()
                                RadarFeedSection()
                                RadarUpcomingSection()
                            }
                            RadarAlertsCard()
                        }
                        .padding(.horizontal)
                        .padding(.top, 24)
                        .padding(.bottom, 12)
                        .id("radar-content")
                    }
                }
                .scrollTargetBehavior(PaneSnap())
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.contentInsets.top < geometry.containerSize.height * 0.6
                } action: { _, isTop in
                    isPaneOnScreen = isTop
                }
            }
            .background(Color(.canvas))
            .refreshable {
                await refresh(force: true)
            }
            .pageTitle(Text(verbatim: "Radar"))
            .toolbarColorScheme(isPaneOnScreen ? .dark : nil, for: .navigationBar)
            .searchPage {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isAdding = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(Text("Add companies"))
                }
            }
            .task(id: watchlist.slugs) {
                await refresh(force: false)
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    if scenePhase == .active {
                        await desk.refreshLive(language: language)
                    }
                }
            }
            .sheet(isPresented: $isAdding) {
                CompanyPicker()
            }
        }
        .environment(desk)
    }

    private func refresh(force: Bool) async {
        async let deskLoad: Void = loadDesk(force: force)
        async let newsLoad: Void = loadNews(force: force)
        async let radarLoad: Void = loadRadar(force: force)
        async let inderesSync: Void = syncInderes(force: force)
        _ = await (deskLoad, newsLoad, radarLoad, inderesSync)
    }

    private func syncInderes(force: Bool) async {
        if force {
            await InderesAccount.shared.sync()
        } else {
            await InderesAccount.shared.syncIfStale()
        }
    }

    private func loadDesk(force: Bool) async {
        if !desk.hasLoaded {
            await desk.load(language: language)
        } else if force {
            await desk.refreshLive(language: language)
        }
    }

    private func loadNews(force: Bool) async {
        if force {
            await news.refresh(country: .denmark, hiddenSources: UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? "")
        } else {
            await news.refreshIfStale()
        }
    }

    private func loadRadar(force: Bool) async {
        if force {
            await radar.load(watchlist.slugs)
        } else {
            await radar.loadIfStale(watchlist.slugs)
        }
    }
}

private struct RadarIntro: View {
    let add: () -> Void
    @Environment(MarketDesk.self) private var desk
    @State private var watchlist = Watchlist.shared
    @State private var inderes = InderesAccount.shared
    @State private var isLoggingIn = false

    var body: some View {
        let suggestions = MediaBarometer.stocks(desk.stocks).values
            .sorted { ($0.priceData?.marketCap ?? 0) > ($1.priceData?.marketCap ?? 0) }
            .prefix(10)
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.largeTitle)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 6) {
                Text("Build your radar")
                    .font(.title2.weight(.bold))
                Text("Follow the companies you care about. The Radar gathers their moves and why, company announcements, media coverage, HCA's posts, insider trades and upcoming dates in one place.")
                    .foregroundStyle(.secondary)
            }
            if !suggestions.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Array(suggestions)) { stock in
                            if let company = stock.company {
                                let summary = company.summary.company
                                Chip(title: Text(verbatim: stock.title), symbol: watchlist.contains(summary.slug) ? "checkmark" : "plus", isOn: watchlist.contains(summary.slug)) {
                                    withAnimation(.snappy) {
                                        watchlist.toggle(summary)
                                    }
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
            Button(action: add) {
                Label("Find companies", systemImage: "magnifyingglass")
                    .font(.headline)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent)
            if !inderes.isLoggedIn {
                Divider()
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .font(.title3)
                        .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Do you already follow companies on Inderes? Log in, and they join your radar.")
                            .font(.subheadline)
                        Button("Log in with Inderes") {
                            isLoggingIn = true
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }
            } else if let problem = inderes.problem {
                Text(problem.message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if inderes.following.isEmpty, !inderes.isSyncing {
                Text("You don't follow any companies on Inderes yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .panel()
        .sheet(isPresented: $isLoggingIn) {
            InderesLoginView()
        }
    }
}

private struct WatchlistSection: View {
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared
    @State private var inderes = InderesAccount.shared
    @Environment(MarketDesk.self) private var desk

    var body: some View {
        let stocks = MediaBarometer.stocks(desk.stocks)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your stocks")
                    .font(.title3.weight(.bold))
                Spacer()
                NavigationLink {
                    WatchlistEditor()
                } label: {
                    Text("Edit")
                        .font(.subheadline.weight(.semibold))
                }
            }
            .padding(.horizontal, 4)
            WatchlistVerdict(stocks: stocks)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(watchlist.companies.enumerated()), id: \.element.id) { index, company in
                    if index > 0 {
                        Divider()
                    }
                    RadarStockRow(company: company, stock: company.slug.flatMap { stocks[$0] }, detail: company.slug.flatMap { radar.details[$0] })
                }
            }
            .panel()
            if inderes.isLoggedIn {
                Text("Companies you follow on Inderes join your radar automatically.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }
}

private struct RadarStockRow: View {
    let company: Company
    let stock: DanishStock?
    let detail: RadarCompany?
    @Environment(\.locale) private var locale
    @Environment(MarketDesk.self) private var desk
    @State private var news = NewsStore.shared

    var body: some View {
        let change = stock?.priceData?.diff1dPercentage ?? detail?.defaultInstrument?.priceData?.diff1dPercentage
        let price = stock?.priceData?.lastPrice ?? detail?.defaultInstrument?.priceData?.lastPrice
        let currency = stock?.currency ?? detail?.defaultInstrument?.priceData?.tradeCurrency ?? "DKK"
        let reason = company.slug.flatMap { slug in
            MoveExplanation.make(slug: slug, change: change, sector: stock?.sector, announcements: detail?.announcements ?? [], desk: desk, news: news).reason
        }
        NavigationLink {
            CompanyView(company: company)
        } label: {
            HStack(spacing: 12) {
                CompanyAvatar(company: company, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: company.name)
                        .font(.headline)
                        .lineLimit(1)
                    if let reason {
                        MoveHint(reason: reason)
                    } else if let price {
                        Text(price.formatted(.currency(code: currency).locale(locale)))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    if let change {
                        PercentChange(percent: change)
                            .font(.subheadline)
                    }
                    if reason != nil, let price {
                        Text(price.formatted(.currency(code: currency).locale(locale)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct RadarEvent: Identifiable {
    enum Kind {
        case announcement(Announcement)
        case media(Headline)
        case hca(Report)
        case insider(InsiderTrade)
        case short(holder: String, percent: Double)
    }

    let id: String
    let company: Company
    let date: Date
    let hasTime: Bool
    let kind: Kind

    static func events(watchlist: Watchlist, radar: RadarStore, desk: MarketDesk, news: NewsStore, language: String, now: Date = .now) -> [RadarEvent] {
        let weekAgo = now.addingTimeInterval(-7 * 86_400)
        var events: [RadarEvent] = []
        for company in watchlist.companies {
            guard let slug = company.slug else { continue }
            let own = ((radar.details[slug]?.announcements ?? []) + desk.announcements.filter { $0.report.companies?.contains { $0.slug == slug } == true }).preferring(language)
            for announcement in own where announcement.report.createdAt > weekAgo {
                events.append(RadarEvent(id: "a-" + announcement.id, company: company, date: announcement.report.createdAt, hasTime: true, kind: .announcement(announcement)))
            }
            var stories = Set<Int>()
            for headline in news.danish where headline.date > weekAgo && headline.companies.contains(slug) {
                if let story = headline.story, !stories.insert(story).inserted {
                    continue
                }
                events.append(RadarEvent(id: "m-" + slug + headline.url.absoluteString, company: company, date: headline.date, hasTime: true, kind: .media(headline)))
            }
            for post in news.comments.items where post.createdAt > weekAgo && post.companies?.contains(where: { $0.slug == slug }) == true {
                events.append(RadarEvent(id: "h-" + slug + post.id, company: company, date: post.createdAt, hasTime: true, kind: .hca(post)))
            }
            for trade in radar.details[slug]?.insiderTrades ?? [] {
                guard let day = trade.day, day > weekAgo else { continue }
                events.append(RadarEvent(id: "i-" + trade.id, company: company, date: day, hasTime: false, kind: .insider(trade)))
            }
            for shorted in desk.shorts where shorted.company?.slug == slug {
                for position in shorted.positions {
                    guard let day = position.day, day > weekAgo else { continue }
                    events.append(RadarEvent(id: "s-" + slug + position.id, company: company, date: day, hasTime: false, kind: .short(holder: position.positionHolder, percent: position.netShortPercent)))
                }
            }
        }
        return events.sorted { $0.date > $1.date }
    }
}

private struct RadarFeedSection: View {
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared
    @State private var news = NewsStore.shared
    @Environment(MarketDesk.self) private var desk
    @Environment(\.locale) private var locale

    var body: some View {
        let events = RadarEvent.events(watchlist: watchlist, radar: radar, desk: desk, news: news, language: locale.language.languageCode?.identifier ?? "da")
        let shown = Array(events.filter { Calendar.current.isDateInToday($0.date) }.prefix(8))
        VStack(alignment: .leading, spacing: 14) {
            if events.count > shown.count {
                SectionTitle(title: "On your radar") {
                    RadarFeedPage(events: events)
                }
            } else {
                SectionTitle(title: "On your radar")
            }
            if shown.isEmpty {
                Text(events.isEmpty ? "Nothing new about your companies in the last week." : "Nothing new about your companies today.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .panel()
            } else {
                RadarTimeline(events: shown)
            }
        }
    }
}

private struct RadarTimeline: View {
    let events: [RadarEvent]
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(Browse.groups(events, by: .day, date: \.date), id: \.start) { group in
                VStack(alignment: .leading, spacing: 12) {
                    GroupHeading(title: Text(verbatim: Browse.day(group.start, locale: locale)))
                    DividedRows(items: group.items) { event in
                        RadarEventRow(event: event)
                    }
                    .panel()
                }
            }
        }
    }
}

private struct RadarFeedPage: View {
    let events: [RadarEvent]

    var body: some View {
        ScrollView {
            RadarTimeline(events: events)
                .padding(.horizontal)
                .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("On your radar"))
    }
}

private struct RadarEventRow: View {
    let event: RadarEvent
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            destination
        } label: {
            HStack(alignment: .top, spacing: 12) {
                CompanyAvatar(company: event.company, size: 36)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: symbol)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 18, height: 18)
                            .background(tint, in: .circle)
                            .overlay(Circle().strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 2))
                            .offset(x: 5, y: 5)
                    }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: event.company.name)
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                        label
                        if event.hasTime {
                            Text(verbatim: event.date.formatted(.dateTime.hour().minute().locale(locale)))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    Text(verbatim: title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if case .media(let headline) = event.kind, headline.outlets.count > 1 {
                        Coverage(item: .external(headline))
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var destination: some View {
        switch event.kind {
        case .announcement(let announcement):
            ReportDetailView(report: announcement.report, showsImage: false)
        case .media(let headline):
            ArticleView(headline: headline)
        case .hca(let post):
            ReportDetailView(report: post, showsImage: false)
        case .insider, .short:
            CompanyView(company: event.company)
        }
    }

    private var label: Text {
        switch event.kind {
        case .announcement(let announcement):
            announcement.kind.map { Text($0.title) } ?? Text("Company announcement")
        case .media(let headline):
            Text(verbatim: headline.source)
        case .hca:
            Text(verbatim: "HCA")
        case .insider:
            Text("Insider trade")
        case .short:
            Text("Short position")
        }
    }

    private var title: String {
        switch event.kind {
        case .announcement(let announcement):
            return announcement.report.title
        case .media(let headline):
            return headline.title
        case .hca(let post):
            return post.title
        case .insider(let trade):
            let who = trade.role.map { resolve($0) } ?? trade.insider ?? ""
            let volume = (trade.volume ?? 0).formatted(.number.precision(.fractionLength(0)).locale(locale))
            return String(localized: LocalizedStringResource("\(who): \(resolve(trade.kind)), \(volume) shares", locale: locale))
        case .short(let holder, let percent):
            let value = (percent / 100).formatted(.percent.precision(.fractionLength(2)).locale(locale))
            return String(localized: LocalizedStringResource("\(holder) holds \(value) short", locale: locale))
        }
    }

    private func resolve(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }

    private var symbol: String {
        switch event.kind {
        case .announcement(let announcement): announcement.kind?.symbol ?? "megaphone.fill"
        case .media: "newspaper.fill"
        case .hca: "text.bubble.fill"
        case .insider(let trade): trade.isBuy ? "arrow.up" : trade.isSell ? "arrow.down" : "person.fill"
        case .short: "chart.line.downtrend.xyaxis"
        }
    }

    private var tint: Color {
        switch event.kind {
        case .announcement: .accentColor
        case .media: .orange
        case .hca: .accentColor
        case .insider(let trade): trade.isBuy ? .green : trade.isSell ? .red : .gray
        case .short: .purple
        }
    }
}

private struct RadarUpcomingSection: View {
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared

    var body: some View {
        let slugs = Set(watchlist.slugs)
        let today = Calendar.current.startOfDay(for: .now)
        let events = radar.upcoming
            .filter { event in event.company?.slug.map(slugs.contains) == true && (event.event.day ?? .distantPast) >= today }
            .sorted { ($0.event.day ?? .distantFuture) < ($1.event.day ?? .distantFuture) }
        if !events.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Upcoming")
                DividedRows(items: Array(events.prefix(6))) { event in
                    UpcomingRow(event: event)
                }
                .panel()
            }
        }
    }
}

private struct UpcomingRow: View {
    let event: MarketEvent
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            if let company = event.company {
                CompanyView(company: company.company)
            }
        } label: {
            HStack(spacing: 14) {
                if let day = event.event.day {
                    VStack(spacing: 0) {
                        Text(verbatim: day.formatted(.dateTime.weekday(.abbreviated).locale(locale)))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tint)
                        Text(verbatim: day.formatted(.dateTime.day().locale(locale)))
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                        Text(verbatim: day.formatted(.dateTime.month(.abbreviated).locale(locale)))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: 48)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: event.company?.name ?? "")
                        .font(.headline)
                        .lineLimit(1)
                    Text(verbatim: event.event.title(locale: locale))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if let dividend = event.dividend {
                        Text(verbatim: dividend.formatted(.currency(code: event.instrument?.priceData?.tradeCurrency ?? "DKK").locale(locale)))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct RadarAlertsCard: View {
    @AppStorage(RadarAlerts.key) private var isOn = false
    @State private var isDenied = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { isOn }, set: { value in
                Task {
                    await change(to: value)
                }
            })) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Alerts", systemImage: "bell.badge")
                        .font(.body.weight(.semibold))
                    Text("Get a notification when one of your stocks moves 5 % or more, publishes a company announcement or reports results. They arrive when iOS gives the app time, so they can be a few minutes late.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if isDenied {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Text("Notifications are off for the app. Turn them on in Settings.")
                        .font(.footnote.weight(.semibold))
                        .multilineTextAlignment(.leading)
                }
            }
        }
        .panel()
    }

    private func change(to value: Bool) async {
        if value {
            let granted = await RadarAlerts.enable()
            isOn = granted
            isDenied = !granted
        } else {
            RadarAlerts.disable()
            isOn = false
        }
    }
}

private struct PaneSnap: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let height = context.containerSize.height
        let y = target.rect.origin.y
        guard height > 0, y > 0, y < height else { return }
        let down = context.velocity.dy > 0 || (context.velocity.dy == 0 && y > height * 0.4)
        target.rect.origin.y = down ? height : 0
    }
}

private struct WatchlistVerdict: View {
    let stocks: [String: DanishStock]
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared
    @Environment(MarketDesk.self) private var desk
    @Environment(\.locale) private var locale

    private struct Verdict {
        let text: String
        let moves: [FactMove]
        let symbol: String
        let tint: Color
    }

    var body: some View {
        if let verdict = verdict() {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: verdict.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(verdict.tint)
                Text(FactStyle.styled(verdict.text, names: [], moves: verdict.moves))
                    .font(.subheadline)
            }
            .padding(.horizontal, 4)
        }
    }

    private func verdict() -> Verdict? {
        let changes = watchlist.companies.compactMap { company -> Double? in
            guard let slug = company.slug else { return nil }
            return stocks[slug]?.priceData?.diff1dPercentage ?? radar.details[slug]?.defaultInstrument?.priceData?.diff1dPercentage
        }
        guard changes.count >= 2 else { return nil }
        let L = Localizer(locale: locale)
        let up = changes.filter { $0 > 0 }.count
        let down = changes.filter { $0 < 0 }.count
        let average = changes.reduce(0, +) / Double(changes.count)
        let averageText = L.signed(average)
        var moves = [FactMove(text: averageText, value: average)]
        let text: String
        if let index = desk.indexes.first(where: { $0.symbol == "OMXC25" })?.priceData?.diff1dprc {
            let indexText = L.signed(index)
            moves.append(FactMove(text: indexText, value: index))
            text = L("\(up) up and \(down) down today, \(averageText) on average against C25 \(indexText)")
        } else {
            text = L("\(up) up and \(down) down today, \(averageText) on average")
        }
        let symbol = up > down ? "arrow.up.circle.fill" : down > up ? "arrow.down.circle.fill" : "circle.lefthalf.filled"
        let tint: Color = up > down ? .green : down > up ? .red : .secondary
        return Verdict(text: text, moves: moves, symbol: symbol, tint: tint)
    }
}

private struct UniverseSection: View {
    @State private var watchlist = Watchlist.shared
    @Environment(MarketDesk.self) private var desk

    private struct Group: Identifiable {
        let sector: String
        let companies: [Company]
        let change: Double?

        var id: String { sector }
    }

    var body: some View {
        let groups = groups()
        if !groups.isEmpty {
            let total = groups.reduce(0) { $0 + $1.companies.count }
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Your universe")
                BarRows(items: groups) { group in
                    NavigationLink {
                        SectorView(sector: group.sector)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(LocalizedStringKey(group.sector))
                                    .font(.headline)
                                    .lineLimit(1)
                                HStack(spacing: -6) {
                                    ForEach(group.companies.prefix(5)) { company in
                                        CompanyAvatar(company: company, size: 22)
                                            .overlay(Circle().strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 1.5))
                                    }
                                }
                            }
                            Spacer(minLength: 8)
                            if let change = group.change {
                                PercentChange(percent: change)
                                    .font(.subheadline)
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .modifier(DataBar(ratio: Double(group.companies.count) / Double(max(total, 1)), color: .accentColor))
                }
                Text("Your \(total) companies across \(groups.count) sectors. The sector move covers all Danish stocks in the sector.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func groups() -> [Group] {
        let stocks = MediaBarometer.stocks(desk.stocks)
        let sectors = Dictionary(SectorSummary.make(from: desk.stocks).map { ($0.name, $0.change) }, uniquingKeysWith: { first, _ in first })
        var grouped: [String: [Company]] = [:]
        for company in watchlist.companies {
            guard let slug = company.slug, let sector = stocks[slug]?.sector else { continue }
            grouped[sector, default: []].append(company)
        }
        return grouped.map { Group(sector: $0.key, companies: $0.value, change: sectors[$0.key]) }
            .sorted { ($0.companies.count, $1.sector) > ($1.companies.count, $0.sector) }
    }
}

private struct AskRadarField: View {
    @State private var isAsking = false
    @Environment(\.locale) private var locale

    var body: some View {
        if OnDeviceAI.isAvailable(locale: locale) {
            Button {
                isAsking = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "apple.intelligence")
                        .foregroundStyle(.tint)
                    Text("Ask about your stocks, the market or HCA")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .font(.subheadline)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(Color(.secondarySystemGroupedBackground), in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $isAsking) {
                AskRadarSheet(company: nil)
            }
        }
    }
}

struct CompanyPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var desk = MarketDesk.shared
    @State private var watchlist = Watchlist.shared
    @State private var query = ""

    var body: some View {
        let stocks = MediaBarometer.stocks(desk.stocks).values.sorted { ($0.priceData?.marketCap ?? 0) > ($1.priceData?.marketCap ?? 0) }
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        let matches = trimmed.isEmpty ? Array(stocks.prefix(40)) : stocks.filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
        let clients = trimmed.isEmpty ? desk.clients.sorted { $0.title.localizedCompare($1.title) == .orderedAscending } : []
        let listTitle: LocalizedStringKey = trimmed.isEmpty ? "Largest companies" : "Companies"
        NavigationStack {
            List {
                if !clients.isEmpty {
                    Section("HCA clients") {
                        ForEach(clients) { stock in
                            PickerRow(stock: stock)
                        }
                    }
                }
                Section(listTitle) {
                    ForEach(matches) { stock in
                        PickerRow(stock: stock)
                    }
                }
            }
            .overlay {
                if stocks.isEmpty {
                    ProgressView()
                } else if matches.isEmpty && !trimmed.isEmpty {
                    ContentUnavailableView.search(text: trimmed)
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search companies"))
            .navigationTitle(Text("Add companies"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        dismiss()
                    }
                }
            }
            .task {
                if !desk.hasLoaded {
                    await desk.load(language: locale.language.languageCode?.identifier ?? "da")
                }
            }
        }
    }
}

private struct PickerRow: View {
    let stock: DanishStock
    @State private var watchlist = Watchlist.shared

    var body: some View {
        if let company = stock.company?.summary.company {
            let isFollowing = watchlist.contains(company.slug)
            Button {
                withAnimation(.snappy) {
                    watchlist.toggle(company)
                }
            } label: {
                HStack(spacing: 12) {
                    CompanyAvatar(company: company, size: 32)
                    Text(verbatim: stock.title)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Image(systemName: isFollowing ? "checkmark.circle.fill" : "plus.circle")
                        .font(.title3)
                        .foregroundStyle(isFollowing ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .contentTransition(.symbolEffect(.replace))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: isFollowing)
        }
    }
}

private struct WatchlistEditor: View {
    @State private var watchlist = Watchlist.shared

    var body: some View {
        List {
            ForEach(watchlist.companies) { company in
                HStack(spacing: 12) {
                    CompanyAvatar(company: company, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: company.name)
                            .lineLimit(1)
                        if company.slug.map(watchlist.fromInderes.contains) == true {
                            Text("From Inderes")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .onDelete { offsets in
                watchlist.remove(atOffsets: offsets)
            }
            .onMove { source, destination in
                watchlist.move(fromOffsets: source, toOffset: destination)
            }
        }
        .environment(\.editMode, .constant(.active))
        .overlay {
            if watchlist.companies.isEmpty {
                ContentUnavailableView("No companies yet", systemImage: "dot.radiowaves.left.and.right")
            }
        }
        .pageTitle(Text("Your stocks"))
    }
}

extension Company: Identifiable {
    var id: String {
        slug ?? name
    }
}
