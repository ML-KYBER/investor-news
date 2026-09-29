import Foundation
import Observation

@Observable
final class FeedSearch<Item: Identifiable> {
    var query = ""
    private(set) var results: Feed<Item>?
    private(set) var companies: [CompanySummary] = []
    private let fetch: (String, String?) async throws -> Page<Item>

    var isActive: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    init(fetch: @escaping (String, String?) async throws -> Page<Item>) {
        self.fetch = fetch
    }

    func update() async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else {
            results = nil
            companies = []
            return
        }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        let fetch = fetch
        results = Feed(fetch: { cursor in try await fetch(term, cursor) })
        let found = try? await InderesAPI.searchCompanies(term)
        guard !Task.isCancelled else { return }
        companies = found ?? []
    }
}
