import Foundation
import Observation

@Observable
final class Backlog<Item: Identifiable> {
    private(set) var items: [Item] = []
    private var nextCursor: String?
    private var isExhausted = false
    private let ascending: Bool
    private let date: (Item) -> Date
    private let fetch: (String?) async throws -> Page<Item>

    init(ascending: Bool = false, date: @escaping (Item) -> Date, fetch: @escaping (String?) async throws -> Page<Item>) {
        self.ascending = ascending
        self.date = date
        self.fetch = fetch
    }

    func load(through day: DateInterval) async throws {
        while !isExhausted {
            if let last = items.last {
                let lastDate = date(last)
                if ascending ? lastDate >= day.end : lastDate < day.start { return }
            }
            let page = try await fetch(nextCursor)
            try Task.checkCancellation()
            items += page.items
            nextCursor = page.nextCursor
            isExhausted = page.nextCursor == nil
        }
    }

    func items(on day: DateInterval) -> [Item] {
        items.filter { day.start <= date($0) && date($0) < day.end }
    }
}
