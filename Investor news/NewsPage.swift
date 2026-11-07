import SwiftUI
import WidgetKit

enum NewsItem: Identifiable {
    case hca(Report)
    case external(Headline)

    var id: String {
        switch self {
        case .hca(let report): "hca-\(report.id)"
        case .external(let headline): headline.url.absoluteString
        }
    }

    var date: Date {
        switch self {
        case .hca(let report): report.createdAt
        case .external(let headline): headline.date
        }
    }

    var title: String {
        switch self {
        case .hca(let report): report.title.trimmingCharacters(in: .whitespaces)
        case .external(let headline): headline.title
        }
    }

    var imageURL: URL? {
        switch self {
        case .hca(let report): report.imgUrl
        case .external(let headline): headline.imageURL
        }
    }

    var source: String {
        switch self {
        case .hca: NewsSource.hca.name
        case .external(let headline): headline.source
        }
    }

    var topic: NewsTopic {
        switch self {
        case .hca: NewsSource.hca.topic
        case .external(let headline): headline.topic
        }
    }

    var company: String? {
        switch self {
        case .hca(let report): report.company?.name
        case .external: nil
        }
    }

    var score: Double {
        switch self {
        case .hca: 0
        case .external(let headline): headline.score
        }
    }

    var outlets: [String] {
        switch self {
        case .hca: []
        case .external(let headline): headline.outlets
        }
    }

    var isHCA: Bool {
        if case .hca = self { true } else { false }
    }

    var isPaywalled: Bool {
        switch self {
        case .hca: false
        case .external(let headline): headline.paywalled ?? (NewsSource.named(headline.source)?.access ?? .free != .free)
        }
    }

    var isStock: Bool {
        switch self {
        case .hca: true
        case .external(let headline): headline.isStock
        }
    }

    var rank: Int {
        NewsSource.ranks[source] ?? 0
    }

    static func topStories(_ items: [NewsItem], count: Int) -> [NewsItem] {
        var picked = Array(items.filter { $0.score > 0 }.sorted { $0.score > $1.score }.prefix(count))
        let ids = Set(picked.map(\.id))
        picked += items.filter { $0.imageURL != nil && !ids.contains($0.id) }.prefix(count - picked.count)
        if let lead = picked.prefix(3).firstIndex(where: { $0.imageURL != nil }), lead > 0 {
            picked.insert(picked.remove(at: lead), at: 0)
        }
        return picked
    }

    static func followed(_ items: [NewsItem], slugs: Set<String>, count: Int) -> [NewsItem] {
        var picked = Array(items.filter { $0.isAbout(slugs) }.prefix(count))
        if let lead = picked.prefix(3).firstIndex(where: { $0.imageURL != nil }), lead > 0 {
            picked.insert(picked.remove(at: lead), at: 0)
        }
        return picked
    }

    func isAbout(_ slugs: Set<String>) -> Bool {
        switch self {
        case .hca(let report): report.company?.slug.map(slugs.contains) ?? false
        case .external(let headline): headline.companies.contains(where: slugs.contains)
        }
    }

    static func visible(_ items: [NewsItem], hiddenSources: String, hiddenTopics: String, freeOnly: Bool = false, stocksOnly: Bool = false) -> [NewsItem] {
        let sources = NewsSource.hidden(in: hiddenSources)
        let topics = NewsTopic.hidden(in: hiddenTopics)
        var locked: [Int: Set<String>] = [:]
        if freeOnly {
            for item in items where item.isPaywalled {
                if case .external(let headline) = item, let story = headline.story {
                    locked[story, default: []].insert(headline.source)
                }
            }
        }
        var seen = Set<String>()
        return items.compactMap { item in
            guard !sources.contains(item.source), !topics.contains(item.topic), !(freeOnly && item.isPaywalled), stocksOnly ? item.isStock : !item.isHCA else { return nil }
            var item = item
            if case .external(var headline) = item, !headline.outlets.isEmpty {
                let blocked = headline.story.flatMap { locked[$0] } ?? []
                headline.outlets.removeAll { sources.contains($0) || blocked.contains($0) }
                guard headline.outlets.first == headline.source else { return nil }
                item = .external(headline)
            }
            return seen.insert(item.title.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")).inserted ? item : nil
        }
    }
}

@Observable
final class NewsStore {
    static let shared = NewsStore()

    var headlines: [NewsCountry: [Headline]] = [:]
    let comments = Feed(fetch: { cursor in try await InderesAPI.comments(after: cursor) })
    var hasLoaded = false
    var loadedAt: [String: Date] = [:]

    var danish: [Headline] {
        headlines[.denmark] ?? []
    }

    func refresh(country: NewsCountry, hiddenSources: String) async {
        let newest = comments.items.first?.id
        async let latest = MarketNews.latest(country: country)
        async let commentsLoad: Void = comments.reload()
        headlines[country] = await latest
        if country == .denmark {
            MentionArchive.shared.record(headlines[country] ?? [])
        }
        await commentsLoad
        if comments.items.first?.id != newest {
            WidgetCenter.shared.reloadTimelines(ofKind: "Latest")
        }
        hasLoaded = true
        loadedAt[country.rawValue + "\n" + hiddenSources] = .now
    }

