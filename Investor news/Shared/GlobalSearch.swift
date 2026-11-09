import Observation
import SwiftUI

@Observable
final class GlobalSearch {
    enum Scope: CaseIterable, Identifiable {
        case all, companies, presentations, transcripts, research, external, comments, videos

        var id: Self { self }

        var title: LocalizedStringKey {
            switch self {
            case .all: "All"
            case .companies: "Companies"
            case .presentations: "Presentations"
            case .transcripts: "Transcripts"
            case .research: "Research"
            case .external: "Other houses"
            case .comments: "News"
            case .videos: "Videos"
            }
        }

        var prompt: LocalizedStringKey {
            switch self {
            case .all: "Search companies and content"
            case .companies: "Search companies"
            case .presentations: "Search presentations"
            case .transcripts: "Search transcripts"
            case .research: "Search research"
            case .external: "Search other houses"
            case .comments: "Search news"
            case .videos: "Search videos"
            }
        }
    }

    struct Results {
        let presentations: Feed<Presentation>
        let research: Feed<Report>
        let external: Feed<Report>
        let comments: Feed<Report>
        let videos: Feed<Presentation>
        let transcripts: Feed<TranscriptHit>

        var hasLoaded: Bool {
            presentations.hasLoaded && research.hasLoaded && external.hasLoaded && comments.hasLoaded && videos.hasLoaded && transcripts.hasLoaded
        }

        var isEmpty: Bool {
            presentations.items.isEmpty && research.items.isEmpty && external.items.isEmpty && comments.items.isEmpty && videos.items.isEmpty && transcripts.items.isEmpty
        }

        var hasFailed: Bool {
            presentations.error != nil && research.error != nil && external.error != nil && comments.error != nil && videos.error != nil && transcripts.error != nil
        }
    }

    private static let recentKey = "recentSearches"

    var query = ""
    var scope = Scope.all
    private(set) var results: Results?
    private(set) var companies: [CompanySummary] = []
    private(set) var otherCompanies: [CompanySummary] = []
    private(set) var hasLoadedCompanies = false
    private(set) var companiesFailed = false
    private(set) var recent = UserDefaults.standard.stringArray(forKey: recentKey) ?? []
    private var isRetrying = false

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
        return companies.isEmpty && otherCompanies.isEmpty && results.isEmpty
    }

    var hasFailed: Bool {
        guard let results, isEmpty else { return false }
        return companiesFailed && results.hasFailed
    }

    func remember() {
        let term = term
        guard !term.isEmpty else { return }
        let others = recent.filter { $0.compare(term, options: [.caseInsensitive, .diacriticInsensitive]) != .orderedSame }
        recent = Array(([term] + others).prefix(8))
        UserDefaults.standard.set(recent, forKey: Self.recentKey)
    }

    func clearRecent() {
        recent = []
        UserDefaults.standard.removeObject(forKey: Self.recentKey)
    }

    func update() async {
        let term = term
        guard !term.isEmpty else {
            results = nil
            companies = []
            otherCompanies = []
            hasLoadedCompanies = false
            companiesFailed = false
            return
        }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled, term == self.term else { return }
        await load(term)
    }

    func retry() async {
        let term = term
        guard !isRetrying, !term.isEmpty else { return }
        isRetrying = true
        defer { isRetrying = false }
        await load(term)
    }

    func retryCompanies() async {
        let term = term
        guard !isRetrying, !term.isEmpty else { return }
        isRetrying = true
        defer { isRetrying = false }
        hasLoadedCompanies = false
        companiesFailed = false
        await loadCompanies(term)
    }

    private func load(_ term: String) async {
        let results = Results(
            presentations: Feed { try await InderesAPI.searchPresentations(term, after: $0) },
            research: Feed { try await InderesAPI.searchReports(term, after: $0) },
            external: Feed { try await InderesAPI.externalReports(search: term, after: $0) },
            comments: Feed { try await InderesAPI.searchComments(term, after: $0) },
            videos: Feed { try await InderesAPI.searchVideos(term, after: $0) },
            transcripts: Feed { _ in Page(items: try await InderesAPI.transcripts(search: term), nextCursor: nil) }
        )
        self.results = results
        hasLoadedCompanies = false
        companiesFailed = false

        await withDiscardingTaskGroup { group in
            group.addTask { @MainActor in await results.presentations.reload() }
            group.addTask { @MainActor in await results.research.reload() }
            group.addTask { @MainActor in await results.external.reload() }
            group.addTask { @MainActor in await results.comments.reload() }
            group.addTask { @MainActor in await results.videos.reload() }
            group.addTask { @MainActor in await results.transcripts.reload() }
            group.addTask { @MainActor in await self.loadCompanies(term) }
        }
    }

    private func loadCompanies(_ term: String) async {
        let found = try? await InderesAPI.searchCompanies(term)
        guard !Task.isCancelled, term == self.term else { return }
        companies = found?.main ?? []
        otherCompanies = found?.other ?? []
        companiesFailed = found == nil
        hasLoadedCompanies = true
    }
}

