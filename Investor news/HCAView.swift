import SwiftUI

struct HCAView: View {
    @Environment(\.locale) private var locale
    @State private var upcoming = Feed(fetch: { cursor in try await InderesAPI.presentations(upcoming: true, after: cursor) })
    @State private var past = Feed(fetch: { cursor in try await InderesAPI.presentations(upcoming: false, after: cursor) })
    @State private var morgenbors = Feed(fetch: { cursor in try await InderesAPI.morgenborsEpisodes(after: cursor) })
    @State private var reports = Feed(fetch: { cursor in try await InderesAPI.reports(after: cursor) })
    @State private var search = GlobalSearch()

    private var next: [Presentation] {
        var seen = Set<String>()
        return (past.items.filter { $0.isLive == true } + upcoming.items).filter { seen.insert($0.id).inserted }
    }

    private var earlier: [Presentation] {
        past.items.filter { $0.isLive != true }
    }

    private var hasContent: Bool {
        !upcoming.items.isEmpty || !past.items.isEmpty || !reports.items.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 36) {
                    let next = next
                    let earlier = earlier

                    if hasContent {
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
                            SectionTitle(title: "All upcoming") {
                                upcomingArchive
                            }
                            Shelf(fraction: 3) {
                                ForEach(next.dropFirst()) { presentation in
                                    PresentationLink(presentation: presentation) {
                                        UpcomingTile(presentation: presentation)
                                    }
                                }
                            }
                        }
                    }

                    let latest = Array(reports.items.prefix(3))
                    if let newest = latest.first {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionTitle(title: "Latest research") {
                                researchArchive
                            }
                            ReportLink(report: newest) {
                                ContentCard(
                                    imageURL: newest.imgUrl,
                                    title: newest.title,
                                    caption: newest.createdAt.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)),
                                    company: newest.company
                                )
                            }
                            let pair = Array(latest.dropFirst())
                            if !pair.isEmpty {
                                HStack(alignment: .top, spacing: 12) {
                                    ForEach(pair) { report in
                                        ReportLink(report: report) {
                                            SmallCard(imageURL: report.imgUrl, company: report.company?.name, date: day(report.createdAt), title: report.title)
                                        }
                                    }
                                    if pair.count == 1 {
                                        Color.clear
                                            .frame(maxWidth: .infinity)
                                    }
                                }
                            }
                        }
                    }

                    if !earlier.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionTitle(title: "Latest presentations") {
                                presentationsArchive
                            }
                            Shelf(fraction: 2) {
                                ForEach(earlier.prefix(10)) { presentation in
                                    PresentationLink(presentation: presentation) {
                                        SmallCard(imageURL: presentation.imgUrl, company: presentation.company?.name, date: day(presentation.liveTime), title: presentation.title)
                                    }
                                }
                            }
                        }
                    }

                    if !morgenbors.items.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionTitle(title: "Morgenbørs") {
                                morgenborsArchive
                            }
                            Shelf(fraction: 2) {
                                ForEach(morgenbors.items.prefix(10)) { episode in
                                    PresentationLink(presentation: episode) {
                                        SmallCard(imageURL: episode.imgUrl, company: nil, date: day(episode.liveTime), title: episode.title)
                                    }
                                }
                            }
                        }
                    }

                    if hasContent {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionTitle(title: "Archive")
                            VStack(spacing: 12) {
                                NavigationLink {
                                    researchArchive
                                } label: {
                                    ArchiveRow(title: "Research", subtitle: "Every analysis and report") {
                                        SymbolTile(symbol: "doc.text")
                                    }
                                }
                                Divider()
                                NavigationLink {
                                    presentationsArchive
                                } label: {
                                    ArchiveRow(title: "Presentations", subtitle: "Earlier company presentations") {
                                        SymbolTile(symbol: "play.rectangle")
                                    }
                                }
                                Divider()
                                NavigationLink {
                                    morgenborsArchive
                                } label: {
                                    ArchiveRow(title: "Morgenbørs", subtitle: "Every episode") {
                                        Image("MorgenborsCover")
                                            .resizable()
                                            .scaledToFill()
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .panel()
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(Color(.canvas))
            .overlay {
                if !hasContent {
                    if let error = past.error ?? reports.error ?? upcoming.error {
                        ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error.localizedDescription))
                    } else if past.hasLoaded && upcoming.hasLoaded && reports.hasLoaded {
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
            .pageTitle(Text(verbatim: "HCA"))
            .expandingSearch(text: $search.query, prompt: "Search companies and content")
            .task(id: search.query) {
                await search.update()
            }
        }
    }

    private var upcomingArchive: some View {
        ArchivePage(title: "Upcoming", feed: upcoming, date: \.liveTime) { presentation in
            PresentationLink(presentation: presentation) {
                CompactRow(
                    imageURL: presentation.imgUrl,
                    company: presentation.company?.name,
                    date: presentation.liveTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(locale)),
                    title: presentation.title
                )
            }
        }
    }

    private var researchArchive: some View {
        ArchivePage(title: "Research", feed: reports, date: \.createdAt) { report in
            ReportLink(report: report) {
                CompactRow(imageURL: report.imgUrl, company: report.company?.name, date: day(report.createdAt), title: report.title)
            }
        }
    }

    private var presentationsArchive: some View {
        ArchivePage(title: "Presentations", feed: past, date: \.liveTime, include: { $0.isLive != true }) { presentation in
            PresentationLink(presentation: presentation) {
                CompactRow(imageURL: presentation.imgUrl, company: presentation.company?.name, date: day(presentation.liveTime), title: presentation.title)
            }
        }
    }

    private var morgenborsArchive: some View {
        ArchivePage(title: "Morgenbørs", feed: morgenbors, date: \.liveTime) { episode in
            PresentationLink(presentation: episode) {
                CompactRow(
                    imageURL: episode.imgUrl,
                    company: nil,
                    date: episode.liveTime.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(locale)),
                    title: episode.title
                )
            }
        }
    }

    private func load() async {
        async let upcomingLoad: Void = upcoming.reload()
        async let pastLoad: Void = past.reload()
        async let episodesLoad: Void = morgenbors.reload()
        async let reportsLoad: Void = reports.reload()
        _ = await (upcomingLoad, pastLoad, episodesLoad, reportsLoad)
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

    private func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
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

private struct ReportLink<Label: View>: View {
    let report: Report
    @ViewBuilder let label: () -> Label

    var body: some View {
        NavigationLink {
            ReportDetailView(report: report)
        } label: {
            label()
        }
        .buttonStyle(.plain)
    }
}

private struct ArchiveRow<Icon: View>: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        HStack(spacing: 12) {
            icon()
                .frame(width: 44, height: 44)
                .clipShape(.rect(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.semibold))
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(.rect)
    }
}

private struct SymbolTile: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.title3.weight(.semibold))
            .foregroundStyle(.tint)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.tint.opacity(0.12))
    }
}

private struct ArchivePage<Item: Identifiable, Row: View>: View {
    let title: LocalizedStringKey
    let feed: Feed<Item>
    let date: KeyPath<Item, Date>
    var include: (Item) -> Bool = { _ in true }
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                MonthGroups(items: feed.items.filter(include), date: date, row: row)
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
        .pageTitle(Text(title))
    }
}

#Preview {
    HCAView()
}
