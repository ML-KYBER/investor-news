import SwiftUI

enum AppTab: Hashable {
    case hca, news, markets, radar
}

struct ContentView: View {
    @Environment(\.locale) private var locale
    @State private var opened: SearchHit?
    @State private var watching: Presentation?
    @State private var tab = AppTab.news
    @State private var live = LiveChannelPlayer.shared
    @State private var reminders = ReminderRouter.shared
    @State private var play = NewsPlay.shared
    @State private var inbox = RadarInbox.shared
    @State private var radarCompany: Company?
    @State private var isLaunching = true
    @State private var hasEntered = false
    @State private var showsSettings = false
    @State private var debugScreen: DebugScreen?
    @State private var showsWelcome = false
    @State private var welcomeStart = 0
    @State private var opensWelcome = false
    @AppStorage(Welcome.key) private var welcomeSeen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {
        AppTips.configure()
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-welcomePage"), index + 1 < arguments.count {
            _welcomeStart = State(initialValue: Int(arguments[index + 1]) ?? 0)
            _opensWelcome = State(initialValue: true)
        }
        if let index = arguments.firstIndex(of: "-tab"), index + 1 < arguments.count {
            let wanted: AppTab? = switch arguments[index + 1] {
            case "hca": .hca
            case "markets": .markets
            case "radar": .radar
            case "news": .news
            default: nil
            }
            if let wanted {
                _tab = State(initialValue: wanted)
            }
        }
        _showsSettings = State(initialValue: arguments.contains("-settings"))
        if let index = arguments.firstIndex(of: "-open"), index + 1 < arguments.count {
            _debugScreen = State(initialValue: DebugScreen(argument: arguments[index + 1]))
        }
        #endif
    }

    var body: some View {
        TabView(selection: $tab) {
            Tab(title("News"), systemImage: "newspaper", value: .news) {
                NewsView()
            }
            Tab("HCA", systemImage: "play.rectangle.on.rectangle", value: .hca) {
                HCAView()
            }
            Tab(title("The market"), systemImage: "chart.line.uptrend.xyaxis", value: .markets) {
                MarketsView()
            }
            Tab(title("Radar"), systemImage: "dot.radiowaves.left.and.right", value: .radar) {
                RadarView()
            }
            .badge(inbox.unread)
        }
        .scaleEffect(hasEntered || reduceMotion ? 1 : 1.06)
        .background(TabBarHook())
        .background(RadarInboxSync())
        .overlay {
            LiveMiniPlayer()
        }
        .overlay {
            NewsPlayOverlay()
        }
        .sheet(isPresented: $live.isExpanded) {
            LiveTVView()
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView()
        }
        .fullScreenCover(item: $debugScreen) { screen in
            NavigationStack {
                screen.view
            }
            .defaultScrollAnchor(Self.startsAtEnd ? .bottom : .top)
            .environment(MarketDesk.shared)
        }
        .fullScreenCover(isPresented: $play.isPlaying) {
            NewsReels()
        }
        .onChange(of: reminders.contentID, initial: true) {
            guard let id = reminders.contentID else { return }
            reminders.contentID = nil
            Task {
                opened = try? await InderesAPI.content(id: id)
            }
        }
        .onChange(of: reminders.radarSlug, initial: true) {
            guard let slug = reminders.radarSlug else { return }
            reminders.radarSlug = nil
            tab = .radar
            radarCompany = Watchlist.shared.company(slug)
        }
        .onChange(of: reminders.tab) {
            guard let next = reminders.tab else { return }
            reminders.tab = nil
            tab = next
        }
        .sheet(item: $radarCompany) { company in
            NavigationStack {
                CompanyView(company: company)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) {
                                radarCompany = nil
                            }
                        }
                    }
            }
            .environment(MarketDesk.shared)
        }
        .task {
            await BriefingHarness.runIfRequested()
        }
        .onOpenURL { url in
            guard url.scheme == "hca" else { return }
            if url.host() == "radar" {
                tab = .radar
                return
            }
            guard url.host() == "content", let id = url.pathComponents.dropFirst().first else { return }
            Task {
                guard id.hasPrefix(MorgenborsLive.prefix) else {
                    opened = try? await InderesAPI.content(id: id)
                    return
                }
                await MorgenborsLive.shared.refresh()
                if let episode = MorgenborsLive.shared.episode {
                    watching = episode
                } else {
                    await LiveShows.shared.refresh()
                    opened = LiveShows.shared.morgenbors.first.map { .video($0) }
                }
            }
        }
        .fullScreenCover(item: $watching) { episode in
            PresentationPlayerView(presentation: episode)
        }
        .sheet(item: $opened) { hit in
            NavigationStack {
                ContentDetail(hit: hit)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) {
                                opened = nil
                            }
                        }
                    }
            }
        }
        .overlay {
            if isLaunching {
                LaunchCurtain {
                    withAnimation(.smooth(duration: 0.9)) {
                        hasEntered = true
                    }
                } onFinish: {
                    isLaunching = false
                    if opensWelcome || (!welcomeSeen && debugScreen == nil && !showsSettings && !Self.isScripted) {
                        showsWelcome = true
                    }
                }
            }
        }
        .statusBarHidden(!hasEntered)
        .fullScreenCover(isPresented: $showsWelcome) {
            WelcomeFlow(startPage: welcomeStart)
        }
    }

    private static var startsAtEnd: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-atEnd")
        #else
        false
        #endif
    }

    private static var isScripted: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-tab")
        #else
        false
        #endif
    }
}