struct SearchPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var search: GlobalSearch
    @State private var position = ScrollPosition(edge: .top)
    @State private var isClosing = false
    @FocusState private var isFocused: Bool

    init(query: String = "") {
        let search = GlobalSearch()
        search.query = query
        _search = State(initialValue: search)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 36) {
                    if search.isActive {
                        results
                    } else {
                        start
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollPosition($position)
            .background(Color(.canvas))
            .scrollDismissesKeyboard(.interactively)
            .safeAreaBar(edge: .top) {
                bar
            }
            .toolbar(.hidden, for: .navigationBar)
            .onDisappear {
                if !isClosing {
                    search.remember()
                }
            }
        }
        .environment(MarketDesk.shared)
        .task(id: search.query) {
            await search.update()
        }
        .task {
            try? await Task.sleep(for: .milliseconds(350))
            isFocused = true
        }
        .onChange(of: search.scope) {
            position.scrollTo(edge: .top)
        }
        .onChange(of: search.term) {
            position.scrollTo(edge: .top)
        }
    }

    private var bar: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(search.scope.prompt, text: $search.query)
                        .focused($isFocused)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        .onSubmit {
                            search.remember()
                        }
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .glassEffect(.regular.interactive(), in: .capsule)

                Button {
                    isClosing = true
                    isFocused = false
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Close search")
            }
            .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(GlobalSearch.Scope.allCases) { scope in
                        Chip(title: Text(scope.title), isOn: scope == search.scope) {
                            search.scope = scope
                        }
                    }
                }
            }
            .contentMargins(.horizontal, 16, for: .scrollContent)
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var start: some View {
        if search.recent.isEmpty {
            ContentUnavailableView {
                Label("Find companies and content", systemImage: "magnifyingglass")
            } description: {
                Text("Listed companies and all of HCA's presentations, transcripts, research, news and videos.")
            }
            .padding(.top, 48)
        } else {
            SearchSection(title: "Recent searches") {
                Button("Clear") {
                    search.clearRecent()
                }
                .font(.subheadline.weight(.semibold))
            } content: {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(search.recent.enumerated()), id: \.element) { index, term in
                        if index > 0 {
                            Divider()
                        }
                        Button {
                            search.query = term
                            isFocused = false
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .foregroundStyle(.secondary)
                                Text(verbatim: term)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        if search.hasFailed {
            LoadFailure {
                await search.retry()
            }
        } else if search.isEmpty {
            ContentUnavailableView.search(text: search.term)
        } else if let results = search.results {
            switch search.scope {
            case .all:
                overview(results)
            case .companies:
                if !search.companies.isEmpty || !search.otherCompanies.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        if !search.companies.isEmpty {
                            DividedRows(items: search.companies) { CompanyRow(summary: $0) }
                                .panel()
                        }
                        otherMarkets
                    }
                } else if search.companiesFailed {
                    LoadFailure {
                        await search.retryCompanies()
                    }
                } else if search.hasLoadedCompanies {
                    ContentUnavailableView("No results", systemImage: "magnifyingglass")
                }
            case .presentations:
                PagedGrid(feed: results.presentations) { VideoGrid(items: $0) }
            case .transcripts:
                PagedResults(feed: results.transcripts) { TranscriptRow(hit: $0, previous: nil, showsCompany: true) }
            case .research:
                PagedGrid(feed: results.research) { ReportGrid(items: $0) }
            case .external:
                PagedResults(feed: results.external) { ExternalReportRow(report: $0) }
            case .comments:
                PagedResults(feed: results.comments) { reportRow($0, isComment: true) }
            case .videos:
                PagedGrid(feed: results.videos) { VideoGrid(items: $0, showsCompany: false) }
            }
        }

        if search.isLoading && !search.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    private var otherMarkets: some View {
        if !search.otherCompanies.isEmpty {
            OtherMarkets(count: search.otherCompanies.count, isOpenAlways: search.companies.isEmpty) {
                DividedRows(items: search.otherCompanies) { CompanyRow(summary: $0) }
                    .panel()
            }
        }
    }

    @ViewBuilder
    private func overview(_ results: GlobalSearch.Results) -> some View {
        if !search.companies.isEmpty || !search.otherCompanies.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                if !search.companies.isEmpty {
                    SearchSection(title: "Companies") {
                        if search.companies.count > 4 {
                            showAll(.companies)
                        }
                    } content: {
                        DividedRows(items: Array(search.companies.prefix(4))) { CompanyRow(summary: $0) }
                    }
                }
                otherMarkets
            }
        }
        overviewSection("Presentations", feed: results.presentations, scope: .presentations) { presentationRow($0) }
        overviewSection("Transcripts", feed: results.transcripts, scope: .transcripts) { TranscriptRow(hit: $0, previous: nil, showsCompany: true) }
        overviewSection("Research", feed: results.research, scope: .research) { reportRow($0, isComment: false) }
        overviewSection("Other research houses", feed: results.external, scope: .external) { ExternalReportRow(report: $0) }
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
            SearchSection(title: title) {
                if feed.items.count > 3 || feed.canLoadMore {
                    showAll(scope)
                }
            } content: {
                DividedRows(items: Array(feed.items.prefix(3)), row: row)
            }
        }
    }

    private func showAll(_ scope: GlobalSearch.Scope) -> some View {
        Button("Show all") {
            search.scope = scope
        }
        .font(.subheadline.weight(.semibold))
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
                isSignedUp: SignUps.shared.isUpcoming(presentation),
                hasTranscript: presentation.hasTranscript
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

private struct SearchSection<Accessory: View, Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.title3.weight(.bold))
                Spacer()
                accessory()
            }
            .padding(.horizontal, 4)
            content()
                .panel()
        }
    }
}

