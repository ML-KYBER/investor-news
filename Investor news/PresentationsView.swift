import SwiftUI

struct PresentationsView: View {
    @Environment(\.locale) private var locale
    @State private var upcoming = Feed(fetch: { cursor in try await InderesAPI.presentations(upcoming: true, after: cursor) })
    @State private var past = Feed(fetch: { cursor in try await InderesAPI.presentations(upcoming: false, after: cursor) })
    @State private var morgenbors = Feed(fetch: { cursor in try await InderesAPI.morgenborsEpisodes(after: cursor) })
    @State private var search = GlobalSearch()

    private var next: [Presentation] {
        var seen = Set<String>()
        return (past.items.filter { $0.isLive == true } + upcoming.items).filter { seen.insert($0.id).inserted }
    }

    private var earlier: [Presentation] {
        past.items.filter { $0.isLive != true }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 36) {
                    let next = next
                    let earlier = earlier

                    if !next.isEmpty || !earlier.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionTitle(title: "Next live")
                            if let lead = next.first {
                                PresentationLink(presentation: lead) {
                                    card(lead)
                                }
                            } else {
                                Text("No upcoming presentations")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 4)
                            }
                        }
                    }

                    if next.count > 1 {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionTitle(title: "All upcoming")
                            Shelf(fraction: 3) {
                                ForEach(next.dropFirst()) { presentation in
                                    PresentationLink(presentation: presentation) {
                                        UpcomingTile(presentation: presentation)
                                    }
                                }
                            }
                        }
                    }

                    if !morgenbors.items.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionTitle(title: "Morgenbørs") {
                                MorgenborsPage(feed: morgenbors)
                            }
                            Shelf(fraction: 2) {
                                ForEach(morgenbors.items.prefix(10)) { episode in
                                    PresentationLink(presentation: episode) {
                                        SmallCard(imageURL: episode.imgUrl, company: nil, date: day(episode), title: episode.title)
                                    }
                                }
                            }
                        }
                    }

                    if !earlier.isEmpty {
                        SectionTitle(title: "Past")
                            .padding(.bottom, -22)
                        MonthGroups(items: earlier, date: \.liveTime) { presentation in
                            PresentationLink(presentation: presentation) {
                                CompactRow(imageURL: presentation.imgUrl, company: presentation.company?.name, date: day(presentation), title: presentation.title)
                            }
                        }
                    }

                    if past.canLoadMore && !earlier.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .task(id: past.items.count) {
                                await past.loadMore()
                            }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(Color(.canvas))
            .overlay {
                if next.isEmpty && earlier.isEmpty {
                    if let error = past.error ?? upcoming.error {
                        ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error.localizedDescription))
                    } else if past.hasLoaded && upcoming.hasLoaded {
                        ContentUnavailableView("No upcoming presentations", systemImage: "tray")
                    } else {
                        ProgressView()
                    }
                }
            }
            .refreshable {
                await load()
            }
            .task {
                if !past.hasLoaded {
                    await load()
                }
            }
            .searchResults(search)
            .pageTitle(Text("Live"))
            .expandingSearch(text: $search.query, prompt: "Search companies and content")
            .task(id: search.query) {
                await search.update()
            }
        }
    }

    private func load() async {
        async let upcomingLoad: Void = upcoming.reload()
        async let pastLoad: Void = past.reload()
        async let episodesLoad: Void = morgenbors.reload()
        _ = await (upcomingLoad, pastLoad, episodesLoad)
    }

    private func card(_ presentation: Presentation) -> some View {
        ContentCard(
            imageURL: presentation.imgUrl,
            title: presentation.title,
            caption: presentation.liveTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(locale)),
            isLive: presentation.isLive == true,
            isSignedUp: SignUps.shared.isUpcoming(presentation),
            isToday: Calendar.current.isDateInToday(presentation.liveTime),
            company: presentation.company
        )
    }

    private func day(_ presentation: Presentation) -> String {
        presentation.liveTime.formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }
}

private struct SectionTitle<Destination: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title3.weight(.bold))
            Spacer()
            if Destination.self != EmptyView.self {
                NavigationLink {
                    destination()
                } label: {
                    Text("Show all")
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
        .padding(.horizontal, 4)
    }
}

extension SectionTitle where Destination == EmptyView {
    init(title: LocalizedStringKey) {
        self.init(title: title, destination: { EmptyView() })
    }
}

private struct UpcomingTile: View {
    let presentation: Presentation
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ContentImage(url: presentation.imgUrl)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 14))
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 6) {
                        if presentation.isLive == true {
                            LiveBadge()
                        } else {
                            if Calendar.current.isDateInToday(presentation.liveTime) {
                                TodayBadge()
                            }
                            if SignUps.shared.isUpcoming(presentation) {
                                SignedUpBadge()
                            }
                        }
                    }
                    .padding(8)
                }
            VStack(alignment: .leading, spacing: 3) {
                RowCaption(
                    company: presentation.company?.name,
                    date: presentation.liveTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(locale))
                )
                Text(presentation.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 2)
        }
        .contentShape(.rect)
    }
}

private struct Shelf<Content: View>: View {
    let fraction: Int
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 12) {
                content()
                    .containerRelativeFrame(.horizontal, count: 5, span: fraction, spacing: 12)
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
    }
}

private struct PresentationLink<Label: View>: View {
    let presentation: Presentation
    @ViewBuilder let label: () -> Label

    var body: some View {
        NavigationLink {
            PresentationDetailView(presentation: presentation)
        } label: {
            label()
        }
        .buttonStyle(.plain)
    }
}

private struct MorgenborsPage: View {
    let feed: Feed<Presentation>
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                MonthGroups(items: feed.items, date: \.liveTime) { episode in
                    PresentationLink(presentation: episode) {
                        CompactRow(
                            imageURL: episode.imgUrl,
                            company: nil,
                            date: episode.liveTime.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(locale)),
                            title: episode.title
                        )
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
        .refreshable {
            await feed.reload()
        }
        .pageTitle(Text("Morgenbørs"))
    }
}

#Preview {
    PresentationsView()
}
