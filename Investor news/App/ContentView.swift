import SwiftUI

enum AppTab: Hashable {
    case hca, news, markets, radar
}

struct ContentView: View {
    @Environment(\.locale) private var locale
    @State private var opened: SearchHit?
    @State private var tab = AppTab.news
    @State private var live = LiveChannelPlayer.shared
    @State private var reminders = ReminderRouter.shared
    @State private var play = NewsPlay.shared
    @State private var radarCompany: Company?
    @State private var isLaunching = true
    @State private var hasEntered = false
    @State private var showsSettings = false
    @State private var debugScreen: DebugScreen?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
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
        }
        .scaleEffect(hasEntered || reduceMotion ? 1 : 1.06)
        .background(TabBarHook())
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
                opened = try? await InderesAPI.content(id: id)
            }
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
                }
            }
        }
        .statusBarHidden(!hasEntered)
    }
}

extension ContentView {
    private func title(_ key: String.LocalizationValue) -> String {
        String(localized: LocalizedStringResource(key, locale: locale))
    }
}

private struct ContentDetail: View {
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
    case clients
    case live
    case reading

    init?(argument: String) {
        if argument.hasPrefix("company/") {
            self = .company(String(argument.dropFirst(8)))
        } else if argument.hasPrefix("statements/") {
            self = .statements(String(argument.dropFirst(11)))
        } else if argument.hasPrefix("tools/") {
            self = .tools(String(argument.dropFirst(6)))
        } else if argument == "clients" {
            self = .clients
        } else if argument == "live" {
            self = .live
        } else if argument == "reading" {
            self = .reading
        } else {
            return nil
        }
    }

    var id: String {
        switch self {
        case .company(let slug): "company-" + slug
        case .statements(let slug): "statements-" + slug
        case .tools(let slug): "tools-" + slug
        case .clients: "clients"
        case .live: "live"
        case .reading: "reading"
        }
    }

    @ViewBuilder
    var view: some View {
        switch self {
        case .company(let slug): CompanyView(company: Company(name: slug, slug: slug, squareLogoUrl: nil))
        case .statements(let slug): StatementsView(company: Company(name: slug.replacingOccurrences(of: "-", with: " "), slug: slug, squareLogoUrl: nil))
        case .tools(let slug): DebugToolsLoader(slug: slug)
        case .clients: ClientsPage()
        case .live: LiveChannelsPage()
        case .reading: ReadingListPage()
        }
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
#else
private struct DebugScreen: Identifiable {
    var id: String { "" }
    var view: some View { EmptyView() }
}
#endif