    func refreshIfStale(country: NewsCountry = .denmark) async {
        let hidden = UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? ""
        if let last = loadedAt[country.rawValue + "\n" + hidden], last.timeIntervalSinceNow > -300 {
            return
        }
        await refresh(country: country, hiddenSources: hidden)
    }

    func coverage(of headline: Headline) -> [Headline] {
        guard let story = headline.story, let batch = headlines.values.first(where: { $0.contains { $0.url == headline.url } }) else { return [headline] }
        let members = headline.outlets.compactMap { outlet in
            batch.first { $0.story == story && $0.source == outlet }
        }
        return members.isEmpty ? [headline] : members
    }

    func items(for country: NewsCountry) -> [NewsItem] {
        ((country == .denmark ? comments.items.map(NewsItem.hca) : []) + (headlines[country] ?? []).map(NewsItem.external)).sorted { ($0.date, $1.rank) > ($1.date, $0.rank) }
    }
}

struct NewsView: View {
    @State private var store = NewsStore.shared
    @AppStorage(NewsCountry.storageKey) private var country = NewsCountry.denmark
    @State private var day: Date?
    @State private var isLoadingDay = false
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""

    var body: some View {
        NavigationStack {
            NewsPage(
                items: store.items(for: country),
                isLoading: !store.hasLoaded || store.headlines[country] == nil || isLoadingDay,
                day: $day
            )
            .refreshable {
                await load()
            }
            .task(id: day) {
                guard let day else { return }
                isLoadingDay = true
                await loadComments(until: day)
                isLoadingDay = false
            }
            .task(id: country.rawValue + "\n" + hiddenSources) {
                if let last = store.loadedAt[country.rawValue + "\n" + hiddenSources] {
                    try? await Task.sleep(for: .seconds(max(0, 120 + last.timeIntervalSinceNow)))
                }
                while !Task.isCancelled {
                    await load()
                    try? await Task.sleep(for: .seconds(120))
                }
            }
        }
    }

    private func load() async {
        await store.refresh(country: country, hiddenSources: hiddenSources)
        if let day {
            await loadComments(until: day)
        }
    }

    private func loadComments(until day: Date) async {
        var pages = 0
        while pages < 12, store.comments.canLoadMore, let oldest = store.comments.items.last?.createdAt, oldest >= day {
            await store.comments.loadMore()
            pages += 1
        }
    }
}

struct NewsPage: View {
    let items: [NewsItem]
    var isLoading = false
    @Binding var day: Date?
    @Environment(\.locale) private var locale
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""
    @AppStorage(NewsTopic.hiddenKey) private var hiddenTopics = ""
    @AppStorage(NewsCountry.storageKey) private var country = NewsCountry.denmark
    @AppStorage(NewsSource.freeOnlyKey) private var freeOnly = false
    @AppStorage(NewsSource.stocksOnlyKey) private var stocksOnly = false
    @State private var query = ""
    @State private var isPickingSources = false
    @State private var position = ScrollPosition(edge: .top)
    @State private var followedOnly = false
    @State private var watchlist = Watchlist.shared

    var body: some View {
        let dayItems = day.map { day in items.filter { Calendar.current.isDate($0.date, inSameDayAs: day) } } ?? items
        let shown = NewsItem.visible(dayItems, hiddenSources: hiddenSources, hiddenTopics: hiddenTopics, freeOnly: freeOnly, stocksOnly: stocksOnly)
        let allTitle: LocalizedStringKey = stocksOnly ? "Stock news" : "All news"
        let showsFollowed = stocksOnly && followedOnly
        let top = showsFollowed ? NewsItem.followed(shown, slugs: Set(watchlist.slugs), count: 5) : NewsItem.topStories(shown, count: 5)
        let topIDs = Set(top.map(\.id))
        let rest = shown.filter { !topIDs.contains($0.id) }
        let hca = rest.filter(\.isHCA)
        let latest = Array(rest.filter { !$0.isHCA }.prefix(8))
        let usedIDs = topIDs.union(latest.map(\.id))
        let topics = NewsTopic.hidden(in: hiddenTopics)

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 44) {
                VStack(alignment: .leading, spacing: 18) {
                    let filters = activeFilters(topics: topics)
                    if !filters.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(filters) { filter in
                                    FilterPill(filter: filter) {
                                        isPickingSources = true
                                    }
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                        .scrollClipDisabled()
                    }

                    if stocksOnly && (!top.isEmpty || showsFollowed) {
                        TopStoriesSwitch(followedOnly: $followedOnly)
                    } else if !top.isEmpty {
                        SectionTitle(title: "Top stories")
                    }
                    if let lead = top.first {
                        NewsLink(item: lead) {
                            VStack(alignment: .leading, spacing: 10) {
                                ContentImage(url: lead.imageURL)
                                    .aspectRatio(16 / 9, contentMode: .fit)
                                    .clipShape(.rect(cornerRadius: 16))
                                VStack(alignment: .leading, spacing: 4) {
                                    NewsCaption(item: lead)
                                    Text(lead.title)
                                        .font(.title3.weight(.bold))
                                        .multilineTextAlignment(.leading)
                                    Coverage(item: lead)
                                        .padding(.top, 2)
                                }
                                .padding(.horizontal, 4)
                            }
                        }

                        let more = Array(top.dropFirst())
                        if !more.isEmpty {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2), alignment: .leading, spacing: 18) {
                                ForEach(more) { item in
                                    NewsCard(item: item)
                                }
                            }
                            .padding(.top, 6)
                        }
                    } else if showsFollowed && !isLoading {
                        FollowedNotice(hasFollows: !watchlist.companies.isEmpty) {
                            followedOnly = false
                        }
                    }
                }

