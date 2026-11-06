import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(VideosyncAccount.self) private var account
    @State private var isLoggingIn = false
    @State private var inderes = InderesAccount.shared
    @State private var isLoggingInToInderes = false
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("language") private var language = AppLanguage.preferred
    @AppStorage(LiveActivities.key) private var liveActivities = false
    @AppStorage(RadarProfile.key) private var profile = RadarProfile.investor
    @State private var isLiveActivitiesBlocked = false
    @Environment(\.openURL) private var openURL

    private var version: String {
        let info = Bundle.main.infoDictionary
        let marketing = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return "\(marketing) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(Appearance.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    Picker("Language", selection: $language) {
                        ForEach(AppLanguage.allCases) { option in
                            Text(verbatim: option.name).tag(option)
                        }
                    }
                }
                Section {
                    Toggle("Live Activities", isOn: Binding(get: { liveActivities }, set: { value in
                        Task {
                            await changeLiveActivities(to: value)
                        }
                    }))
                    if isLiveActivitiesBlocked {
                        Button("Live Activities are off for the app. Turn them on in Settings.") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        }
                        .font(.footnote)
                    }
                } footer: {
                    Text("Follow HCA's presentations and Morgenbørs on the Lock Screen and in the Dynamic Island while they're live.")
                }
                Section {
                    Picker("Profile", selection: $profile) {
                        ForEach(RadarProfile.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    NavigationLink("Data basis") {
                        UniverseDataPage()
                    }
                } header: {
                    Text(verbatim: "Radar")
                } footer: {
                    Text(profile.detail)
                }
                Section {
                    if inderes.isLoggedIn {
                        LabeledContent("Logged in", value: inderes.name ?? inderes.email ?? "Inderes")
                        if let email = inderes.email, inderes.name != nil {
                            LabeledContent("Email", value: email)
                        }
                        LabeledContent("Followed companies", value: "\(inderes.following.count)")
                        Button {
                            Task {
                                await inderes.sync()
                            }
                        } label: {
                            HStack {
                                Text("Sync now")
                                if inderes.isSyncing {
                                    Spacer()
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(inderes.isSyncing)
                        Button("Log out", role: .destructive) {
                            inderes.signOut()
                        }
                    } else {
                        Button("Log in with Inderes") {
                            isLoggingInToInderes = true
                        }
                    }
                    if let problem = inderes.problem {
                        Text(problem.message)
                            .font(.footnote)
                            .foregroundStyle(.red)
                        if !inderes.report.isEmpty {
                            NavigationLink("Details") {
                                InderesReportView(lines: inderes.report)
                            }
                        }
                    }
                } header: {
                    Text(verbatim: "Inderes")
                } footer: {
                    Text("Brings the companies you follow on inderes.dk into your Radar. You stay logged in on this iPhone until you log out.")
                }
                Section {
                    if account.isLoggedIn {
                        LabeledContent("Logged in", value: account.email ?? "Videosync")
                        if let accountName = account.accountName {
                            LabeledContent("Account", value: accountName)
                        }
                        Button("Log out", role: .destructive) {
                            Task {
                                await account.signOut()
                            }
                        }
                    } else {
                        Button("Log in to Videosync") {
                            isLoggingIn = true
                        }
                    }
                } header: {
                    Text(verbatim: "Videosync")
                } footer: {
                    Text("Gives access to statistics and registrations for HCA's events.")
                }
                Section("About") {
                    LabeledContent("Version", value: version)
                }
            }
            .sheet(isPresented: $isLoggingIn) {
                VideosyncLoginView()
            }
            .sheet(isPresented: $isLoggingInToInderes) {
                InderesLoginView()
            }
            .navigationTitle("Settings")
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
        .environment(VideosyncAccount.shared)
}