extension ContentView {
    private func title(_ key: String.LocalizationValue) -> String {
        String(localized: LocalizedStringResource(key, locale: locale))
    }
}

struct ContentDetail: View {
    let hit: SearchHit

    var body: some View {
        switch hit {
        case .presentation(let presentation), .video(let presentation):
            PresentationDetailView(presentation: presentation)
        case .comment(let comment):
            ReportDetailView(report: comment, showsImage: false)
        case .report(let report):
            ReportDetailView(report: report)
        }
    }
}

#Preview {
    ContentView()
}

#if DEBUG
private enum DebugScreen: Identifiable {
    case company(String)
    case statements(String)
    case tools(String)
    case transcripts(String)
    case transcript(String)
    case transcriptsPage
    case valuation(String)
    case sampleValuation
    case player
    case signUp
    case estimates(String)
    case clients
    case account
    case sampleAccount
    case login
    case statistics
    case live
    case reading
    case marketTools
    case analysis(String)
    case search(String)
    case presentations
    case event(String)
    case program(String)
    case pulse
    case companies
    case board
    case team
    case analyst(String)
    case external
    case externalCompany(String)
    case season
    case compare
    case briefing
    case ledger(String?)
    case inbox(Bool)
    case insider(String)
    case short(String)
    case article(String)
    case coverage
    case barometer
    case newsFilter(Bool)
    case channel(Int)

    static func shown(_ slug: String) -> Company {
        slug == SampleCompany.slug ? SampleCompany.company : Company(name: slug.replacingOccurrences(of: "-", with: " "), slug: slug, squareLogoUrl: nil)
    }

