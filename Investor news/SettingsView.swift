import AuthenticationServices
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(VideosyncAccount.self) private var account
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var isLoggingIn = false
    @State private var inderes = InderesAccount.shared
    @State private var isLoggingInToInderes = false
    @State private var restreamError: String?
    private let restream = RestreamAccount.shared
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("language") private var language = AppLanguage.preferred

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
                        VStack(alignment: .leading, spacing: 4) {
                            Text(problem.message)
                                .foregroundStyle(.red)
                            if let detail = problem.detail {
                                Text(verbatim: detail)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.footnote)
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
                Section {
                    if restream.isConnected {
                        LabeledContent("Connected", value: restream.name ?? "Restream")
                        Button("Disconnect", role: .destructive) {
                            restream.disconnect()
                        }
                    } else {
                        Button("Connect Restream") {
                            Task {
                                await connectRestream()
                            }
                        }
                        .disabled(!restream.isConfigured)
                    }
                    if let restreamError {
                        Text(restreamError)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                } header: {
                    Text(verbatim: "Restream")
                } footer: {
                    if restream.isConfigured {
                        Text("Adds live viewers from YouTube, Facebook and X to each event's statistics.")
                    } else {
                        Text("Add Restream's client ID and secret to Secrets.swift to turn this on.")
                    }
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
}

extension SettingsView {
    private func connectRestream() async {
        let state = UUID().uuidString
        guard let url = restream.authorizationURL(state: state) else { return }
        do {
            let callback = try await webAuthenticationSession.authenticate(using: url, callbackURLScheme: "hca", preferredBrowserSession: .shared)
            try await restream.completeSignIn(callback: callback, state: state)
            restreamError = nil
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
        } catch {
            restreamError = error.localizedDescription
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
