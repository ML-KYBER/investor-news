import SwiftUI

@Observable
final class InderesAccount {
    static let shared = InderesAccount()
    private static let profileKey = "inderesProfile"

    enum Problem: Equatable {
        case offline

        var message: LocalizedStringResource {
            switch self {
            case .offline: "Couldn't reach Inderes."
            }
        }
    }

    private struct Profile: Codable {
        var name: String?
        var email: String?
        var following: [Company]
    }

    private(set) var isLoggedIn: Bool
    private(set) var name: String?
    private(set) var email: String?
    private(set) var following: [Company]
    private(set) var isSyncing = false
    private(set) var problem: Problem?
    private var syncedAt: Date?

    init() {
        let stored = Demo.isOn ? UserDefaults.standard.data(forKey: Self.profileKey) : nil
        let profile = stored.flatMap { try? JSONDecoder().decode(Profile.self, from: $0) }
        isLoggedIn = profile != nil
        name = profile?.name
        email = profile?.email
        following = profile?.following ?? []
    }

    func signInWithSample() async -> Bool {
        guard Demo.isOn else { return false }
        name = SampleInderes.name
        email = SampleInderes.email
        isLoggedIn = true
        guard await sync() else {
            let failure = problem
            signOut()
            problem = failure
            return false
        }
        return true
    }

    func syncIfStale() async {
        guard isLoggedIn, syncedAt.map({ $0.timeIntervalSinceNow < -600 }) ?? true else { return }
        await sync()
    }

    @discardableResult
    func sync() async -> Bool {
        guard isLoggedIn, !isSyncing else { return false }
        isSyncing = true
        defer { isSyncing = false }
        syncedAt = .now
        guard let found = try? await InderesAPI.companies(SampleInderes.slugs), !found.isEmpty else {
            problem = .offline
            return false
        }
        guard isLoggedIn else { return false }
        following = SampleInderes.slugs.compactMap { found[$0] }
        problem = nil
        saveProfile()
        Watchlist.shared.sync(inderes: following)
        return true
    }

    func signOut() {
        guard isLoggedIn else { return }
        isLoggedIn = false
        name = nil
        email = nil
        following = []
        syncedAt = nil
        problem = nil
        UserDefaults.standard.removeObject(forKey: Self.profileKey)
        Watchlist.shared.sync(inderes: [])
    }

    private func saveProfile() {
        UserDefaults.standard.set(try? JSONEncoder().encode(Profile(name: name, email: email, following: following)), forKey: Self.profileKey)
    }
}

extension InderesAPI {
    static func companies(_ slugs: [String]) async throws -> [String: Company] {
        let declarations = slugs.indices.map { "$s\($0): String" }.joined(separator: ", ")
        let body = slugs.indices.map { "c\($0): company(companySlug: $s\($0)) { name slug squareLogoUrl }" }.joined(separator: " ")
        let variables = Dictionary(uniqueKeysWithValues: slugs.enumerated().map { ("s\($0.offset)", $0.element) })
        let payload: [String: Company?] = try await send(query: "query(\(declarations)) { \(body) }", variables: variables)
        var result: [String: Company] = [:]
        for (index, slug) in slugs.enumerated() {
            if let company = payload["c\(index)"] ?? nil {
                result[slug] = company
            }
        }
        return result
    }
}

struct InderesLoginView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var account = InderesAccount.shared
    @State private var isFinishing = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "person.crop.circle.badge.checkmark")
                    .font(.system(size: 52, weight: .medium))
                    .foregroundStyle(.tint)
                DemoBadge()
                VStack(spacing: 6) {
                    Text(verbatim: SampleInderes.name)
                        .font(.title3.weight(.semibold))
                    Text(verbatim: SampleInderes.email)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text("The sample account follows six companies. Logging in brings them into your Radar. Nothing is sent to Inderes about you.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    logIn()
                } label: {
                    Group {
                        if isFinishing {
                            ProgressView("Fetching your companies")
                        } else {
                            Text("Log in with the sample account")
                                .font(.body.weight(.semibold))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .disabled(isFinishing)
                Spacer(minLength: 0)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.canvas))
            .alert("Couldn't log in", isPresented: $failed) {
                Button("OK") {}
            } message: {
                if let problem = account.problem {
                    Text(problem.message)
                }
            }
            .navigationTitle(Text(verbatim: "Inderes"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func logIn() {
        isFinishing = true
        Task {
            if await account.signInWithSample() {
                dismiss()
            } else {
                failed = true
            }
            isFinishing = false
        }
    }
}