    init?(argument: String) {
        if argument.hasPrefix("company/") {
            self = .company(String(argument.dropFirst(8)))
        } else if argument.hasPrefix("statements/") {
            self = .statements(String(argument.dropFirst(11)))
        } else if argument.hasPrefix("tools/") {
            self = .tools(String(argument.dropFirst(6)))
        } else if argument.hasPrefix("transcripts/") {
            self = .transcripts(String(argument.dropFirst(12)))
        } else if argument.hasPrefix("transcript/") {
            self = .transcript(String(argument.dropFirst(11)))
        } else if argument == "transcriptsPage" {
            self = .transcriptsPage
        } else if argument.hasPrefix("valuation/") {
            self = .valuation(String(argument.dropFirst(10)))
        } else if argument == "valuation" {
            self = .sampleValuation
        } else if argument == "player" {
            self = .player
        } else if argument == "signUp" {
            self = .signUp
        } else if argument.hasPrefix("estimates/") {
            self = .estimates(String(argument.dropFirst(10)))
        } else if argument == "clients" {
            self = .clients
        } else if argument == "account" {
            self = .account
        } else if argument == "account/sample" {
            self = .sampleAccount
        } else if argument == "login" {
            self = .login
        } else if argument == "statistics" {
            self = .statistics
        } else if argument == "live" {
            self = .live
        } else if argument == "reading" {
            self = .reading
        } else if argument == "marketTools" {
            self = .marketTools
        } else if argument.hasPrefix("analysis/") {
            self = .analysis(String(argument.dropFirst(9)))
        } else if argument.hasPrefix("search/") {
            self = .search(String(argument.dropFirst(7)))
        } else if argument == "presentations" {
            self = .presentations
        } else if argument.hasPrefix("event/") {
            self = .event(String(argument.dropFirst(6)))
        } else if argument.hasPrefix("program/") {
            self = .program(String(argument.dropFirst(8)))
        } else if argument == "pulse" {
            self = .pulse
        } else if argument == "companies" {
            self = .companies
        } else if argument == "board" {
            self = .board
        } else if argument == "team" {
            self = .team
        } else if argument.hasPrefix("analyst/") {
            self = .analyst(String(argument.dropFirst(8)))
        } else if argument == "external" {
            self = .external
        } else if argument.hasPrefix("external/") {
            self = .externalCompany(String(argument.dropFirst(9)))
        } else if argument == "season" {
            self = .season
        } else if argument == "compare" {
            self = .compare
        } else if argument == "briefing" {
            self = .briefing
        } else if argument == "ledger" {
            self = .ledger(nil)
        } else if argument.hasPrefix("ledger/") {
            self = .ledger(String(argument.dropFirst(7)))
        } else if argument == "inbox" {
            self = .inbox(false)
        } else if argument == "inbox/end" {
            self = .inbox(true)
        } else if argument.hasPrefix("insider/") {
            self = .insider(String(argument.dropFirst(8)))
        } else if argument.hasPrefix("short/") {
            self = .short(String(argument.dropFirst(6)))
        } else if argument.hasPrefix("article/") {
            self = .article(String(argument.dropFirst(8)))
        } else if argument == "coverage" {
            self = .coverage
        } else if argument == "barometer" {
            self = .barometer
        } else if argument == "filter" {
            self = .newsFilter(false)
        } else if argument == "sources" {
            self = .newsFilter(true)
        } else if argument.hasPrefix("channel/") {
            self = .channel(Int(argument.dropFirst(8)) ?? 1)
        } else {
            return nil
        }
    }

    var id: String {
        switch self {
        case .company(let slug): "company-" + slug
        case .statements(let slug): "statements-" + slug
        case .tools(let slug): "tools-" + slug
        case .transcripts(let slug): "transcripts-" + slug
        case .transcript(let slug): "transcript-" + slug
        case .transcriptsPage: "transcriptsPage"
        case .valuation(let slug): "valuation-" + slug
        case .sampleValuation: "valuation"
        case .player: "player"
        case .signUp: "signUp"
        case .estimates(let slug): "estimates-" + slug
        case .clients: "clients"
        case .account: "account"
        case .sampleAccount: "account-sample"
        case .login: "login"
        case .statistics: "statistics"
        case .live: "live"
        case .reading: "reading"
        case .marketTools: "marketTools"
        case .analysis(let tool): "analysis-" + tool
        case .search(let term): "search-" + term
        case .presentations: "presentations"
        case .event(let id): "event-" + id
        case .program(let name): "program-" + name
        case .pulse: "pulse"
        case .companies: "companies"
        case .board: "board"
        case .team: "team"
        case .analyst(let slug): "analyst-" + slug
        case .external: "external"
        case .externalCompany(let slug): "external-" + slug
        case .season: "season"
        case .compare: "compare"
        case .briefing: "briefing"
        case .ledger(let slug): slug.map { "ledger-" + $0 } ?? "ledger"
        case .inbox(let end): end ? "inbox-end" : "inbox"
        case .insider(let slug): "insider-" + slug
        case .short(let slug): "short-" + slug
        case .article(let kind): "article-" + kind
        case .coverage: "coverage"
        case .barometer: "barometer"
        case .newsFilter(let sources): sources ? "sources" : "filter"
        case .channel(let number): "channel-" + String(number)
        }
    }

