import SwiftUI

struct FeedList<Item: Identifiable, Header: View, Row: View>: View {
    let feed: Feed<Item>
    let emptyTitle: LocalizedStringKey
    var showsEmptyState = true
    @ViewBuilder let header: () -> Header
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 28) {
                header()
                ForEach(feed.items) { item in
                    row(item)
                        .buttonStyle(.plain)
                }
                if feed.canLoadMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .task(id: feed.items.count) {
                            await feed.loadMore()
                        }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if feed.items.isEmpty && showsEmptyState {
                if let error = feed.error {
                    ContentUnavailableView(
                        "Couldn't load",
                        systemImage: "wifi.exclamationmark",
                        description: Text(error.localizedDescription)
                    )
                } else if feed.hasLoaded {
                    ContentUnavailableView(emptyTitle, systemImage: "tray")
                } else {
                    ProgressView()
                }
            }
        }
        .refreshable {
            await feed.reload()
        }
        .task {
            if !feed.hasLoaded {
                await feed.reload()
            }
        }
    }
}

extension FeedList where Header == EmptyView {
    init(feed: Feed<Item>, emptyTitle: LocalizedStringKey, @ViewBuilder row: @escaping (Item) -> Row) {
        self.init(feed: feed, emptyTitle: emptyTitle, header: { EmptyView() }, row: row)
    }
}
