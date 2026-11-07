import SwiftUI

struct RadarView: View {
    @State private var watchlist = Watchlist.shared
    @State private var desk = MarketDesk.shared
    @State private var news = NewsStore.shared
    @State private var radar = RadarStore.shared
    @State private var isAdding = false
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase

    private var language: String {
        locale.language.languageCode?.identifier ?? "da"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                    VStack(spacing: 0) {
                        RadarPane()
                            .containerRelativeFrame(.vertical) { length, _ in
                            length - 24
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 12)
                        LazyVStack(alignment: .leading, spacing: 36) {
                            if !watchlist.companies.isEmpty {
                                WatchlistSection()
                                UniverseSection()
                                RadarFeedSection()
                                RadarUpcomingSection()
                            }
                            RadarAlertsCard()
                        }
                        .padding(.horizontal)
                        .padding(.top, 12)
                        .padding(.bottom, 12)
                }
            }
            .scrollTargetBehavior(PaneSnap())
            .background(Color(.canvas))
            .refreshable {
                await refresh(force: true)
            }
            .pageTitle(Text(verbatim: "Radar"))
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

struct FollowInvite: View {
    let find: () -> Void
    let logIn: () -> Void
    @Environment(MarketDesk.self) private var desk
    @State private var inderes = InderesAccount.shared