    @ViewBuilder
    var view: some View {
        switch self {
        case .sampleValuation: DebugSampleValuation()
        case .player: PresentationPlayerView(presentation: SampleEvents.recording)
        case .signUp: DebugSignUp()
        case .company(let slug): CompanyView(company: Company(name: slug, slug: slug, squareLogoUrl: nil))
        case .statements(let slug): StatementsView(company: DebugScreen.shown(slug))
        case .tools(let slug): DebugToolsLoader(slug: slug)
        case .transcripts(let slug): TranscriptsTool(company: DebugScreen.shown(slug))
        case .transcript(let slug): DebugTranscriptLoader(slug: slug)
        case .transcriptsPage: TranscriptsPage()
        case .valuation(let slug): DebugProfileLoader(slug: slug) { company, profile in ValuationView(company: company, profile: profile) }
        case .estimates(let slug): DebugProfileLoader(slug: slug) { company, profile in EstimatesView(company: company, profile: profile) }
        case .clients: ClientsPage()
        case .account: AccountView()
        case .sampleAccount: AccountView()
            .task {
                _ = await InderesAccount.shared.signInWithSample()
            }
        case .login: InderesLoginView()
        case .statistics: StatisticsView(presentation: SampleEvents.recording, eventID: SampleEvents.recordingID)
        case .live: LiveChannelsPage()
        case .reading: ReadingListPage()
        case .marketTools: ToolsPage()
        case .analysis(let tool): AnalysisCompanyPicker(tool: AnalysisTool(rawValue: tool) ?? .statements)
        case .search(let term): SearchPage(query: term.replacingOccurrences(of: "+", with: " "))
        case .presentations: DebugPresentations()
        case .event(let id): DebugContentLoader(id: id)
        case .program(let name): ProgramPage(program: name == "sample" ? .sample : Podcast.all.first { $0.id == name }.map { .podcast($0) } ?? .morgenbors)
        case .pulse: DebugPulse()
        case .companies: CompaniesPage()
        case .board: DebugBoard()
        case .team: TeamPage()
        case .analyst(let slug): AnalystPage(slug: slug)
        case .external: ExternalResearchPage()
        case .externalCompany(let slug): ExternalResearchPage(company: Company(name: slug.replacingOccurrences(of: "-", with: " "), slug: slug, squareLogoUrl: nil))
        case .season: ResultsSeasonView()
        case .compare: StockComparisonView()
        case .briefing: BriefingPage()
        case .ledger(let slug): RadarLedgerPage(company: slug.flatMap { slug in Watchlist.shared.companies.first { $0.slug == slug } })
        case .inbox(let end): DebugInbox(showsEnd: end)
        case .article(let kind): DebugNews { headlines in
            if let headline = headlines.first(where: { $0.url.path().hasPrefix("/" + kind) }) ?? headlines.first {
                ArticleView(headline: headline)
            }
        }
        case .coverage: DebugNews { headlines in
            if let headline = headlines.max(by: { $0.score < $1.score }) {
                CoverageSheet(headlines: NewsStore.shared.coverage(of: headline))
            }
        }
        case .barometer: MediaBarometerView()
        case .newsFilter(let sources): DebugNews { headlines in
            if sources {
                SourcesPage(items: headlines.map(NewsItem.external)) {}
            } else {
                FilterSheet(items: headlines.map(NewsItem.external), day: .constant(nil))
            }
        }
        case .channel(let number): DebugChannel(number: number)
        case .insider(let slug): DebugRadarLoader(slug: slug) { company, detail in
            if let trade = detail.insiderTrades.first {
                InsiderTradePage(company: company, trade: trade)
            }
        }
        case .short(let slug): DebugRadarLoader(slug: slug) { company, detail in
            if let stock = detail.shortStock(company) {
                ShortDetailView(stock: stock, holder: stock.positions.first?.positionHolder)
            }
        }
        }
    }
}
private struct DebugSampleValuation: View {
    var body: some View {
        if Demo.isOn {
            AnalysisToolView(tool: .valuation, company: SampleCompany.company)
                .task {
                    await MarketDesk.shared.load(language: "da")
                }
        } else {
            AnalysisCompanyPicker(tool: .valuation)
        }
    }
}

private struct DebugSignUp: View {
    var body: some View {
        if let event = SampleEvents.upcoming.videoEmbedUrl.flatMap(SampleEvents.event) {
            RegistrationView(event: event) {}
        } else {
            HiddenNote("A sign-up form that answers on the phone and sends nothing.")
                .padding()
        }
    }
}