                if !hca.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "From HCA") {
                            NewsListPage(title: Text("From HCA"), items: shown.filter(\.isHCA), leadsWithCompany: true)
                        }
                        Shelf(fraction: 3) {
                            ForEach(hca.prefix(10)) { item in
                                NewsCard(item: item)
                            }
                        }
                    }
                }

                if !latest.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Latest") {
                            NewsListPage(title: Text(allTitle), items: shown)
                        }
                        LatestTimeline(items: latest)
                    }
                }

                ForEach(NewsTopic.allCases) { topic in
                    let all = shown.filter { !$0.isHCA && $0.topic == topic }
                    let fresh = all.filter { !usedIDs.contains($0.id) }
                    if fresh.count >= 2 {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionTitle(title: topic.title) {
                                NewsListPage(title: Text(topic.title), items: all)
                            }
                            Shelf(fraction: 4) {
                                ForEach(fresh.prefix(8)) { item in
                                    NewsCard(item: item, isLarge: true)
                                }
                            }
                        }
                    }
                }

                let bySource = Dictionary(grouping: shown, by: \.source)
                let sources = NewsSource.all.compactMap { source -> (source: NewsSource, items: [NewsItem])? in
                    let items = bySource[source.name] ?? []
                    return items.isEmpty ? nil : (source, items)
                }
                if !sources.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Sources")
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), alignment: .leading, spacing: 16) {
                            ForEach(sources, id: \.source.id) { entry in
                                NavigationLink {
                                    NewsListPage(title: Text(verbatim: entry.source.name), items: entry.items)
                                } label: {
                                    SourceTile(source: entry.source, count: entry.items.count)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .scrollPosition($position)
        .onChange(of: stocksOnly) {
            withAnimation(.smooth(duration: 0.35)) {
                position.scrollTo(edge: .top)
            }
        }
        .background(Color(.canvas))
        .overlay {
            if shown.isEmpty {
                if isLoading {
                    ProgressView()
                } else if day != nil && dayItems.isEmpty {
                    ContentUnavailableView("No news on this day", systemImage: "calendar", description: Text("The news feeds only keep the last day or two. HCA's own posts go further back."))
                } else if items.isEmpty {
                    ContentUnavailableView("No news yet", systemImage: "newspaper")
                } else if stocksOnly {
                    ContentUnavailableView("No stock news", systemImage: "chart.line.uptrend.xyaxis", description: Text("Tap News to see all stories."))
                } else {
                    ContentUnavailableView("No news matches your filter", systemImage: "line.3.horizontal.decrease.circle", description: Text("Change the filter to see more."))
                }
            }
        }
        .overlay {
            let isSearching = !query.trimmingCharacters(in: .whitespaces).isEmpty
            NewsSearchResults(items: NewsItem.visible(items, hiddenSources: hiddenSources, hiddenTopics: "", freeOnly: freeOnly, stocksOnly: stocksOnly), query: query)
                .opacity(isSearching ? 1 : 0)
                .allowsHitTesting(isSearching)
                .accessibilityHidden(!isSearching)
        }
        .navigationTitle(Text("News"))
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                NewsModeSwitch(stocksOnly: $stocksOnly)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .expandingSearch(text: $query, prompt: "Search news") {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isPickingSources = true
                } label: {
                    Image(systemName: hiddenSources.isEmpty && hiddenTopics.isEmpty && day == nil && country == .denmark ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                }
                .accessibilityLabel("Filter")
            }
        }
        .sheet(isPresented: $isPickingSources) {
            FilterSheet(items: items, day: $day)
        }
    }

    private func activeFilters(topics: Set<NewsTopic>) -> [ActiveFilter] {
        var filters: [ActiveFilter] = []
        if country != .denmark {
            filters.append(ActiveFilter(id: "country", symbol: "globe.europe.africa", title: Text(country.title)) { country = .denmark })
        }
        if !topics.isEmpty {
            let shown = NewsTopic.allCases.filter { !topics.contains($0) }
            let title = shown.count == 1 ? Text(shown[0].title) : Text("\(shown.count) topics")
            filters.append(ActiveFilter(id: "topics", symbol: shown.count == 1 ? shown[0].symbol : "square.grid.2x2", title: title) { hiddenTopics = "" })
        }
        if let day {
            filters.append(ActiveFilter(id: "day", symbol: "calendar", title: newsDayTitle(day, locale: locale)) { self.day = nil })
        }
        if !hiddenSources.isEmpty {
            filters.append(ActiveFilter(id: "sources", symbol: "newspaper", title: Text("Custom sources")) { hiddenSources = "" })
        }
        return filters
    }
}

private struct TopStoriesSwitch: View {
    @Binding var followedOnly: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            option("Top stories", isOn: !followedOnly) {
                followedOnly = false
            }
            option("Followed", isOn: followedOnly) {
                followedOnly = true
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }

