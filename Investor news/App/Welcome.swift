import SwiftUI
import TipKit

enum Welcome {
    static let key = "welcomeSeen"
}

enum WelcomePage: Int, CaseIterable, Identifiable {
    case welcome, news, filter, play, reading, hca, research, markets, live, company, radar, alerts

    var id: Int { rawValue }

    var chapter: LocalizedStringKey {
        switch self {
        case .welcome: "Welcome"
        case .news, .filter, .play, .reading: "News"
        case .hca, .research: "HCA"
        case .markets, .live, .company: "The market"
        case .radar: "Radar"
        case .alerts: "Always up to date"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .welcome: "Everything from HC Andersen Capital in one app"
        case .news: "The day's news from every outlet"
        case .filter: "Your news, your way"
        case .play: "Play the news as stories"
        case .reading: "Save it for later"
        case .hca: "HCA's presentations, live and on demand"
        case .research: "Research and the people behind it"
        case .markets: "The market at a glance"
        case .live: "Live TV, podcasts and tools"
        case .company: "Every company has its own page"
        case .radar: "Your own radar"
        case .alerts: "Alerts that find you"
        }
    }

    var lines: [WelcomeLine] {
        switch self {
        case .welcome:
            [
                WelcomeLine(symbol: "newspaper", text: "News from Danish and international media"),
                WelcomeLine(symbol: "play.rectangle.on.rectangle", text: "HCA's presentations, Morgenbørs and research"),
                WelcomeLine(symbol: "chart.line.uptrend.xyaxis", text: "Prices, companies and tools on The market"),
                WelcomeLine(symbol: "dot.radiowaves.left.and.right", text: "Radar follows your stocks for you"),
            ]
        case .news:
            [
                WelcomeLine(symbol: "square.stack.3d.up", text: "Top stories are grouped across outlets, without duplicates"),
                WelcomeLine(symbol: "arrow.left.arrow.right", text: "Tap Stocks at the top for stock news only"),
                WelcomeLine(symbol: "star", text: "Followed shows the latest news on your companies"),
            ]
        case .filter:
            [
                WelcomeLine(symbol: "line.3.horizontal.decrease", text: "The filter picks topics, country and day"),
                WelcomeLine(symbol: "lock.open", text: "Free articles only hides paywalled stories"),
                WelcomeLine(symbol: "checklist", text: "Choose which outlets you see under Sources"),
            ]
        case .play:
            [
                WelcomeLine(symbol: "hand.tap", text: "Hold the News tab and swipe up"),
                WelcomeLine(symbol: "rectangle.portrait.on.rectangle.portrait", text: "Stories play full screen from your own sources"),
                WelcomeLine(symbol: "arrow.up.arrow.down", text: "Swipe up and down between stories"),
            ]
        case .reading:
            [
                WelcomeLine(symbol: "bookmark", text: "Save articles and research with the bookmark"),
                WelcomeLine(symbol: "highlighter", text: "Highlight the lines that matter"),
                WelcomeLine(symbol: "arrow.down.circle", text: "Saved items can be read offline"),
            ]
        case .hca:
            [
                WelcomeLine(symbol: "arrow.left.arrow.right", text: "Switch between Presentations and Research at the top"),
                WelcomeLine(symbol: "person.badge.plus", text: "Sign up and get a reminder before the start"),
                WelcomeLine(symbol: "text.quote", text: "Flip through the slides and read the transcript"),
            ]
        case .research:
            [
                WelcomeLine(symbol: "doc.text", text: "HCA's reports and comments, with the full PDF"),
                WelcomeLine(symbol: "person.2", text: "HCA team shows who covers which companies"),
                WelcomeLine(symbol: "building.columns", text: "Other research houses sit after HCA's own"),
            ]
        case .markets:
            [
                WelcomeLine(symbol: "text.alignleft", text: "C25 explained in short lines you can tap"),
                WelcomeLine(symbol: "square.grid.2x2", text: "Companies today: HCA clients, C25, your stocks and the Nordics"),
                WelcomeLine(symbol: "calendar", text: "Movers, sectors, calendar and announcements"),
            ]
        case .live:
            [
                WelcomeLine(symbol: "tv", text: "Bloomberg, Morgenbørs and Millionærklubben"),
                WelcomeLine(symbol: "headphones", text: "Podcasts from Saxo, Nordnet, Børsen and more"),
                WelcomeLine(symbol: "wrench.and.screwdriver", text: "Tools: compare stocks, results season and more"),
            ]
        case .company:
            [
                WelcomeLine(symbol: "chart.xyaxis.line", text: "Price, key figures, estimates and research"),
                WelcomeLine(symbol: "wrench.and.screwdriver", text: "The wrench measures between two points and adds RSI and MACD"),
                WelcomeLine(symbol: "bell.badge", text: "The bell sets a price alert"),
            ]
        case .radar:
            [
                WelcomeLine(symbol: "star", text: "Follow companies with Follow on their page"),
                WelcomeLine(symbol: "sunrise", text: "A morning briefing written for your stocks"),
                WelcomeLine(symbol: "flame", text: "Why a stock moves, and how much the media write about it"),
                WelcomeLine(symbol: "briefcase", text: "Add your holdings and follow the portfolio"),
            ]
        case .alerts:
            [
                WelcomeLine(symbol: "bell.badge", text: "Alerts for big moves, announcements, results and insider trades"),
                WelcomeLine(symbol: "dot.radiowaves.left.and.right", text: "Live Activities while HCA is live"),
                WelcomeLine(symbol: "square.grid.2x2", text: "Widgets, Siri and your calendar"),
                WelcomeLine(symbol: "magnifyingglass", text: "Search everything with the magnifying glass"),
            ]
        }
    }
}

