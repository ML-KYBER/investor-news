import SwiftUI

struct AccountView: View {
    @Environment(VideosyncAccount.self) private var account
    @State private var inderes = InderesAccount.shared
    @AppStorage(RadarProfile.key) private var profile = RadarProfile.investor
    @State private var isLoggingInToInderes = false
    @State private var isLoggingIn = false
    @State private var hasSignUpDetails = !RegistrationAnswers.isEmpty

    var body: some View {
        List {
            Section {
                StaffToggle()
            }
            Section {
                ProfileOptions(profile: $profile)
            } header: {
                Text("Profile")
            } footer: {
                Text("The profile sets the order and depth of the briefing. The facts are the same.")
            }
            Section {
                if inderes.isLoggedIn {
                    AccountRow(name: inderes.name ?? inderes.email ?? "Inderes", detail: inderes.name != nil ? inderes.email : nil, symbol: "person.crop.circle.fill")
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
                    Button {
                        isLoggingInToInderes = true
                    } label: {
                        SettingsRow("Log in with Inderes", symbol: "person.badge.key.fill", value: Text("Coming soon"))
                    }
                    .disabled(true)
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
                    AccountRow(name: account.email ?? "Videosync", detail: account.accountName, symbol: "play.rectangle.fill")
                    Button("Log out", role: .destructive) {
                        Task {
                            await account.signOut()
                        }
                    }
                } else {
                    Button {
                        isLoggingIn = true
                    } label: {
                        SettingsRow("Log in to Videosync", symbol: "play.rectangle.fill")
                    }
                }
            } header: {
                Text(verbatim: "Videosync")
            } footer: {
                Text("For HCA staff. Gives access to statistics and registrations for HCA's events.")
            }
            Section {
                Button("Forget sign-up details", role: .destructive) {
                    forgetSignUpDetails()
                }
                .disabled(!hasSignUpDetails)
            } footer: {
                Text("Your sign-up answers, like name and email, are kept on this iPhone to fill in the next sign-up.")
            }
        }
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isLoggingIn) {
            VideosyncLoginView()
        }
        .sheet(isPresented: $isLoggingInToInderes) {
            InderesLoginView()
        }
    }

    private func forgetSignUpDetails() {
        RegistrationAnswers.forget()
        hasSignUpDetails = false
    }
}

private struct AccountRow: View {
    let name: String
    let detail: String?
    let symbol: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(.tint, in: .rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                if let detail {
                    Text(verbatim: detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct StaffToggle: View {
    @AppStorage(RadarProfile.staffKey) private var isStaff = false

    var body: some View {
        Toggle(isOn: $isStaff) {
            HStack(spacing: 14) {
                Image(systemName: "building.2.crop.circle")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text("HCA staff")
                        .font(.headline)
                    Text("HCA's clients on top of your stocks: who reports, who is in the media, who moved, and sign-ups for events.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

struct ProfileOptions: View {
    @Binding var profile: RadarProfile
    var onSelect: (() -> Void)? = nil

    var body: some View {
        ForEach(RadarProfile.allCases) { option in
            Button {
                profile = option
                onSelect?()
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: option.symbol)
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .frame(width: 36)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(option.title)
                            .font(.headline)
                        Text(option.detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if option == profile {
                        Image(systemName: "checkmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                }
                .padding(.vertical, 4)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(option == profile ? .isSelected : [])
        }
    }
}
