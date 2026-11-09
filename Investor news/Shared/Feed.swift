import Foundation
import Observation

@Observable
final class Feed<Item: Identifiable> {
    private(set) var items: [Item] = []
    private(set) var error: (any Error)?
    private(set) var hasLoaded = false
    private var nextCursor: String?
    private(set) var isLoading = false
    private let fetch: (String?) async throws -> Page<Item>

    var canLoadMore: Bool { nextCursor != nil }

    init(fetch: @escaping (String?) async throws -> Page<Item>) {
        self.fetch = fetch
    }

    func reload() async {
        await load(after: nil)
    }

    func loadMore() async {
        guard let nextCursor else { return }
        await load(after: nextCursor)
    }

    private func load(after cursor: String?) async {
        guard !isLoading else { return }
        isLoading = true
        error = nil
        defer { isLoading = false }

        do {
            var page = try await fetch(cursor)
            for _ in 1..<5 {
                guard page.items.isEmpty, let next = page.nextCursor else { break }
                page = try await fetch(next)
            }
            items = cursor == nil ? page.items : items + page.items
            nextCursor = page.nextCursor
            error = nil
        } catch is CancellationError {
            return
        } catch let error as URLError where error.code == .cancelled {
            return
        } catch {
            self.error = error
        }
        hasLoaded = true
    }
}
