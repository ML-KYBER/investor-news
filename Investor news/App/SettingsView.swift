import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("language") private var language = AppLanguage.preferred
    @AppStorage(NewsSource.freeOnlyKey) private var freeOnly = false
    @AppStorage(Demo.key) private var isDemo = true
    @State private var watchlist = Watchlist.shared
    @State private var showsWelcome = false

    private var version: String {
        let info = Bundle.main.infoDictionary
        let marketing = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return "\(marketing) (\(build))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        AccountView()
                    } label: {
                        AccountCard()
                    }
                }
                Section {
                    NavigationLink {
                        WatchlistEditor()
                    } label: {
                        SettingsRow("Your stocks", symbol: "star.fill", value: Text(verbatim: "\(watchlist.companies.count)"))
                    }
                    CalendarSettings()
                    NavigationLink {
                        UniverseDataPage()
                    } label: {
                        SettingsRow("Where the data comes from", symbol: "cylinder.split.1x2")
                    }
                } header: {
                    Text(verbatim: "Radar")
                } footer: {
                    Text("Calendar puts dates for your stocks and your HCA sign-ups into the Calendar app as \"Investor news\".")
                }
                Section {
                    Toggle(isOn: $freeOnly) {
                        SettingsRow("Free articles only", symbol: "lock.open")
                    }
                } header: {
                    Text("News")
                } footer: {
                    Text("Hides articles behind a paywall. A story from a paid outlet shows from a free one when it also covers it.")
                }
                Section {
                    Toggle(isOn: $isDemo) {
                        SettingsRow("Demo data", symbol: "testtube.2")
                    }
                } footer: {
                    Text("Shows samples in place of the parts that are not in the repository.")
                }
                .onChange(of: isDemo) {
                    if !isDemo {
                        InderesAccount.shared.signOut()
                    }
                    NewsStore.shared.reset()
                    PodcastStore.shared.reset()
                    LiveChannelPlayer.shared.stop()
                }
                NotificationSettings()
                Section("App") {
                    Picker(selection: $appearance) {
                        ForEach(Appearance.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    } label: {
                        SettingsRow("Appearance", symbol: "circle.lefthalf.filled")
                    }
                    .pickerStyle(.navigationLink)
                    Picker(selection: $language) {
                        ForEach(AppLanguage.allCases) { option in
                            Text(verbatim: option.name).tag(option)
                        }
                    } label: {
                        SettingsRow("Language", symbol: "globe")
                    }
                    .pickerStyle(.navigationLink)
                }
                Section {
                    Button {
                        AppTips.resetOnNextLaunch()
                        showsWelcome = true
                    } label: {
                        SettingsRow("Welcome tour", symbol: "sparkles")
                    }
                    .foregroundStyle(.primary)
                    SettingsRow("Version", symbol: "info.circle", value: Text(verbatim: version))
                } header: {
                    Text("About")
                } footer: {
                    Text("Shows HC Andersen Capital's content and Inderes' data, with their consent. Investor news is independent work and not a product of either.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .fullScreenCover(isPresented: $showsWelcome) {
                WelcomeFlow()
            }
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

struct SettingsRow: View {
    let title: LocalizedStringKey
    let symbol: String
    var value: Text?

    init(_ title: LocalizedStringKey, symbol: String, value: Text? = nil) {
        self.title = title
        self.symbol = symbol
        self.value = value
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(.tint, in: .rect(cornerRadius: 8))
            Text(title)
            Spacer(minLength: 8)
            if let value {
                value
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct AccountCard: View {
    @State private var inderes = InderesAccount.shared
    @AppStorage(RadarProfile.key) private var profile = RadarProfile.investor

    var body: some View {
        let name = inderes.name ?? inderes.email
        HStack(spacing: 16) {
            Image(systemName: profile.avatar)
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(.tint, in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                if let name {
                    Text(verbatim: name)
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                    Text(profile.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text(profile.title)
                        .font(.title3.weight(.semibold))
                }
                if inderes.isLoggedIn {
                    Text("Logged in to Inderes")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 6)
    }
}

private struct CalendarSettings: View {
    @State private var sync = CalendarSync.shared
    @State private var isDenied = false
    @State private var isFailed = false
    @State private var isLeftBehind = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Toggle(isOn: Binding(get: { sync.isOn }, set: { value in
            if value {
                Task {
                    let granted = await sync.enable()
                    isDenied = !granted && !sync.hasAccess
                    isFailed = !granted && sync.hasAccess
                    isLeftBehind = false
                }
            } else {
                isLeftBehind = !sync.disable()
                isDenied = false
                isFailed = false
            }
        })) {
            SettingsRow("Calendar", symbol: "calendar", value: sync.isOn && sync.eventCount > 0 ? Text(verbatim: "\(sync.eventCount)") : nil)
        }
        if isDenied {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } label: {
                Text("Calendar access is off for the app. Turn it on in Settings.")
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.leading)
            }
        }
        if isFailed {
            Text("The Investor news calendar couldn't be created. Turn on iCloud for Calendar and try again.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        if isLeftBehind {
            Text("The dates are still in the Investor news calendar. Check that the app may use your calendar, then turn it on and off again.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

private struct NotificationSettings: View {
    @AppStorage(RadarAlerts.key) private var alertsOn = false
    @AppStorage(MorningBriefing.key) private var morningOn = false
    @AppStorage(LiveActivities.key) private var liveActivities = false
    @State private var kinds = RadarAlerts.kinds
    @State private var isDenied = false
    @State private var isLiveActivitiesBlocked = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { alertsOn }, set: { value in
                Task {
                    await changeAlerts(to: value)
                }
            })) {
                SettingsRow("Alerts", symbol: "bell.badge.fill")
            }
            if alertsOn {
                NavigationLink {
                    AlertKindsPage(kinds: $kinds)
                } label: {
                    SettingsRow("Choose alerts", symbol: "slider.horizontal.3", value: Text("\(kinds.count) of \(AlertKind.allCases.count) alerts"))
                }
            }
            Toggle(isOn: Binding(get: { morningOn }, set: { value in
                Task {
                    await changeMorning(to: value)
                }
            })) {
                SettingsRow("Morning and evening briefing", symbol: "sunrise.fill")
            }
            Toggle(isOn: Binding(get: { liveActivities }, set: { value in
                Task {
                    await changeLiveActivities(to: value)
                }
            })) {
                SettingsRow("Live Activities", symbol: "dot.radiowaves.left.and.right")
            }
            if isDenied {
                openSettings("Notifications are off for the app. Turn them on in Settings.")
            }
            if isLiveActivitiesBlocked {
                openSettings("Live Activities are off for the app. Turn them on in Settings.")
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text("Radar alerts and the briefings arrive as notifications: the morning briefing before the market opens, the evening briefing after the close. Live Activities follow HCA's presentations and Morgenbørs on the Lock Screen and in the Dynamic Island while they're live.")
        }
    }

    private func openSettings(_ title: LocalizedStringKey) -> some View {
        Button {
            if let url = URL(string: UIApplication.openSettingsURLString) {
                openURL(url)
            }
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .multilineTextAlignment(.leading)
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
            isDenied = false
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
            isDenied = false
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

private struct AlertKindsPage: View {
    @Binding var kinds: Set<AlertKind>

    var body: some View {
        List {
            Section {
                AlertKindsList(kinds: $kinds)
            } footer: {
                Text("Alerts come only for the companies you follow.")
            }
        }
        .navigationTitle("Choose alerts")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SettingsButton: View {
    @State private var isShowingSettings = false

    var body: some View {
        Button {
            isShowingSettings = true
        } label: {
            Image(systemName: "person.crop.circle")
        }
        .accessibilityLabel("Settings")
        .sheet(isPresented: $isShowingSettings) {
            SettingsView()
        }
    }
}

#Preview {
    SettingsView()
}
