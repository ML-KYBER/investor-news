import SwiftUI
import TipKit
import UserNotifications

enum Welcome {
    static let key = "welcomeSeen"
}

enum WelcomePage: Int, CaseIterable, Identifiable {
    case welcome, radar

    var id: Int { rawValue }

    var chapter: LocalizedStringKey {
        switch self {
        case .welcome: "Welcome"
        case .radar: "Radar"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .welcome: "Investor news: HCA, the market and your stocks in one app"
        case .radar: "Your own radar"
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
        case .radar:
            [
                WelcomeLine(symbol: "star", text: "Follow companies with Follow on their page"),
                WelcomeLine(symbol: "sunrise", text: "A morning briefing written for your stocks"),
                WelcomeLine(symbol: "flame", text: "Why a stock moves, and how much the media write about it"),
                WelcomeLine(symbol: "bell.badge", text: "Alerts for big moves, announcements, results and insider trades"),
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

    private var permissions: Int {
        setup + 1
    }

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
                WelcomePermissions()
                    .tag(permissions)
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
                ForEach(0...permissions, id: \.self) { index in
                    Capsule()
                        .fill(index <= page ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                        .frame(height: 4)
                }
            }
            .animation(.smooth, value: page)
            .accessibilityElement()
            .accessibilityLabel(Text("Page \(page + 1) of \(permissions + 1)"))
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
            if page < permissions {
                withAnimation(.smooth) {
                    page += 1
                }
            } else {
                finish()
            }
        } label: {
            Group {
                if page == setup - 1 {
                    Text("Make the app yours")
                } else if page < permissions {
                    Text("Next")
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
    @State private var isRetrying = false
    @AppStorage(NewsSource.freeOnlyKey) private var freeOnly = false
    @AppStorage(NewsSource.stocksOnlyKey) private var stocksOnly = false
    @Environment(\.locale) private var locale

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
}

private enum PermissionState {
    case ask, allowed, denied
}

private struct WelcomePermissions: View {
    @AppStorage(RadarAlerts.key) private var alertsOn = false
    @AppStorage(MorningBriefing.key) private var morningOn = false
    @AppStorage(LiveActivities.key) private var liveActivities = false
    @State private var notifications = PermissionState.ask
    @State private var live = PermissionState.ask
    @State private var calendar = PermissionState.ask
    @State private var isAsking = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Permissions")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                    Text("Let the app keep you posted")
                        .font(.largeTitle.weight(.bold))
                    Text("iOS asks before the app may do these things. Here is what each one is for. You can change them any time in Settings.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                VStack(spacing: 16) {
                    PermissionCard(title: "Notifications", reason: "Tells you when one of your stocks moves a lot, publishes an announcement or reports results. Also brings the morning and evening briefing and a reminder before HCA presentations you signed up for.", symbol: "bell.badge", state: notifications, isAsking: isAsking) {
                        Task {
                            await allowNotifications()
                        }
                    } extra: {
                        if notifications == .allowed {
                            Divider()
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
                        }
                    }
                    PermissionCard(title: "Live Activities", reason: "Shows HCA's live presentations and Morgenbørs on the Lock Screen and in the Dynamic Island while they run.", symbol: "dot.radiowaves.left.and.right", state: live, isAsking: isAsking) {
                        liveActivities = true
                        live = .allowed
                    } extra: {
                        EmptyView()
                    }
                    PermissionCard(title: "Calendar", reason: "Adds results, general meetings and dividends for your stocks, and the HCA presentations you signed up for, to a calendar of its own called Investor news.", symbol: "calendar", state: calendar, isAsking: isAsking) {
                        Task {
                            await allowCalendar()
                        }
                    } extra: {
                        EmptyView()
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .task {
            await refresh()
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                Task {
                    await refresh()
                }
            }
        }
    }

    private func refresh() async {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined:
            notifications = .ask
        case .denied:
            notifications = .denied
        default:
            notifications = alertsOn || morningOn ? .allowed : .ask
        }
        live = !LiveActivities.isAllowed ? .denied : liveActivities ? .allowed : .ask
        calendar = CalendarSync.isDenied ? .denied : CalendarSync.shared.isOn && CalendarSync.shared.hasAccess ? .allowed : .ask
    }

    private func allowNotifications() async {
        isAsking = true
        let granted = await RadarAlerts.enable()
        if granted {
            alertsOn = true
            morningOn = await MorningBriefing.enable()
        }
        withAnimation(.snappy) {
            notifications = granted ? .allowed : .denied
        }
        isAsking = false
    }

    private func allowCalendar() async {
        isAsking = true
        let granted = await CalendarSync.shared.enable()
        withAnimation(.snappy) {
            calendar = granted ? .allowed : CalendarSync.isDenied ? .denied : .ask
        }
        isAsking = false
    }

    private func changeAlerts(to value: Bool) async {
        if value {
            alertsOn = await RadarAlerts.enable()
        } else {
            RadarAlerts.disable()
            alertsOn = false
        }
    }

    private func changeMorning(to value: Bool) async {
        if value {
            morningOn = await MorningBriefing.enable()
        } else {
            MorningBriefing.disable()
            morningOn = false
        }
    }
}

private struct PermissionCard<Extra: View>: View {
    let title: LocalizedStringKey
    let reason: LocalizedStringKey
    let symbol: String
    let state: PermissionState
    let isAsking: Bool
    let allow: () -> Void
    @ViewBuilder let extra: () -> Extra
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(.tint, in: .rect(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                    Text(reason)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            switch state {
            case .ask:
                Button(action: allow) {
                    Text("Allow")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
                .disabled(isAsking)
            case .allowed:
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
            case .denied:
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Turned off in iOS Settings.")
                            .foregroundStyle(.secondary)
                        Text("Open Settings")
                            .fontWeight(.semibold)
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            extra()
        }
        .panel()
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