struct WelcomeLine {
    let symbol: String
    let text: LocalizedStringKey
}

struct WelcomeFlow: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @AppStorage(Welcome.key) private var seen = false
    @State private var page: Int

    private let setup = WelcomePage.allCases.count

    init(startPage: Int = 0) {
        _page = State(initialValue: startPage)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            TabView(selection: $page) {
                ForEach(WelcomePage.allCases) { entry in
                    WelcomePageView(page: entry, isActive: page == entry.rawValue)
                        .tag(entry.rawValue)
                }
                WelcomeSetup()
                    .tag(setup)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            footer
        }
        .background(Color(.canvas))
        .task {
            await WelcomeData.shared.load(language: locale.language.languageCode?.identifier ?? "da")
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            HStack(spacing: 4) {
                ForEach(0...setup, id: \.self) { index in
                    Capsule()
                        .fill(index <= page ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                        .frame(height: 4)
                }
            }
            .animation(.smooth, value: page)
            .accessibilityElement()
            .accessibilityLabel(Text("Page \(page + 1) of \(setup + 1)"))
            Button {
                withAnimation(.smooth) {
                    page = setup
                }
            } label: {
                Text("Skip")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .opacity(page < setup ? 1 : 0)
            .disabled(page >= setup)
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private var footer: some View {
        Button {
            if page < setup {
                withAnimation(.smooth) {
                    page += 1
                }
            } else {
                finish()
            }
        } label: {
            Group {
                if page < setup - 1 {
                    Text("Next")
                } else if page == setup - 1 {
                    Text("Make the app yours")
                } else {
                    Text("Get started")
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func finish() {
        seen = true
        AppTips.welcomeFinished()
        dismiss()
    }
}

private struct WelcomePageView: View {
    let page: WelcomePage
    let isActive: Bool
    @State private var step = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WelcomeScene(page: page, step: step)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text(page.chapter)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                Text(page.title)
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(Array(page.lines.enumerated()), id: \.offset) { _, line in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: line.symbol)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.tint)
                                .frame(width: 22)
                            Text(line.text)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
        .task(id: isActive) {
            step = reduceMotion ? 1 : 0
            guard isActive, !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.7))
                guard !Task.isCancelled else { return }
                withAnimation(.smooth(duration: 0.6)) {
                    step += 1
                }
            }
        }
    }
}

private struct WelcomeSetup: View {
    @State private var desk = MarketDesk.shared
    @State private var watchlist = Watchlist.shared
    @State private var isPicking = false
    @State private var isDenied = false
    @State private var isLiveActivitiesBlocked = false
    @State private var isRetrying = false
    @AppStorage(NewsSource.freeOnlyKey) private var freeOnly = false
    @AppStorage(NewsSource.stocksOnlyKey) private var stocksOnly = false
    @AppStorage(RadarAlerts.key) private var alertsOn = false
    @AppStorage(MorningBriefing.key) private var morningOn = false
    @AppStorage(LiveActivities.key) private var liveActivities = false
    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL

    var body: some View {
        let suggestions = MediaBarometer.stocks(desk.stocks).values
            .sorted { ($0.priceData?.marketCap ?? 0) > ($1.priceData?.marketCap ?? 0) }
            .compactMap { $0.company?.summary.company }
            .prefix(9)
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Set up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                    Text("Make the app yours")
                        .font(.largeTitle.weight(.bold))
                    Text("Pick what suits you now. You can change all of it later in Settings.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 14) {
                    SetupHeading(title: "Follow companies", detail: watchlist.companies.isEmpty ? Text("They make up your Radar and your briefing.") : Text("\(watchlist.companies.count) followed"))
                    VStack(spacing: 16) {
                        if suggestions.isEmpty && desk.hasLoaded && !isRetrying {
                            VStack(spacing: 10) {
                                Text("Couldn't load suggestions.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Button("Try again") {
                                    Task {
                                        isRetrying = true
                                        await desk.load(language: locale.language.languageCode?.identifier ?? "da")
                                        isRetrying = false
                                    }
                                }
                                .font(.subheadline.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity, minHeight: 120)
                        } else if suggestions.isEmpty {
                            ProgressView()
                                .frame(maxWidth: .infinity, minHeight: 120)
                        } else {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 3), spacing: 14) {
                                ForEach(Array(suggestions)) { company in
                                    FollowTile(company: company, isOn: watchlist.contains(company.slug)) {
                                        withAnimation(.snappy) {
                                            watchlist.toggle(company)
                                        }
                                    }
                                }
                            }
                        }
                        Button {
                            isPicking = true
                        } label: {
                            Label("Find more companies", systemImage: "magnifyingglass")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.glass)
                    }
                    .panel()
                }
                VStack(alignment: .leading, spacing: 14) {
                    SetupHeading(title: "News", detail: Text("How the News tab opens."))
                    VStack(alignment: .leading, spacing: 14) {
                        Toggle(isOn: $freeOnly) {
                            SetupRow(title: "Free articles only", detail: "Hide stories behind a paywall", symbol: "lock.open")
                        }
                        Divider()
                        VStack(alignment: .leading, spacing: 10) {
                            SetupRow(title: "Start in", detail: "All news, or stock news only", symbol: "arrow.left.arrow.right")
                            Picker(selection: $stocksOnly) {
                                Text("News").tag(false)
                                Text("Stocks").tag(true)
                            } label: {
                                Text("Start in")
                            }
                            .pickerStyle(.segmented)
                        }
                    }
                    .panel()
                }
                VStack(alignment: .leading, spacing: 14) {
                    SetupHeading(title: "Notifications", detail: Text("Only what you turn on."))
                    VStack(alignment: .leading, spacing: 14) {
                        Toggle(isOn: Binding(get: { alertsOn }, set: { value in
                            Task {
                                await changeAlerts(to: value)
                            }
                        })) {
                            SetupRow(title: "Alerts", detail: "Big moves, announcements and results for your stocks", symbol: "bell.badge")
                        }
                        Divider()
                        Toggle(isOn: Binding(get: { morningOn }, set: { value in
                            Task {
                                await changeMorning(to: value)
                            }
                        })) {
                            SetupRow(title: "Morning and evening briefing", detail: "Before the open and after the close", symbol: "sunrise")
                        }
                        Divider()
                        Toggle(isOn: Binding(get: { liveActivities }, set: { value in
                            Task {
                                await changeLiveActivities(to: value)
                            }
                        })) {
                            SetupRow(title: "Live Activities", detail: "HCA live on the Lock Screen", symbol: "dot.radiowaves.left.and.right")
                        }
                        if isDenied || isLiveActivitiesBlocked {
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
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $isPicking) {
            CompanyPicker()
        }
        .task {
            if !desk.hasLoaded {
                await desk.load(language: locale.language.languageCode?.identifier ?? "da")
            }
        }
    }

    private func changeAlerts(to value: Bool) async {
        if value {
            let granted = await RadarAlerts.enable()
            alertsOn = granted
            isDenied = !granted
        } else {
            RadarAlerts.disable()
            alertsOn = false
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

    private func changeLiveActivities(to value: Bool) async {
        if value {
            isLiveActivitiesBlocked = !LiveActivities.isAllowed
            liveActivities = !isLiveActivitiesBlocked
        } else {
            liveActivities = false
            isLiveActivitiesBlocked = false
            await LiveActivities.disable()
        }
    }
}

private struct SetupHeading: View {
    let title: LocalizedStringKey
    let detail: Text

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.title3.weight(.bold))
            detail
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
    }
}

private struct SetupRow: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let symbol: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(.tint, in: .rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct FollowTile: View {
    let company: Company
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                CompanyAvatar(company: company, size: 48)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: isOn ? "checkmark.circle.fill" : "plus.circle.fill")
                            .font(.system(size: 20))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.gray))
                            .background(Circle().fill(Color(.secondarySystemGroupedBackground)).padding(-2))
                            .offset(x: 6, y: 6)
                            .contentTransition(.symbolEffect(.replace))
                    }
                Text(verbatim: company.name)
                    .font(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .foregroundStyle(isOn ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: company.name))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
