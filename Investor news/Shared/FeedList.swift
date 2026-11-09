import SwiftUI

struct FeedList<Item: Identifiable, Content: View>: View {
    let feed: Feed<Item>
    let emptyTitle: LocalizedStringKey
    var symbol = "tray"
    @ViewBuilder let content: ([Item]) -> Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 32) {
                content(feed.items)
                if feed.canLoadMore {
                    if feed.error != nil {
                        Button("Try again") {
                            Task {
                                await feed.loadMore()
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .task(id: feed.items.count) {
                                await feed.loadMore()
                            }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if feed.items.isEmpty {
                if let error = feed.error {
                    ContentUnavailableView(
                        "Couldn't load",
                        systemImage: "wifi.exclamationmark",
                        description: Text(error.localizedDescription)
                    )
                } else if feed.hasLoaded && !feed.isLoading {
                    ContentUnavailableView(emptyTitle, systemImage: symbol)
                } else if !feed.hasLoaded {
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
