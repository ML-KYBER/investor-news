import SwiftUI

struct ResearchView: View {
    @Environment(\.locale) private var locale
    @State private var feed = Feed(fetch: { cursor in try await InderesAPI.reports(after: cursor) })
    @State private var search = GlobalSearch()

    var body: some View {
        NavigationStack {
            FeedList(feed: feed, emptyTitle: "No research yet") { report in
                NavigationLink {
                    ReportDetailView(report: report)
                } label: {
                    ContentCard(
                        imageURL: report.imgUrl,
                        title: report.title,
                        caption: report.createdAt.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)),
                        company: report.company
                    )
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
}

#Preview {
    ResearchView()
}