    private func option(_ title: LocalizedStringKey, isOn: Bool, select: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.smooth(duration: 0.35)) {
                select()
            }
        } label: {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(isOn ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isOn)
    }
}

private struct FollowedNotice: View {
    let hasFollows: Bool
    let done: () -> Void
    @State private var router = ReminderRouter.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: hasFollows ? "newspaper" : "dot.radiowaves.left.and.right")
                .font(.title)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 6) {
                Text(hasFollows ? "No news about the followed companies right now" : "You don't follow any companies yet")
                    .font(.title3.weight(.bold))
                Text(hasFollows ? "The latest news about the companies you follow shows up here." : "Follow companies on the Radar tab, and Followed gathers the latest news about them here.")
                    .foregroundStyle(.secondary)
            }
            if !hasFollows {
                Button {
                    done()
                    router.tab = .radar
                } label: {
                    Label("Go to Radar", systemImage: "dot.radiowaves.left.and.right")
                        .font(.headline)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel()
        .task {
            guard !hasFollows else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.35)) {
                done()
            }
        }
    }
}

private struct NewsModeSwitch: View {
    @Binding var stocksOnly: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            options(font: .title.weight(.bold))
            options(font: .title2.weight(.bold))
        }
        .frame(minWidth: 0, idealWidth: 2000, maxWidth: .infinity, alignment: .leading)
    }

    private func options(font: Font) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            option("News", isOn: !stocksOnly, font: font) {
                stocksOnly = false
            }
            option("Stocks", isOn: stocksOnly, font: font) {
                stocksOnly = true
            }
        }
        .fixedSize()
    }

    private func option(_ title: LocalizedStringKey, isOn: Bool, font: Font, select: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.smooth(duration: 0.35)) {
                select()
            }
        } label: {
            Text(title)
                .font(font)
                .foregroundStyle(isOn ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                .lineLimit(1)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct ActiveFilter: Identifiable {
    let id: String
    let symbol: String
    let title: Text
    let clear: () -> Void
}

private struct FilterPill: View {
    let filter: ActiveFilter
    let open: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: open) {
                HStack(spacing: 6) {
                    Image(systemName: filter.symbol)
                    filter.title
                }
            }
            Button {
                withAnimation(.snappy) {
                    filter.clear()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
            }
            .accessibilityLabel("Remove")
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.tint)
        .buttonStyle(.plain)
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .background(.tint.opacity(0.12), in: .capsule)
    }
}

private struct NewsListPage: View {
    let title: Text
    let items: [NewsItem]
    var leadsWithCompany = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 32) {
                ForEach(Browse.groups(items, by: .day, date: \.date), id: \.start) { group in
                    NewsDay(day: group.start, items: group.items, leadsWithCompany: leadsWithCompany)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(title)
    }
}

private struct NewsDay: View {
    let day: Date
    let items: [NewsItem]
    let leadsWithCompany: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let lead = items.filter { $0.imageURL != nil }.max { $0.score < $1.score }
        let rest = items.filter { $0.id != lead?.id }
        VStack(alignment: .leading, spacing: 14) {
            GroupHeading(title: Text(verbatim: Browse.day(day, locale: locale)), detail: Text("\(items.count) stories"))
            if let lead {
                NewsCard(item: lead, isLarge: true)
            }
            if !rest.isEmpty {
                LatestTimeline(items: rest, leadsWithCompany: leadsWithCompany, showsDay: false)
            }
        }
    }
}

private struct NewsTimeline: View {
    let items: [NewsItem]
    @Environment(\.locale) private var locale

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            ForEach(days, id: \.day) { group in
                VStack(alignment: .leading, spacing: 10) {
                    newsDayTitle(group.day, locale: locale)
                        .font(.footnote.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                    NewsRows(items: group.items)
                }
            }
        }
    }

    private var days: [(day: Date, items: [NewsItem])] {
        var groups: [(day: Date, items: [NewsItem])] = []
        for item in items {
            let day = Calendar.current.startOfDay(for: item.date)
            if groups.last?.day == day {
                groups[groups.count - 1].items.append(item)
            } else {
                groups.append((day, [item]))
            }
        }
        return groups
    }
}

private func newsDayTitle(_ day: Date, locale: Locale) -> Text {
    if Calendar.current.isDateInToday(day) {
        Text("Today")
    } else if Calendar.current.isDateInYesterday(day) {
        Text("Yesterday")
    } else {
        Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)))
    }
}

private struct NewsSearchResults: View {
    let items: [NewsItem]
    let query: String
    @State private var source: String?
    @State private var topic: NewsTopic?

