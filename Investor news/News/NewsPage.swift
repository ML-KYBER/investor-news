import SwiftUI
import TipKit
import WidgetKit

struct NewsView: View {
    @State private var store = NewsStore.shared
    @AppStorage(NewsCountry.storageKey) private var country = NewsCountry.denmark
    @State private var day: Date?
    @State private var isLoadingDay = false
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""
    @AppStorage(Demo.key) private var isDemo = true
    @AppStorage("language") private var language = AppLanguage.preferred
    @Environment(\.scenePhase) private var scenePhase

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
            .task(id: [country.rawValue, hiddenSources, String(isDemo), language.rawValue, String(scenePhase == .active)]) {
                guard scenePhase == .active else { return }
                if let last = store.loadedAt[NewsStore.key(country, hiddenSources)] {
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
    @AppStorage(Demo.key) private var isDemo = true
    @State private var tips = TipGroup(.ordered) {
        NewsModeTip()
        NewsFilterTip()
    }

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
                    ReadingListRow()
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

                    if !top.isEmpty || showsFollowed {
                        HStack(alignment: .firstTextBaseline) {
                            if stocksOnly {
                                TopStoriesSwitch(followedOnly: $followedOnly)
                                if isDemo {
                                    DemoBadge()
                                }
                            } else {
                                SectionTitle(title: "Top stories", isSample: isDemo)
                            }
                            if !top.isEmpty {
                                Button {
                                    NewsPlay.shared.isPlaying = true
                                } label: {
                                    Label("Play", systemImage: "play.fill")
                                        .font(.subheadline.weight(.semibold))
                                }
                                .accessibilityLabel(Text("Play news"))
                                .padding(.trailing, 4)
                            }
                        }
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
                        SectionTitle(title: "Latest", isSample: isDemo) {
                            NewsListPage(title: Text(allTitle), items: shown)
                        }
                        LatestTimeline(items: latest)
                    }
                }

                let shelves = NewsTopic.allCases.compactMap { topic -> (topic: NewsTopic, all: [NewsItem], fresh: [NewsItem])? in
                    let all = shown.filter { !$0.isHCA && $0.topic == topic }
                    let fresh = all.filter { !usedIDs.contains($0.id) }
                    return fresh.count >= 2 ? (topic, all, fresh) : nil
                }
                let busiest = Set(shelves.sorted { $0.fresh.count > $1.fresh.count }.prefix(5).map(\.topic))
                ForEach(shelves.filter { busiest.contains($0.topic) }, id: \.topic) { shelf in
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: shelf.topic.title) {
                            NewsListPage(title: Text(shelf.topic.title), items: shelf.all)
                        }
                        Shelf(fraction: 4) {
                            ForEach(shelf.fresh.prefix(8)) { item in
                                NewsCard(item: item, isLarge: true)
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
                        SectionTitle(title: "Sources", isSample: isDemo)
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
            NewsSearchResults(items: isSearching ? NewsItem.visible(items, hiddenSources: hiddenSources, hiddenTopics: "", freeOnly: freeOnly, stocksOnly: stocksOnly) : [], query: query)
                .opacity(isSearching ? 1 : 0)
                .allowsHitTesting(isSearching)
                .accessibilityHidden(!isSearching)
        }
        .navigationTitle(Text("News"))
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                NewsModeSwitch(stocksOnly: $stocksOnly)
                    .popoverTip(tips.currentTip as? NewsModeTip)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .expandingSearch(text: $query, prompt: "Search news") {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    NewsFilterTip().invalidate(reason: .actionPerformed)
                    isPickingSources = true
                } label: {
                    Image(systemName: hiddenSources.isEmpty && hiddenTopics.isEmpty && day == nil && country == .denmark ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                }
                .accessibilityLabel("Filter")
                .popoverTip(tips.currentTip as? NewsFilterTip)
            }
        }
        .onChange(of: stocksOnly) {
            NewsModeTip().invalidate(reason: .actionPerformed)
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
        .accessibilityAction(named: "Play news") {
            NewsPlay.shared.isPlaying = true
        }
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
