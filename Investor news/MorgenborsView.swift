import SwiftUI

struct MorgenborsView: View {
    @Environment(\.locale) private var locale
    @State private var feed = Feed(fetch: { cursor in try await InderesAPI.morgenborsEpisodes(after: cursor) })
    @State private var search = FeedSearch(fetch: { term, cursor in try await InderesAPI.searchMorgenbors(term, after: cursor) })

    var body: some View {
        NavigationStack {
            FeedList(feed: search.results ?? feed, emptyTitle: search.isActive ? "No results" : "No episodes yet", showsEmptyState: search.companies.isEmpty) {
                CompanyResults(companies: search.companies)
            } row: { episode in
                NavigationLink {
                    PresentationDetailView(presentation: episode)
                } label: {
                    ContentCard(
                        imageURL: episode.imgUrl,
                        title: episode.title,
                        caption: episode.liveTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(locale))
                    )
                }
            }
            .navigationTitle("Morgenbørs")
            .id(ObjectIdentifier(search.results ?? feed))
            .toolbarTitleDisplayMode(.inlineLarge)
            .expandingSearch(text: $search.query, prompt: "Search Morgenbørs")
            .task(id: search.query) {
                await search.update()
            }
        }
    }
}

#Preview {
    MorgenborsView()
}