    var body: some View {
        let matches = matches
        let sources = NewsSource.all.compactMap { source -> (name: String, count: Int)? in
            let count = matches.filter { $0.source == source.name }.count
            return count > 0 || self.source == source.name ? (source.name, count) : nil
        }
        let topics = NewsTopic.allCases.filter { topic in
            self.topic == topic || matches.contains { $0.topic == topic }
        }
        let results = matches.filter { item in
            (source == nil || item.source == source) && (topic == nil || item.topic == topic)
        }

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !matches.isEmpty || source != nil || topic != nil {
                    VStack(alignment: .leading, spacing: 10) {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(sources, id: \.name) { entry in
                                    Chip(title: Text(verbatim: "\(entry.name) \(entry.count)"), isOn: source == entry.name) {
                                        source = source == entry.name ? nil : entry.name
                                    }
                                }
                            }
                        }
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(topics) { entry in
                                    Chip(title: Text(entry.title), symbol: entry.symbol, isOn: topic == entry) {
                                        topic = topic == entry ? nil : entry
                                    }
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                }

                if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .padding(.top, 40)
                } else {
                    NewsTimeline(items: results)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(.canvas))
    }

    private var matches: [NewsItem] {
        let terms = query.split(whereSeparator: \.isWhitespace)
        guard !terms.isEmpty else { return [] }
        return items.filter { item in
            let text = [item.title, item.source, item.company ?? ""].joined(separator: " ")
            return terms.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }
}

private struct LatestTimeline: View {
    let items: [NewsItem]
    var leadsWithCompany = false
    var showsDay = true
    @Environment(\.locale) private var locale

    var body: some View {
        DividedRows(items: items) { item in
            NewsLink(item: item) {
                WireRow(item: item, company: company(of: item), showsDay: showsDay)
            }
        }
        .panel()
    }

    private func company(of item: NewsItem) -> Company? {
        guard leadsWithCompany, case .hca(let report) = item else { return nil }
        return report.company
    }
}

