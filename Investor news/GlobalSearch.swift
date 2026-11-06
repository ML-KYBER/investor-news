import Observation
import SwiftUI

@Observable
final class GlobalSearch {
    enum Scope: CaseIterable, Identifiable {
        case all, companies, presentations, research, comments, videos

        var id: Self { self }

        var title: LocalizedStringKey {
            switch self {
            case .all: "All"
            case .companies: "Companies"
            case .presentations: "Presentations"
            case .research: "Research"
            case .comments: "News"
            case .videos: "Videos"
            }
        }
    }

    struct Results {
        let presentations: Feed<Presentation>
        let research: Feed<Report>
        let comments: Feed<Report>
        let videos: Feed<Presentation>

        var hasLoaded: Bool {
            presentations.hasLoaded && research.hasLoaded && comments.hasLoaded && videos.hasLoaded
        }

        var isEmpty: Bool {
            presentations.items.isEmpty && research.items.isEmpty && comments.items.isEmpty && videos.items.isEmpty
        }
    }

    var query = ""
    var scope = Scope.all
    private(set) var results: Results?
    private(set) var companies: [CompanySummary] = []
    private(set) var hasLoadedCompanies = false

    var term: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isActive: Bool {
        !term.isEmpty
    }

    var isLoading: Bool {
        guard let results else { return true }
        return !hasLoadedCompanies || !results.hasLoaded
    }

    var isEmpty: Bool {
        guard let results, !isLoading else { return false }
        return companies.isEmpty && results.isEmpty
    }

    func update() async {
        let term = term
        guard !term.isEmpty else {
            results = nil
            companies = []
            hasLoadedCompanies = false
            scope = .all
            return
        }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }

        let results = Results(
            presentations: Feed { try await InderesAPI.searchPresentations(term, after: $0) },
            research: Feed { try await InderesAPI.searchReports(term, after: $0) },
            comments: Feed { try await InderesAPI.searchComments(term, after: $0) },
            videos: Feed { try await InderesAPI.searchVideos(term, after: $0) }
        )
        self.results = results
        hasLoadedCompanies = false

        await withDiscardingTaskGroup { group in
            group.addTask { @MainActor in await results.presentations.reload() }
            group.addTask { @MainActor in await results.research.reload() }
            group.addTask { @MainActor in await results.comments.reload() }
            group.addTask { @MainActor in await results.videos.reload() }
            group.addTask { @MainActor in
                let found = try? await InderesAPI.searchCompanies(term)
                guard !Task.isCancelled else { return }
                self.companies = found ?? []
                self.hasLoadedCompanies = true
            }
        }
    }
}

struct GlobalSearchView: View {
    @Bindable var search: GlobalSearch
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ScopePicker(selection: $search.scope)

                if search.isEmpty {
                    ContentUnavailableView.search(text: search.term)
                } else if let results = search.results {
                    switch search.scope {
                    case .all:
                        overview(results)
                    case .companies:
                        if !search.companies.isEmpty {
                            divided(search.companies) { CompanyRow(summary: $0) }
                                .panel()
                        }
                    case .presentations:
                        PagedGrid(feed: results.presentations) { VideoGrid(items: $0) }
                    case .research:
                        PagedGrid(feed: results.research) { ReportGrid(items: $0) }
                    case .comments:
                        PagedResults(feed: results.comments) { reportRow($0, isComment: true) }
                    case .videos:
                        PagedGrid(feed: results.videos) { VideoGrid(items: $0, showsCompany: false) }
                    }
                }

                if search.isLoading && !search.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private func overview(_ results: GlobalSearch.Results) -> some View {
        if !search.companies.isEmpty {
            SearchSection(title: "Companies", showsAll: search.companies.count > 4) {
                search.scope = .companies
            } content: {
                divided(Array(search.companies.prefix(4))) { CompanyRow(summary: $0) }
            }
        }
        overviewSection("Presentations", feed: results.presentations, scope: .presentations) { presentationRow($0) }
        overviewSection("Research", feed: results.research, scope: .research) { reportRow($0, isComment: false) }
        overviewSection("News", feed: results.comments, scope: .comments) { reportRow($0, isComment: true) }
        overviewSection("Videos", feed: results.videos, scope: .videos) { presentationRow($0, isVideo: true) }
    }

