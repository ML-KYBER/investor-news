import SwiftUI

struct ResearchView: View {
    @Environment(\.locale) private var locale
    @State private var feed = Feed(fetch: { cursor in try await InderesAPI.reports(after: cursor) })
    @State private var search = GlobalSearch()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    let items = feed.items
                    if let newest = items.first {
                        link(newest) {
                            ContentCard(
                                imageURL: newest.imgUrl,
                                title: newest.title,
                                caption: newest.createdAt.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)),
                                company: newest.company
                            )
                        }
                    }

                    let pair = Array(items.dropFirst().prefix(2))
                    if !pair.isEmpty {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(pair) { report in
                                link(report) {
                                    SmallCard(imageURL: report.imgUrl, company: report.company?.name, date: short(report), title: report.title)
                                }
                            }
                            if pair.count == 1 {
                                Color.clear
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }

                    MonthGroups(items: Array(items.dropFirst(3)), date: \.createdAt) { report in
                        link(report) {
                            CompactRow(imageURL: report.imgUrl, company: report.company?.name, date: short(report), title: report.title)
                        }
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
                if feed.items.isEmpty {
                    if let error = feed.error {
                        ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error.localizedDescription))
                    } else if feed.hasLoaded {
                        ContentUnavailableView("No research yet", systemImage: "tray")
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
            .searchResults(search)
            .pageTitle(Text("Research"))
            .expandingSearch(text: $search.query, prompt: "Search companies and content")
            .task(id: search.query) {
                await search.update()
            }
        }
    }

    private func link<Label: View>(_ report: Report, @ViewBuilder label: () -> Label) -> some View {
        NavigationLink {
            ReportDetailView(report: report)
        } label: {
            label()
        }
        .buttonStyle(.plain)
    }

    private func short(_ report: Report) -> String {
        report.createdAt.formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }
}

#Preview {
    ResearchView()
}