private struct DebugBoard: View {
    var body: some View {
        ScrollView {
            CompanyBoard()
                .padding()
        }
        .background(Color(.canvas))
        .task {
            await MarketDesk.shared.load(language: "da")
        }
    }
}

private struct DebugNews<Content: View>: View {
    @ViewBuilder let content: ([Headline]) -> Content
    @State private var news = NewsStore.shared

    var body: some View {
        Group {
            if news.hasLoaded {
                content(news.danish)
            } else {
                ProgressView()
            }
        }
        .task {
            await MarketDesk.shared.load(language: AppLanguage.current.rawValue)
            await news.refreshIfStale()
        }
    }
}

private struct DebugChannel: View {
    let number: Int

    var body: some View {
        LiveTVView()
            .task {
                let channels = LiveChannel.all
                guard channels.indices.contains(number - 1) else { return }
                LiveChannelPlayer.shared.play(channels[number - 1])
            }
    }
}

private struct DebugPulse: View {
    var body: some View {
        ScrollView {
            MarketPulse()
                .padding()
        }
        .background(Color(.canvas))
        .task {
            await MarketDesk.shared.load(language: "da")
        }
    }
}

private struct DebugContentLoader: View {
    let id: String
    @State private var hit: SearchHit?

    var body: some View {
        Group {
            if let hit {
                ContentDetail(hit: hit)
            } else {
                ProgressView()
            }
        }
        .task {
            hit = try? await InderesAPI.content(id: id)
        }
    }
}

private struct DebugPresentations: View {
    @State private var feed = Feed(fetch: { cursor in try await InderesAPI.presentations(upcoming: false, after: cursor) })

    var body: some View {
        VideoLibrary(title: "Presentations", feed: feed, include: { $0.isLive != true })
    }
}

private struct DebugToolsLoader: View {
    let slug: String
    @State private var profile: CompanyProfile?

    var body: some View {
        CompanyToolsView(company: Company(name: slug.replacingOccurrences(of: "-", with: " "), slug: slug, squareLogoUrl: nil), profile: profile, history: [])
            .task {
                profile = try? await InderesAPI.companyProfile(slug)
            }
    }
}
private struct DebugProfileLoader<Content: View>: View {
    let slug: String
    @ViewBuilder let content: (Company, CompanyProfile?) -> Content
    @State private var profile: CompanyProfile?
    @State private var hasLoaded = false

    var body: some View {
        Group {
            if hasLoaded {
                content(DebugScreen.shown(slug), profile)
            } else {
                ProgressView()
            }
        }
        .task {
            profile = try? await InderesAPI.companyProfile(slug)
            hasLoaded = true
        }
    }
}

private struct DebugInbox: View {
    let showsEnd: Bool
    @State private var position = ScrollPosition()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                RadarInboxSection()
                RadarUpcomingSection()
            }
            .padding()
        }
        .scrollPosition($position)
        .background(Color(.canvas))
        .task {
            guard showsEnd else { return }
            try? await Task.sleep(for: .seconds(9))
            position.scrollTo(edge: .bottom)
        }
    }
}

private struct DebugRadarLoader<Content: View>: View {
    let slug: String
    @ViewBuilder let content: (Company, RadarCompany) -> Content
    @State private var detail: RadarCompany?

    var body: some View {
        Group {
            if let detail {
                content(Company(name: slug.replacingOccurrences(of: "-", with: " "), slug: slug, squareLogoUrl: nil), detail)
            } else {
                ProgressView()
            }
        }
        .task {
            detail = try? await InderesAPI.radar([slug])[slug]
        }
    }
}

private struct DebugTranscriptLoader: View {
    let slug: String
    @State private var hits: [TranscriptHit] = []

    var body: some View {
        Group {
            if let first = hits.first {
                TranscriptDetail(presentation: first.presentation, previous: hits.dropFirst().first?.presentation)
            } else {
                ProgressView()
            }
        }
        .task {
            if let id = try? await InderesAPI.companyID(slug: slug) {
                hits = (try? await InderesAPI.transcripts(companyID: id)) ?? []
            }
        }
    }
}
#else
private struct DebugScreen: Identifiable {
    var id: String { "" }
    var view: some View { EmptyView() }
}
#endif