    var body: some View {
        let companies = MediaBarometer.stocks(desk.stocks).values
            .sorted { ($0.priceData?.marketCap ?? 0) > ($1.priceData?.marketCap ?? 0) }
            .compactMap { $0.company?.summary.company }
            .prefix(RadarScope.spots.count)
        VStack(alignment: .leading, spacing: 0) {
            RadarScope(companies: Array(companies))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text("Build your radar")
                    .font(.largeTitle.weight(.bold))
                Text("Follow the companies you care about, and the briefing gathers their moves, announcements, media coverage and HCA's analyses every day.")
                    .font(.title3)
                    .opacity(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 16)
            VStack(spacing: 12) {
                Button(action: find) {
                    Label("Find companies", systemImage: "magnifyingglass")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(Color.accentColor)
                        .background(.white, in: .capsule)
                }
                .buttonStyle(.plain)
                if !inderes.isLoggedIn {
                    Button(action: logIn) {
                        Label("Log in with Inderes", systemImage: "person.crop.circle.badge.checkmark")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(.white.opacity(0.16), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    Text("Do you already follow companies on Inderes? Log in, and they join your radar.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .opacity(0.7)
                } else if let problem = inderes.problem {
                    Text(problem.message)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .opacity(0.7)
                } else if inderes.isSyncing {
                    ProgressView()
                        .tint(.white)
                } else if inderes.following.isEmpty {
                    Text("You don't follow any companies on Inderes yet.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .opacity(0.7)
                }
            }
            .padding(.top, 24)
        }
    }
}

private struct RadarScope: View {
    static let spots: [(ring: Double, angle: Double)] = [(1, 205), (0.68, 320), (1, 40), (0.36, 120), (0.68, 250), (1, 150), (0.68, 15), (1, 280)]
    let companies: [Company]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        let moving = !reduceMotion
        TimelineView(.animation(paused: !moving)) { timeline in
            let sweep = moving ? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 5) / 5 * 360 : 0
            GeometryReader { proxy in
                let size = proxy.size
                let radius = max(min(size.width, size.height) / 2 - 26, 40)
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let beamEnd = Self.point(center, radius, sweep)
                ZStack {
                    Canvas { context, _ in
                        for ring in [0.36, 0.68, 1] {
                            let r = radius * ring
                            context.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.14)), lineWidth: 1)
                        }
                        if moving {
                            var wedge = Path()
                            wedge.move(to: center)
                            wedge.addArc(center: center, radius: radius, startAngle: .degrees(sweep - 90), endAngle: .degrees(sweep), clockwise: false)
                            wedge.closeSubpath()
                            context.fill(wedge, with: .conicGradient(Gradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.2), location: 0.25)]), center: center, angle: .degrees(sweep - 90)))
                            var beam = Path()
                            beam.move(to: center)
                            beam.addLine(to: beamEnd)
                            context.stroke(beam, with: .color(.white.opacity(0.5)), lineWidth: 1.5)
                        }
                        context.fill(Path(ellipseIn: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10)), with: .color(.white))
                    }
                    ForEach(Array(companies.enumerated()), id: \.element.id) { index, company in
                        let spot = Self.spots[index]
                        let glow = moving ? max(0, 1 - (sweep - spot.angle + 360).truncatingRemainder(dividingBy: 360) / 140) : 1
                        CompanyAvatar(company: company, size: 44)
                            .shadow(color: .white.opacity(0.4 * glow), radius: 12 * glow)
                            .scaleEffect(1 + 0.08 * glow)
                            .opacity(0.55 + 0.45 * glow)
                            .scaleEffect(appeared ? 1 : 0.3)
                            .opacity(appeared ? 1 : 0)
                            .animation(.spring(duration: 0.6, bounce: 0.35).delay(0.1 + Double(index) * 0.07), value: appeared)
                            .position(Self.point(center, radius * spot.ring, spot.angle))
                    }
                }
            }
        }
        .task(id: companies.isEmpty) {
            if !companies.isEmpty {
                appeared = true
            }
        }
    }

    nonisolated private static func point(_ center: CGPoint, _ radius: Double, _ degrees: Double) -> CGPoint {
        let angle = degrees * .pi / 180
        return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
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
            MoveExplanation.make(slug: slug, change: change, sector: stock?.sector, announcements: detail?.announcements ?? [], desk: desk, news: news, language: locale.language.languageCode?.identifier ?? "da").reason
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
    @State private var holdings = Holdings.shared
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
                        if let holding = holdings.holding(event.company?.slug) {
                            Text("\((dividend * holding.shares).formatted(.currency(code: holding.currency).precision(.fractionLength(0)).locale(locale))) for your \(holding.shares.formatted(.number.precision(.fractionLength(0...2)).locale(locale))) shares")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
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
    @AppStorage(MorningBriefing.key) private var morningOn = false
    @State private var isDenied = false
    @State private var isChoosing = false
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
                    Text("Get a notification when one of your stocks moves 5 % or more, publishes an announcement, reports results, sees insider trades or short interest changes, or when HCA writes about it. They arrive when iOS gives the app time, so they can be a few minutes late.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if isOn {
                Button {
                    isChoosing = true
                } label: {
                    Label("Choose alerts", systemImage: "slider.horizontal.3")
                        .font(.subheadline.weight(.semibold))
                }
            }
            Divider()
            Toggle(isOn: Binding(get: { morningOn }, set: { value in
                Task {
                    await changeMorning(to: value)
                }
            })) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Morning briefing", systemImage: "sunrise")
                        .font(.body.weight(.semibold))
                    Text("Get the morning briefing as a notification before the market opens on weekdays. iOS decides when the app may run, so it can come late or not at all.")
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
        .sheet(isPresented: $isChoosing) {
            AlertKindsSheet()
        }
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

    private func changeMorning(to value: Bool) async {
        if value {
            let granted = await MorningBriefing.enable()
            morningOn = granted
            isDenied = !granted
        } else {
            MorningBriefing.disable()
            morningOn = false
        }
    }
}

private struct AlertKindsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var kinds = RadarAlerts.kinds

    var body: some View {
        NavigationStack {
            List {
                ForEach(AlertKind.allCases) { kind in
                    Toggle(isOn: Binding(get: { kinds.contains(kind) }, set: { on in
                        if on {
                            kinds.insert(kind)
                        } else {
                            kinds.remove(kind)
                        }
                        RadarAlerts.kinds = kinds
                    })) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(kind.title)
                                Text(kind.detail)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: kind.symbol)
                        }
                    }
                }
            }
            .navigationTitle("Choose alerts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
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
    @State private var holdings = Holdings.shared
    @Environment(MarketDesk.self) private var desk
    @Environment(\.locale) private var locale

    var body: some View {
        let changes = watchlist.companies.compactMap { company -> Double? in
            guard let slug = company.slug else { return nil }
            return stocks[slug]?.priceData?.diff1dPercentage ?? radar.details[slug]?.defaultInstrument?.priceData?.diff1dPercentage
        }
        if let summary = Holdings.summary(holdings.positions(stocks: stocks, details: radar.details)) {
            PortfolioTiles(summary: summary, index: desk.indexes.first { $0.symbol == "OMXC25" }?.priceData?.diff1dprc)
        } else if changes.count >= 2 {
            let up = changes.filter { $0 > 0 }.count
            let down = changes.filter { $0 < 0 }.count
            let average = changes.reduce(0, +) / Double(changes.count)
            let index = desk.indexes.first { $0.symbol == "OMXC25" }?.priceData?.diff1dprc
            LazyVGrid(columns: Browse.columns, spacing: 12) {
                FactTile(title: Text("Your stocks on average"), symbol: "square.stack.3d.up") {
                    figure(percent(average), value: average)
                } detail: {
                    HStack(spacing: 6) {
                        MiniBreadth(up: up, flat: changes.count - up - down, down: down)
                        Text("\(up) up, \(down) down")
                    }
                }
                if let index {
                    let gap = average - index
                    FactTile(title: Text("Against C25"), symbol: "chart.xyaxis.line") {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            figure(gap.formatted(.number.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale)), value: gap)
                            Text("pp")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    } detail: {
                        HStack(spacing: 4) {
                            Text(verbatim: "C25")
                            Text(verbatim: percent(index))
                                .fontWeight(.semibold)
                                .foregroundStyle(tint(index))
                        }
                    }
                }
            }
        }
    }

    private func percent(_ value: Double) -> String {
        (value / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale))
    }

    private func tint(_ value: Double) -> Color {
        value > 0 ? .green : value < 0 ? .red : .primary
    }

    private func figure(_ text: String, value: Double) -> some View {
        Text(verbatim: text)
            .font(.system(.title2, design: .rounded).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(tint(value))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

private struct MiniBreadth: View {
    let up: Int
    let flat: Int
    let down: Int

    var body: some View {
        let total = CGFloat(max(up + flat + down, 1))
        let segments = [(count: up, style: AnyShapeStyle(.green)), (count: flat, style: AnyShapeStyle(.quaternary)), (count: down, style: AnyShapeStyle(.red))].filter { $0.count > 0 }
        HStack(spacing: 2) {
            ForEach(segments.indices, id: \.self) { index in
                Capsule()
                    .fill(segments[index].style)
                    .frame(width: max(4, 40 * CGFloat(segments[index].count) / total))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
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

struct CompanyPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var desk = MarketDesk.shared
    @State private var watchlist = Watchlist.shared
    @State private var query = ""
    @State private var isScrolling = false
    @State private var isScrubbing = false
    @State private var showsIndex = false

    var body: some View {
        let order: (DanishStock, DanishStock) -> Bool = { $0.title.compare($1.title, options: .caseInsensitive, locale: locale) == .orderedAscending }
        let stocks = MediaBarometer.stocks(desk.stocks).values.filter { $0.company != nil }.sorted(by: order)
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        let matches = trimmed.isEmpty ? stocks : stocks.filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
        let clients = trimmed.isEmpty ? desk.clients.filter { $0.company != nil }.sorted(by: order) : []
        let sections = trimmed.isEmpty ? letterSections(matches) : [PickerSection(letter: "", stocks: matches)]
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 28) {
                        if !clients.isEmpty {
                            PickerGroup(title: Text("HCA clients"), stocks: clients)
                        }
                        ForEach(sections) { section in
                            PickerGroup(title: section.letter.isEmpty ? nil : Text(verbatim: section.letter), stocks: section.stocks)
                                .id(section.letter)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .onScrollPhaseChange { _, phase in
                    isScrolling = phase.isScrolling
                }
                .overlay(alignment: .trailing) {
                    if trimmed.isEmpty, sections.count > 1, showsIndex {
                        LetterIndex(letters: sections.map(\.letter), isScrubbing: $isScrubbing) { letter in
                            proxy.scrollTo(letter, anchor: .top)
                        }
                        .padding(.trailing, 4)
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                    }
                }
            }
            .task(id: isScrolling || isScrubbing) {
                if isScrolling || isScrubbing {
                    withAnimation(.smooth(duration: 0.25)) {
                        showsIndex = true
                    }
                } else {
                    try? await Task.sleep(for: .seconds(1.5))
                    guard !Task.isCancelled else { return }
                    withAnimation(.smooth(duration: 0.4)) {
                        showsIndex = false
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .overlay {
                if stocks.isEmpty {
                    ProgressView()
                } else if matches.isEmpty && !trimmed.isEmpty {
                    ContentUnavailableView.search(text: trimmed)
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search companies"))
            .navigationTitle(Text("Add companies"))
            .navigationSubtitle(watchlist.companies.isEmpty ? Text("Tap a company to follow it") : Text("\(watchlist.companies.count) followed"))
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

    private func letterSections(_ stocks: [DanishStock]) -> [PickerSection] {
        let keepsLetters = locale.language.languageCode?.identifier == "da"
        var letters: [String] = []
        var grouped: [String: [DanishStock]] = [:]
        for stock in stocks {
            var letter = "#"
            if let first = stock.title.first, first.isLetter {
                let upper = String(first).uppercased()
                letter = keepsLetters && "ÆØÅ".contains(upper) ? upper : upper.folding(options: .diacriticInsensitive, locale: locale)
            }
            if grouped[letter] == nil {
                letters.append(letter)
            }
            grouped[letter, default: []].append(stock)
        }
        return letters.map { PickerSection(letter: $0, stocks: grouped[$0] ?? []) }
    }
}

private struct PickerSection: Identifiable {
    let letter: String
    let stocks: [DanishStock]

    var id: String { letter }
}

private struct PickerGroup: View {
    let title: Text?
    let stocks: [DanishStock]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                title
                    .font(.title3.weight(.bold))
                    .padding(.horizontal, 4)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 12) {
                ForEach(stocks) { stock in
                    PickerTile(stock: stock)
                }
            }
        }
    }
}

private struct PickerTile: View {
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
                VStack(spacing: 10) {
                    CompanyAvatar(company: company, size: 60)
                        .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
                    Text(verbatim: stock.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2, reservesSpace: true)
                        .minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 18)
                .padding(.bottom, 12)
                .padding(.horizontal, 8)
                .background(isFollowing ? AnyShapeStyle(Color.accentColor.opacity(0.1)) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)), in: .rect(cornerRadius: 20))
                .overlay {
                    RoundedRectangle(cornerRadius: 20)
                        .strokeBorder(Color.accentColor.opacity(isFollowing ? 1 : 0), lineWidth: 2)
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: isFollowing ? "checkmark.circle.fill" : "plus.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, isFollowing ? Color.accentColor : Color(.systemGray3))
                        .contentTransition(.symbolEffect(.replace))
                        .padding(8)
                }
                .contentShape(.rect(cornerRadius: 20))
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: isFollowing)
            .accessibilityLabel(Text(verbatim: stock.title))
            .accessibilityAddTraits(isFollowing ? .isSelected : [])
        }
    }
}

private struct LetterIndex: View {
    let letters: [String]
    @Binding var isScrubbing: Bool
    let select: (String) -> Void
    @State private var current: String?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(letters, id: \.self) { letter in
                Text(verbatim: letter)
                    .font(.caption2.weight(.semibold))
                    .frame(width: 18, height: 16)
            }
        }
        .foregroundStyle(.tint)
        .padding(.vertical, 6)
        .padding(.horizontal, 3)
        .glassEffect(.regular, in: .capsule)
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    isScrubbing = true
                    let index = min(max(Int((value.location.y - 6) / 16), 0), letters.count - 1)
                    if letters[index] != current {
                        current = letters[index]
                        select(letters[index])
                    }
                }
                .onEnded { _ in
                    current = nil
                    isScrubbing = false
                }
        )
        .sensoryFeedback(.selection, trigger: current)
        .accessibilityHidden(true)
    }
}

