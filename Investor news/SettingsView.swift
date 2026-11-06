import AuthenticationServices
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(VideosyncAccount.self) private var account
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var isLoggingIn = false
    @State private var restreamError: String?
    private let restream = RestreamAccount.shared
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("language") private var language = AppLanguage.preferred
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""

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
                    ForEach(NewsSource.all) { source in
                        Toggle(source.name, isOn: Binding(
                            get: { !NewsSource.hidden(in: hiddenSources).contains(source.name) },
                            set: { isOn in
                                var hidden = NewsSource.hidden(in: hiddenSources)
                                if isOn {
                                    hidden.remove(source.name)
                                } else {
                                    hidden.insert(source.name)
                                }
                                hiddenSources = hidden.sorted().joined(separator: "\n")
                            }
                        ))
                    }
                } header: {
                    Text("News sources")
                } footer: {
                    Text("Choose which sources show under News on Today.")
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