    @ViewBuilder
    private func overviewSection<Item: Identifiable, Row: View>(
        _ title: LocalizedStringKey,
        feed: Feed<Item>,
        scope: GlobalSearch.Scope,
        @ViewBuilder row: @escaping (Item) -> Row
    ) -> some View {
        if !feed.items.isEmpty {
            SearchSection(title: title, showsAll: feed.items.count > 3 || feed.canLoadMore) {
                search.scope = scope
            } content: {
                divided(Array(feed.items.prefix(3)), row: row)
            }
        }
    }

    private func divided<Item: Identifiable, Row: View>(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Divider()
                }
                row(item)
            }
        }
    }

    private var day: Date.FormatStyle {
        .dateTime.day().month(.abbreviated).year().locale(locale)
    }

    private func presentationRow(_ presentation: Presentation, isVideo: Bool = false) -> some View {
        NavigationLink {
            PresentationDetailView(presentation: presentation)
        } label: {
            SearchResultRow(
                imageURL: presentation.imgUrl,
                company: isVideo ? nil : presentation.company,
                caption: presentation.liveTime.formatted(day),
                title: presentation.title,
                isLive: presentation.isLive == true,
                isSignedUp: SignUps.shared.isUpcoming(presentation)
            )
        }
        .buttonStyle(.plain)
    }

    private func reportRow(_ report: Report, isComment: Bool) -> some View {
        NavigationLink {
            ReportDetailView(report: report, showsImage: !isComment)
        } label: {
            SearchResultRow(
                imageURL: isComment ? nil : report.imgUrl,
                company: report.company,
                caption: report.createdAt.formatted(day),
                title: report.title
            )
        }
        .buttonStyle(.plain)
    }
}

private struct ScopePicker: View {
    @Binding var selection: GlobalSearch.Scope

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(GlobalSearch.Scope.allCases) { scope in
                    Button {
                        selection = scope
                    } label: {
                        Text(scope.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(scope == selection ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.primary))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(scope == selection ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary.opacity(0.6)), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(scope == selection ? .isSelected : [])
                }
            }
        }
        .scrollClipDisabled()
    }
}

private struct SearchSection<Content: View>: View {
    let title: LocalizedStringKey
    let showsAll: Bool
    let onShowAll: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.title3.weight(.bold))
                Spacer()
                if showsAll {
                    Button("Show all", action: onShowAll)
                        .font(.subheadline.weight(.semibold))
                }
            }
            content()
        }
        .panel()
    }
}

private struct PagedResults<Item: Identifiable, Row: View>: View {
    let feed: Feed<Item>
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        if feed.items.isEmpty && feed.hasLoaded && !feed.canLoadMore {
            ContentUnavailableView("No results", systemImage: "magnifyingglass")
        } else if !feed.items.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(feed.items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Divider()
                    }
                    row(item)
                }
            }
            .panel()
        }
        if feed.canLoadMore {
            ProgressView()
                .frame(maxWidth: .infinity)
                .task(id: feed.items.count) {
                    await feed.loadMore()
                }
        }
    }
}

private struct PagedGrid<Item: Identifiable, Content: View>: View {
    let feed: Feed<Item>
    @ViewBuilder let content: ([Item]) -> Content

    var body: some View {
        if feed.items.isEmpty && feed.hasLoaded && !feed.canLoadMore {
            ContentUnavailableView("No results", systemImage: "magnifyingglass")
        } else if !feed.items.isEmpty {
            content(feed.items)
        }
        if feed.canLoadMore {
            ProgressView()
                .frame(maxWidth: .infinity)
                .task(id: feed.items.count) {
                    await feed.loadMore()
                }
        }
    }
}

struct SearchResultRow: View {
    let imageURL: URL?
    let company: Company?
    let caption: String
    let title: String
    var isLive = false
    var isSignedUp = false

    var body: some View {
        HStack(spacing: 12) {
            thumbnail
                .frame(width: 72, height: 48)
                .clipShape(.rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if isLive {
                        LiveBadge()
                    } else if isSignedUp {
                        SignedUpBadge()
                    }
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let imageURL {
            ContentImage(url: imageURL)
        } else {
            ZStack {
                Color.secondary.opacity(0.1)
                if let url = company?.squareLogoUrl {
                    CompanyLogo(url: url, size: 36)
                } else {
                    Image(systemName: "doc.text")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

extension View {
    func searchResults(_ search: GlobalSearch) -> some View {
        overlay {
            GlobalSearchView(search: search)
                .opacity(search.isActive ? 1 : 0)
                .allowsHitTesting(search.isActive)
                .accessibilityHidden(!search.isActive)
        }
    }
}