private enum WatchlistOrder: String, CaseIterable, Identifiable {
    case own, name, move, sector

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .own: "Own order"
        case .name: "Name"
        case .move: "Biggest move"
        case .sector: "Sector"
        }
    }
}

private struct WatchlistEditor: View {
    private struct Group: Identifiable {
        let title: String?
        let companies: [Company]

        var id: String { title ?? "" }
    }

    @State private var watchlist = Watchlist.shared
    @State private var holdings = Holdings.shared
    @State private var desk = MarketDesk.shared
    @State private var radar = RadarStore.shared
    @State private var editing: Company?
    @State private var isAdding = false
    @State private var query = ""
    @AppStorage("radarEditorOrder") private var order = WatchlistOrder.own
    @Environment(\.locale) private var locale

    var body: some View {
        let L = Localizer(locale: locale)
        let stocks = MediaBarometer.stocks(desk.stocks)
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        let companies = watchlist.companies.filter { trimmed.isEmpty || $0.name.localizedCaseInsensitiveContains(trimmed) }
        let canMove = order == .own && trimmed.isEmpty
        List {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: summary(L))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Menu {
                    Picker(selection: $order) {
                        ForEach(WatchlistOrder.allCases) { option in
                            Text(option.title)
                                .tag(option)
                        }
                    } label: {
                        Text("Sort by")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(order.title)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2.weight(.bold))
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 4, trailing: 20))
            ForEach(grouped(companies, stocks: stocks, L: L)) { group in
                Section {
                    ForEach(group.companies) { company in
                        row(company, stock: company.slug.flatMap { stocks[$0] }, detail: company.slug.flatMap { radar.details[$0] }, L: L)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    withAnimation(.snappy) {
                                        watchlist.toggle(company)
                                    }
                                } label: {
                                    Label("Unfollow", systemImage: "minus.circle")
                                }
                                Button {
                                    editing = company
                                } label: {
                                    Label("Holding", systemImage: "briefcase")
                                }
                                .tint(.blue)
                            }
                            .moveDisabled(!canMove)
                    }
                    .onDelete { offsets in
                        for company in offsets.map({ group.companies[$0] }) {
                            watchlist.toggle(company)
                        }
                    }
                    .onMove { source, destination in
                        guard canMove else { return }
                        watchlist.move(fromOffsets: source, toOffset: destination)
                    }
                } header: {
                    if let title = group.title {
                        Text(verbatim: title)
                    }
                }
            }
        }
        .searchable(text: $query, prompt: Text("Search companies"))
        .overlay {
            if watchlist.companies.isEmpty {
                ContentUnavailableView {
                    Label("No companies yet", systemImage: "dot.radiowaves.left.and.right")
                } description: {
                    Text("Follow companies to build your radar.")
                } actions: {
                    Button {
                        isAdding = true
                    } label: {
                        Text("Add companies")
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if companies.isEmpty {
                ContentUnavailableView.search(text: trimmed)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    isAdding = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("Add companies"))
                EditButton()
            }
        }
        .sheet(item: $editing) { company in
            let quote = Holdings.quote(for: company.slug)
            HoldingSheet(company: company, price: quote?.price, currency: quote?.currency ?? "DKK")
        }
        .sheet(isPresented: $isAdding) {
            CompanyPicker()
        }
        .pageTitle(Text("Your stocks"))
    }

    private func summary(_ L: Localizer) -> String {
        var parts = [L("\(watchlist.companies.count) companies")]
        let held = watchlist.companies.filter { holdings.holding($0.slug) != nil }.count
        if held > 0 {
            parts.append(L("\(held) with holdings"))
        }
        if !watchlist.fromInderes.isEmpty {
            parts.append(L("\(watchlist.fromInderes.count) from Inderes"))
        }
        return parts.joined(separator: ", ")
    }

    private func grouped(_ companies: [Company], stocks: [String: DanishStock], L: Localizer) -> [Group] {
        let byName: (Company, Company) -> Bool = { $0.name.compare($1.name, options: .caseInsensitive, locale: locale) == .orderedAscending }
        func change(_ company: Company) -> Double {
            guard let slug = company.slug else { return 0 }
            return stocks[slug]?.priceData?.diff1dPercentage ?? radar.details[slug]?.defaultInstrument?.priceData?.diff1dPercentage ?? 0
        }
        switch order {
        case .own:
            return [Group(title: nil, companies: companies)]
        case .name:
            return [Group(title: nil, companies: companies.sorted(by: byName))]
        case .move:
            return [Group(title: nil, companies: companies.sorted { abs(change($0)) > abs(change($1)) })]
        case .sector:
            var sectors: [String: [Company]] = [:]
            for company in companies {
                let sector = company.slug.flatMap { stocks[$0]?.sector }.map { L(String.LocalizationValue($0)) } ?? L("Other")
                sectors[sector, default: []].append(company)
            }
            return sectors.keys.sorted { $0.compare($1, locale: locale) == .orderedAscending }.map { Group(title: $0, companies: (sectors[$0] ?? []).sorted(by: byName)) }
        }
    }

    private func row(_ company: Company, stock: DanishStock?, detail: RadarCompany?, L: Localizer) -> some View {
        let change = stock?.priceData?.diff1dPercentage ?? detail?.defaultInstrument?.priceData?.diff1dPercentage
        let price = stock?.priceData?.lastPrice ?? detail?.defaultInstrument?.priceData?.lastPrice
        let currency = stock?.currency ?? detail?.defaultInstrument?.priceData?.tradeCurrency ?? "DKK"
        let holding = holdings.holding(company.slug)
        var notes: [String] = []
        if let sector = stock?.sector {
            notes.append(L(String.LocalizationValue(sector)))
        }
        if company.slug.map(watchlist.fromInderes.contains) == true {
            notes.append(L("From Inderes"))
        }
        return NavigationLink {
            CompanyView(company: company)
        } label: {
            HStack(spacing: 12) {
                CompanyAvatar(company: company, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: company.name)
                        .font(.headline)
                        .lineLimit(1)
                    if !notes.isEmpty {
                        Text(verbatim: notes.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    if let change {
                        PercentChange(percent: change)
                            .font(.subheadline)
                    }
                    if let holding {
                        Text("\(holding.shares.formatted(.number.precision(.fractionLength(0...2)).locale(locale))) shares")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if let price {
                        Text(price.formatted(.currency(code: currency).locale(locale)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
        }
    }
}

extension Company: Identifiable {
    var id: String {
        slug ?? name
    }
}