private struct WireRow: View {
    let item: NewsItem
    let company: Company?
    let showsDay: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let isFresh = Date.now.timeIntervalSince(item.date) < 30 * 60
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.date.formatted(.dateTime.hour().minute().locale(locale)))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(isFresh ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                if showsDay, !Calendar.current.isDateInToday(item.date) {
                    Text(verbatim: Browse.weekday(item.date, locale: locale))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(width: 46, alignment: .leading)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    if let company {
                        CompanyAvatar(company: company, size: 18)
                        Text(verbatim: company.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                            .lineLimit(1)
                    } else {
                        let source = NewsSource.named(item.source)
                        LogoTile(logo: source?.logo ?? "NewsLogoHCA", color: source?.color ?? .accentColor)
                            .frame(width: 18, height: 18)
                            .clipShape(.rect(cornerRadius: 5))
                        Text(verbatim: item.source)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                            .lineLimit(1)
                    }
                    Text(item.topic.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                Coverage(item: item)
                    .padding(.top, 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct NewsRows: View {
    let items: [NewsItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Divider()
                }
                NewsLink(item: item) {
                    HStack(spacing: 12) {
                        NewsThumbnail(item: item)
                            .frame(width: 104, height: 58)
                            .clipShape(.rect(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 3) {
                            NewsCaption(item: item)
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .panel()
    }
}

private struct NewsCard: View {
    let item: NewsItem
    var isLarge = false

    var body: some View {
        NewsLink(item: item) {
            VStack(alignment: .leading, spacing: isLarge ? 12 : 8) {
                NewsThumbnail(item: item)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: isLarge ? 16 : 12))
                VStack(alignment: .leading, spacing: isLarge ? 5 : 3) {
                    NewsCaption(item: item)
                    Text(item.title)
                        .font(isLarge ? .headline : .subheadline.weight(.semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    Coverage(item: item)
                        .padding(.top, 2)
                }
                .padding(.horizontal, isLarge ? 4 : 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct FilterSheet: View {
    let items: [NewsItem]
    @Binding var day: Date?
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""
    @AppStorage(NewsTopic.hiddenKey) private var hiddenTopics = ""
    @AppStorage(NewsCountry.storageKey) private var country = NewsCountry.denmark
    @AppStorage(NewsSource.freeOnlyKey) private var freeOnly = false
    @AppStorage(NewsSource.stocksOnlyKey) private var stocksOnly = false
    @State private var isPickingOther = false
    @Environment(\.dismiss) private var dismiss

    private enum DateChoice: Hashable {
        case latest, today, yesterday, other
    }

    var body: some View {
        let topics = NewsTopic.hidden(in: hiddenTopics)
        let shownTopics = NewsTopic.allCases.filter { !stocksOnly || $0 != .culture }
        let dayItems = day.map { day in items.filter { Calendar.current.isDate($0.date, inSameDayAs: day) } } ?? items
        let unfiltered = NewsItem.visible(dayItems, hiddenSources: hiddenSources, hiddenTopics: "", freeOnly: freeOnly, stocksOnly: stocksOnly)
        let topicCounts = Dictionary(grouping: unfiltered, by: \.topic).mapValues(\.count)
        let matching = NewsItem.visible(dayItems, hiddenSources: hiddenSources, hiddenTopics: hiddenTopics, freeOnly: freeOnly, stocksOnly: stocksOnly).count
        let isDefault = hiddenSources.isEmpty && hiddenTopics.isEmpty && day == nil && country == .denmark

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 44) {
                    FilterSection("Categories") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                            CategoryTile(title: Text("All"), symbol: "square.grid.2x2", count: items.isEmpty ? nil : unfiltered.count, isOn: topics.isEmpty) {
                                hiddenTopics = ""
                            }
                            ForEach(shownTopics) { topic in
                                let count = topicCounts[topic] ?? 0
                                CategoryTile(title: Text(topic.title), symbol: topic.symbol, count: items.isEmpty ? nil : count, isOn: !topics.isEmpty && !topics.contains(topic), isEmpty: !items.isEmpty && count == 0) {
                                    toggle(topic, hidden: topics, shown: shownTopics)
                                }
                            }
                        }
                    }

                    dateSection

                    FilterSection("Sources") {
                        NavigationLink {
                            SourcesPage(items: dayItems) {
                                dismiss()
                            }
                        } label: {
                            SourcesRow(country: country, hidden: NewsSource.hidden(in: hiddenSources), freeOnly: freeOnly, stocksOnly: stocksOnly)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .background(Color(.canvas))
            .safeAreaInset(edge: .bottom) {
                ShowButton(count: items.isEmpty ? nil : matching) {
                    dismiss()
                }
            }
            .navigationTitle("Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") {
                        withAnimation(.snappy) {
                            hiddenSources = ""
                            hiddenTopics = ""
                            day = nil
                            country = .denmark
                            isPickingOther = false
                        }
                    }
                    .disabled(isDefault)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
        }
    }

    private var dateSection: some View {
        let calendar = Calendar.current
        let choice = Binding<DateChoice>(
            get: {
                guard !isPickingOther, let day else { return isPickingOther ? .other : .latest }
                if calendar.isDateInToday(day) { return .today }
                if calendar.isDateInYesterday(day) { return .yesterday }
                return .other
            },
            set: { value in
                withAnimation(.snappy) {
                    isPickingOther = value == .other
                    switch value {
                    case .latest: day = nil
                    case .today: day = calendar.startOfDay(for: .now)
                    case .yesterday: day = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: .now))
                    case .other: break
                    }
                }
            }
        )

        return FilterSection("Date") {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Date", selection: choice) {
                    Text("Latest").tag(DateChoice.latest)
                    Text("Today").tag(DateChoice.today)
                    Text("Yesterday").tag(DateChoice.yesterday)
                    Text("Other date").tag(DateChoice.other)
                }
                .pickerStyle(.segmented)
                .controlSize(.large)

                if choice.wrappedValue == .other {
                    DatePicker(
                        "Date",
                        selection: Binding(
                            get: { day ?? .now },
                            set: { day = calendar.startOfDay(for: $0) }
                        ),
                        in: ...Date.now,
                        displayedComponents: .date
                    )
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .padding(8)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private func toggle(_ topic: NewsTopic, hidden: Set<NewsTopic>, shown: [NewsTopic]) {
        var hidden = hidden
        if hidden.isEmpty {
            hidden = Set(NewsTopic.allCases).subtracting([topic])
        } else if hidden.contains(topic) {
            hidden.remove(topic)
        } else {
            hidden.insert(topic)
            if hidden.isSuperset(of: shown) {
                hidden = []
            }
        }
        hiddenTopics = hidden.map(\.rawValue).sorted().joined(separator: "\n")
    }
}

private struct FilterSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.title3.weight(.bold))
                .padding(.leading, 2)
            content
        }
    }
}

private struct ShowButton: View {
    let count: Int?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let count {
                    Text("Show \(count) stories")
                } else {
                    Text("Show stories")
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .buttonStyle(.glassProminent)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }
}

private struct SourcesRow: View {
    let country: NewsCountry
    let hidden: Set<String>
    let freeOnly: Bool
    let stocksOnly: Bool

    var body: some View {
        let sources = NewsSource.all.filter { $0.country == country && ($0.feed != nil || (stocksOnly && $0.id == NewsSource.hca.id)) }
        let on = sources.filter { !hidden.contains($0.name) }.count

        HStack(spacing: 14) {
            LogoStack(country: country)
            VStack(alignment: .leading, spacing: 2) {
                Text(country.title)
                    .font(.body.weight(.semibold))
                Group {
                    if on < sources.count {
                        Text("\(on) of \(sources.count) sources")
                    } else {
                        Text("\(sources.count) sources")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if freeOnly {
                    Label("Free articles only", systemImage: "lock.open")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
        .contentShape(.rect)
    }
}

private struct SourcesPage: View {
    let items: [NewsItem]
    let close: () -> Void
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""
    @AppStorage(NewsTopic.hiddenKey) private var hiddenTopics = ""
    @AppStorage(NewsCountry.storageKey) private var country = NewsCountry.denmark
    @AppStorage(NewsSource.freeOnlyKey) private var freeOnly = false
    @AppStorage(NewsSource.stocksOnlyKey) private var stocksOnly = false

    var body: some View {
        let hidden = NewsSource.hidden(in: hiddenSources)
        let counts = Dictionary(grouping: items, by: \.source).mapValues(\.count)
        let matching = NewsItem.visible(items, hiddenSources: hiddenSources, hiddenTopics: hiddenTopics, freeOnly: freeOnly, stocksOnly: stocksOnly).count
        let sources = NewsSource.all.filter { $0.country == country }

        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(spacing: 12) {
                    NavigationLink {
                        CountryPage(country: $country)
                    } label: {
                        HStack(spacing: 14) {
                            LogoStack(country: country)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Country")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(country.title)
                                    .font(.body.weight(.semibold))
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(16)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)

                    Toggle(isOn: $freeOnly.animation(.snappy)) {
                        VStack(alignment: .leading, spacing: 3) {
                            Label("Free articles only", systemImage: "lock.open")
                                .font(.body.weight(.semibold))
                            Text("Hides articles behind a paywall. A story from a paid outlet shows from a free one when it also covers it.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
                }

                if country == .denmark {
                    SourceGroup(title: "Danish media", sources: sources.filter { !$0.isTrade && (stocksOnly || $0.id != NewsSource.hca.id) }, hidden: hidden, counts: counts)
                    SourceGroup(title: "Trade media", sources: sources.filter(\.isTrade), hidden: hidden, counts: counts)
                } else {
                    let local = sources.filter { $0.language != nil }
                    if !local.isEmpty {
                        SourceGroup(title: "In the local language", sources: local, hidden: hidden, counts: counts)
                    }
                    SourceGroup(title: "In English", sources: sources.filter { $0.language == nil }, hidden: hidden, counts: counts)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Color(.canvas))
        .safeAreaInset(edge: .bottom) {
            ShowButton(count: items.isEmpty ? nil : matching, action: close)
        }
        .navigationTitle("Sources")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SourceGroup: View {
    let title: LocalizedStringKey
    let sources: [NewsSource]
    let hidden: Set<String>
    let counts: [String: Int]
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""

    var body: some View {
        let names = Set(sources.map(\.name))
        let isAllOn = hidden.isDisjoint(with: names)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(isAllOn ? "Deselect all" : "Select all") {
                    withAnimation(.snappy) {
                        hiddenSources = NewsSource.storing(hidden: isAllOn ? hidden.union(names) : hidden.subtracting(names))
                    }
                }
                .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 2)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), alignment: .leading, spacing: 22) {
                ForEach(sources) { source in
                    let isOn = !hidden.contains(source.name)
                    Button {
                        var updated = hidden
                        if isOn {
                            updated.insert(source.name)
                        } else {
                            updated.remove(source.name)
                        }
                        hiddenSources = NewsSource.storing(hidden: updated)
                    } label: {
                        SourceCard(source: source, count: counts[source.name] ?? 0, isOn: isOn)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }
}

private struct CategoryTile: View {
    let title: Text
    let symbol: String
    let count: Int?
    let isOn: Bool
    var isEmpty = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 42, height: 42)
                    .background(isOn ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.tint.opacity(0.12)), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    title
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    if let count {
                        Text("\(count) stories")
                            .font(.caption)
                            .foregroundStyle(isOn ? AnyShapeStyle(Color(.canvas).opacity(0.75)) : AnyShapeStyle(.secondary))
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(isOn ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.primary))
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(uiColor: .secondarySystemGroupedBackground)), in: .rect(cornerRadius: 22))
            .opacity(isEmpty && !isOn ? 0.45 : 1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .animation(.snappy, value: isOn)
    }
}

private struct LogoStack: View {
    let country: NewsCountry

    var body: some View {
        HStack(spacing: -10) {
            ForEach(Array(NewsSource.all.filter { $0.country == country && $0.feed != nil }.prefix(3))) { source in
                LogoTile(logo: source.logo, color: source.color)
                    .frame(width: 36, height: 36)
                    .clipShape(.rect(cornerRadius: 10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color(uiColor: .secondarySystemGroupedBackground), lineWidth: 2)
                    }
            }
        }
    }
}

private struct CountryPage: View {
    @Binding var country: NewsCountry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                ForEach(NewsCountry.allCases) { entry in
                    Button {
                        country = entry
                        dismiss()
                    } label: {
                        HStack(spacing: 14) {
                            LogoStack(country: entry)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.title)
                                    .font(.body.weight(.semibold))
                                Text("\(NewsSource.all.filter { $0.country == entry && $0.feed != nil }.count) sources")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if entry == country {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.tint)
                            }
                        }
                        .padding(.vertical, 6)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(entry == country ? .isSelected : [])
                }
            } footer: {
                Text("Each country shows its own media. Local language outlets are marked.")
            }
        }
        .navigationTitle("Country")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SourceCard: View {
    let source: NewsSource
    let count: Int
    let isOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LogoTile(logo: source.logo, color: source.color)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 14))
                .saturation(isOn ? 1 : 0)
                .opacity(isOn ? 1 : 0.4)
                .overlay(alignment: .bottomLeading) {
                    if let language = source.language {
                        LanguageBadge(code: language)
                            .padding(8)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                        .font(.title3.weight(.semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.accentColor)
                        .shadow(color: .black.opacity(0.25), radius: 3)
                        .padding(8)
                }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(verbatim: source.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if source.access != .free {
                        Image(systemName: source.access == .paid ? "lock.fill" : "lock.open.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(Text(source.access == .paid ? "Paywall" : "Partly behind a paywall"))
                    }
                }
                Text(isOn ? "\(count) stories" : "Tap to add")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
        }
        .animation(.snappy, value: isOn)
        .contentShape(.rect)
    }
}

private struct LanguageBadge: View {
    let code: String
    @Environment(\.locale) private var locale

    var body: some View {
        Text(verbatim: (locale.localizedString(forLanguageCode: code) ?? code).capitalized(with: locale))
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(.black.opacity(0.55), in: .capsule)
    }
}

private struct SourceTile: View {
    let source: NewsSource
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LogoTile(logo: source.logo, color: source.color)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: source.name)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Text("\(count) stories")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
        }
        .contentShape(.rect)
    }
}

struct Chip: View {
    let title: Text
    var symbol: String?
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol)
                }
                title
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isOn ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.primary))
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary.opacity(0.6)), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct NewsRow: View {
    let item: NewsItem

    var body: some View {
        NewsLink(item: item) {
            HStack(spacing: 12) {
                NewsThumbnail(item: item)
                    .frame(width: 72, height: 48)
                    .clipShape(.rect(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 3) {
                    NewsCaption(item: item)
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

private struct NewsLink<Label: View>: View {
    let item: NewsItem
    @ViewBuilder let label: () -> Label

    var body: some View {
        switch item {
        case .hca(let report):
            NavigationLink {
                ReportDetailView(report: report, showsImage: false)
            } label: {
                label()
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        case .external(let headline):
            NavigationLink {
                ArticleView(headline: headline)
            } label: {
                label()
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
}

struct ArticleView: View {
    let headline: Headline

    var body: some View {
        WebContainer(url: headline.url)
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(Text(verbatim: headline.source))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    ShareLink(item: headline.url)
                    Link(destination: headline.url) {
                        Image(systemName: "safari")
                    }
                    .accessibilityLabel("Open in Safari")
                }
            }
    }
}

struct Coverage: View {
    let item: NewsItem
    @State private var isShowingSources = false

    var body: some View {
        let others = item.outlets.dropFirst().compactMap(NewsSource.named)
        if case .external(let headline) = item, !others.isEmpty {
            Button {
                isShowingSources = true
            } label: {
                HStack(spacing: 6) {
                    HStack(spacing: 3) {
                        ForEach(others.prefix(4)) { source in
                            LogoTile(logo: source.logo, color: source.color)
                                .frame(width: 18, height: 18)
                                .clipShape(.circle)
                                .overlay(Circle().strokeBorder(.quaternary, lineWidth: 0.5))
                        }
                    }
                    Text("Also covered by \(others.count) outlets")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $isShowingSources) {
                CoverageSheet(headlines: NewsStore.shared.coverage(of: headline))
            }
        }
    }
}

private struct CoverageSheet: View {
    let headlines: [Headline]
    @Environment(\.dismiss) private var dismiss
    @State private var path: [URL] = []
    @State private var detent = PresentationDetent.medium

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("\(headlines.count) outlets cover this story")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                    DividedRows(items: headlines) { headline in
                        NavigationLink(value: headline.url) {
                            CoverageRow(headline: headline)
                        }
                        .buttonStyle(.plain)
                    }
                    .panel()
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Color(.canvas))
            .navigationTitle("Coverage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
            .navigationDestination(for: URL.self) { url in
                if let headline = headlines.first(where: { $0.url == url }) {
                    ArticleView(headline: headline)
                }
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .onChange(of: path) {
            if !path.isEmpty {
                detent = .large
            }
        }
    }
}

private struct CoverageRow: View {
    let headline: Headline
    @Environment(\.locale) private var locale

    var body: some View {
        let source = NewsSource.named(headline.source)
        HStack(alignment: .top, spacing: 12) {
            LogoTile(logo: source?.logo ?? "NewsLogoHCA", color: source?.color ?? .accentColor)
                .frame(width: 40, height: 40)
                .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(verbatim: headline.source)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                        .lineLimit(1)
                    if let language = source?.language {
                        Text(verbatim: language.uppercased())
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .overlay(Capsule().strokeBorder(.tertiary))
                    }
                    if NewsItem.external(headline).isPaywalled {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Text(verbatim: time)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Text(headline.title)
                    .font(.body.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .contentShape(.rect)
    }

    private var time: String {
        let style: Date.FormatStyle = Calendar.current.isDateInToday(headline.date) ? .dateTime.hour().minute() : .dateTime.weekday(.abbreviated).hour().minute()
        return headline.date.formatted(style.locale(locale))
    }
}

private struct NewsCaption: View {
    let item: NewsItem
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 6) {
            switch item {
            case .hca(let report):
                Text(verbatim: "HCA")
                    .font(.caption2.bold())
                    .foregroundStyle(Color(.canvas))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.tint, in: .capsule)
                if let name = report.company?.name {
                    Text(verbatim: name)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
            case .external(let headline):
                Text(verbatim: headline.source)
                    .fontWeight(.semibold)
                    .foregroundStyle(.tint)
                    .lineLimit(1)
                if let language = NewsSource.named(headline.source)?.language {
                    Text(verbatim: language.uppercased())
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .overlay(Capsule().strokeBorder(.tertiary))
                }
            }
            Text(verbatim: item.date.formatted(.dateTime.hour().minute().locale(locale)))
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .font(.caption)
    }
}

private struct NewsThumbnail: View {
    let item: NewsItem

    var body: some View {
        if item.imageURL != nil {
            ContentImage(url: item.imageURL)
        } else if let source = NewsSource.named(item.source) {
            LogoTile(logo: source.logo, color: source.color)
        } else {
            Color.accentColor
        }
    }
}

struct LogoTile: View {
    let logo: String
    let color: Color

    var body: some View {
        color
            .overlay {
                Image(logo)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(0.6)
            }
    }
}