private struct PagedResults<Item: Identifiable, Row: View>: View {
    let feed: Feed<Item>
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        if feed.items.isEmpty && feed.hasLoaded && !feed.canLoadMore {
            if feed.error != nil {
                LoadFailure {
                    await feed.reload()
                }
            } else if feed.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
            } else {
                ContentUnavailableView("No results", systemImage: "magnifyingglass")
            }
        } else if !feed.items.isEmpty {
            DividedRows(items: feed.items, row: row)
                .panel()
        }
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
}

private struct PagedGrid<Item: Identifiable, Content: View>: View {
    let feed: Feed<Item>
    @ViewBuilder let content: ([Item]) -> Content

    var body: some View {
        if feed.items.isEmpty && feed.hasLoaded && !feed.canLoadMore {
            if feed.error != nil {
                LoadFailure {
                    await feed.reload()
                }
            } else if feed.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
            } else {
                ContentUnavailableView("No results", systemImage: "magnifyingglass")
            }
        } else if !feed.items.isEmpty {
            content(feed.items)
        }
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
}

private struct LoadFailure: View {
    let retry: () async -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Couldn't load", systemImage: "wifi.exclamationmark")
        } actions: {
            Button("Try again") {
                Task {
                    await retry()
                }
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
    var hasTranscript = false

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
                    } else if hasTranscript {
                        TranscriptBadge(isOnImage: false)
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

private struct SearchButton<Accessory: ToolbarContent>: ViewModifier {
    let accessory: Accessory?
    @State private var isSearching = false
    @Namespace private var namespace

    func body(content: Content) -> some View {
        content
            .toolbar {
                if let accessory {
                    accessory
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isSearching = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Search")
                }
                .matchedTransitionSource(id: "search", in: namespace)
                ToolbarItem(placement: .topBarTrailing) {
                    SettingsButton()
                }
            }
            .fullScreenCover(isPresented: $isSearching) {
                SearchPage()
                    .navigationTransition(.zoom(sourceID: "search", in: namespace))
            }
    }
}

extension View {
    func searchPage() -> some View {
        modifier(SearchButton(accessory: ToolbarItem<Void, EmptyView>?.none))
    }

    func searchPage<Accessory: ToolbarContent>(@ToolbarContentBuilder accessory: () -> Accessory) -> some View {
        modifier(SearchButton(accessory: accessory()))
    }
}
