import SwiftUI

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

    var frontPage: Int? {
        switch self {
        case .hca: nil
        case .external(let headline): headline.frontPage
        }
    }

    var isHCA: Bool {
        if case .hca = self { true } else { false }
    }

    var rank: Int {
        NewsSource.all.firstIndex { $0.name == source } ?? 0
    }

    static func topStories(_ items: [NewsItem], count: Int) -> [NewsItem] {
        let since = Date.now.addingTimeInterval(-86_400)
        var picked = Array(items.filter { $0.frontPage != nil && $0.date > since }.sorted { ($0.frontPage ?? 0) < ($1.frontPage ?? 0) }.prefix(count))
        let ids = Set(picked.map(\.id))
        picked += items.filter { $0.imageURL != nil && !ids.contains($0.id) }.prefix(count - picked.count)
        if let lead = picked.firstIndex(where: { $0.imageURL != nil }), lead > 0 {
            picked.insert(picked.remove(at: lead), at: 0)
        }
        return picked
    }

    static func visible(_ items: [NewsItem], hiddenSources: String, hiddenTopics: String) -> [NewsItem] {
        let sources = NewsSource.hidden(in: hiddenSources)
        let topics = NewsTopic.hidden(in: hiddenTopics)
        var seen = Set<String>()
        return items.filter { item in
            !sources.contains(item.source) && !topics.contains(item.topic)
                && seen.insert(item.title.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")).inserted
        }
    }
}

struct NewsView: View {
    @State private var headlines: [NewsCountry: [Headline]] = [:]
    @AppStorage(NewsCountry.storageKey) private var country = NewsCountry.denmark
    @State private var comments = Feed(fetch: { cursor in try await InderesAPI.comments(after: cursor) })
    @State private var hasLoaded = false
    @State private var day: Date?
    @State private var isLoadingDay = false
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""

    var body: some View {
        NavigationStack {
            NewsPage(
                items: ((country == .denmark ? comments.items.map(NewsItem.hca) : []) + (headlines[country] ?? []).map(NewsItem.external)).sorted { ($0.date, $1.rank) > ($1.date, $0.rank) },
                isLoading: !hasLoaded || headlines[country] == nil || isLoadingDay,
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
                while !Task.isCancelled {
                    await load()
                    try? await Task.sleep(for: .seconds(120))
                }
            }
        }
    }

    private func load() async {
        let country = country
        async let latest = MarketNews.latest(country: country)
        async let commentsLoad: Void = comments.reload()
        headlines[country] = await latest
        await commentsLoad
        hasLoaded = true
        if let day {
            await loadComments(until: day)
        }
    }

    private func loadComments(until day: Date) async {
        var pages = 0
        while pages < 12, comments.canLoadMore, let oldest = comments.items.last?.createdAt, oldest >= day {
            await comments.loadMore()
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
    @State private var query = ""
    @State private var isPickingSources = false

    var body: some View {
        let dayItems = day.map { day in items.filter { Calendar.current.isDate($0.date, inSameDayAs: day) } } ?? items
        let shown = NewsItem.visible(dayItems, hiddenSources: hiddenSources, hiddenTopics: hiddenTopics)
        let top = NewsItem.topStories(shown, count: 7)
        let topIDs = Set(top.map(\.id))
        let rest = shown.filter { !topIDs.contains($0.id) }
        let hca = rest.filter(\.isHCA)
        let latest = Array(rest.filter { !$0.isHCA }.prefix(6))
        let usedIDs = topIDs.union(latest.map(\.id))
        let topics = NewsTopic.hidden(in: hiddenTopics)

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 18) {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            Chip(title: Text("All"), symbol: "square.grid.2x2", isOn: topics.isEmpty) {
                                hiddenTopics = ""
                            }
                            ForEach(NewsTopic.allCases) { topic in
                                Chip(title: Text(topic.title), symbol: topic.symbol, isOn: !topics.isEmpty && !topics.contains(topic)) {
                                    toggle(topic, hidden: topics)
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()

                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(NewsCountry.allCases) { entry in
                                Chip(title: Text(verbatim: entry.flag + " ") + Text(entry.title), isOn: country == entry) {
                                    country = entry
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                    .padding(.top, -8)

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
                    }
                }

                if !hca.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "From HCA") {
                            NewsListPage(title: Text("From HCA"), items: shown.filter(\.isHCA))
                        }
                        Shelf(fraction: 2) {
                            ForEach(hca.prefix(10)) { item in
                                NewsCard(item: item)
                            }
                        }
                    }
                }

                if !latest.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Latest") {
                            NewsListPage(title: Text("All news"), items: shown)
                        }
                        NewsRows(items: latest)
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
                            Shelf(fraction: 2) {
                                ForEach(fresh.prefix(10)) { item in
                                    NewsCard(item: item)
                                }
                            }
                        }
                    }
                }

                let sources = NewsSource.all.compactMap { source -> (source: NewsSource, items: [NewsItem])? in
                    let items = shown.filter { $0.source == source.name }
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
        .background(Color(.canvas))
        .overlay {
            if shown.isEmpty {
                if isLoading {
                    ProgressView()
                } else if day != nil && dayItems.isEmpty {
                    ContentUnavailableView("No news on this day", systemImage: "calendar", description: Text("The news feeds only keep the last day or two. HCA's own posts go further back."))
                } else if items.isEmpty {
                    ContentUnavailableView("No news yet", systemImage: "newspaper")
                } else {
                    ContentUnavailableView("No news matches your filter", systemImage: "line.3.horizontal.decrease.circle", description: Text("Change the filter to see more."))
                }
            }
        }
        .overlay {
            let isSearching = !query.trimmingCharacters(in: .whitespaces).isEmpty
            NewsSearchResults(items: NewsItem.visible(items, hiddenSources: hiddenSources, hiddenTopics: ""), query: query)
                .opacity(isSearching ? 1 : 0)
                .allowsHitTesting(isSearching)
                .accessibilityHidden(!isSearching)
        }
        .pageTitle(day.map { newsDayTitle($0, locale: locale) } ?? Text("News"))
        .expandingSearch(text: $query, prompt: "Search news") {
            if day != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Latest") {
                        day = nil
                    }
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isPickingSources = true
                } label: {
                    Image(systemName: hiddenSources.isEmpty && day == nil ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                }
                .accessibilityLabel("Filter")
            }
        }
        .sheet(isPresented: $isPickingSources) {
            FilterSheet(counts: Dictionary(grouping: items, by: \.source).mapValues(\.count), day: $day)
        }
    }

    private func toggle(_ topic: NewsTopic, hidden: Set<NewsTopic>) {
        var hidden = hidden
        if hidden.isEmpty {
            hidden = Set(NewsTopic.allCases).subtracting([topic])
        } else if hidden.contains(topic) {
            hidden.remove(topic)
        } else {
            hidden.insert(topic)
            if hidden.count == NewsTopic.allCases.count {
                hidden = []
            }
        }
        hiddenTopics = hidden.map(\.rawValue).sorted().joined(separator: "\n")
    }
}

private struct NewsListPage: View {
    let title: Text
    let items: [NewsItem]

    var body: some View {
        ScrollView {
            NewsTimeline(items: items)
                .padding(.horizontal)
                .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(title)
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

    var body: some View {
        NewsLink(item: item) {
            VStack(alignment: .leading, spacing: 8) {
                NewsThumbnail(item: item)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    NewsCaption(item: item)
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                .padding(.horizontal, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct FilterSheet: View {
    let counts: [String: Int]
    @Binding var day: Date?
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""
    @AppStorage(NewsCountry.storageKey) private var country = NewsCountry.denmark
    @State private var isPickingOther = false
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let hidden = NewsSource.hidden(in: hiddenSources)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    dateSection
                    Text("Choose the sources you want in News and on Today.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                    let sources = NewsSource.all.filter { $0.country == country }
                    if country == .denmark {
                        group("Danish media", sources: sources.filter { !$0.isTrade }, hidden: hidden)
                        group("Trade media", sources: sources.filter(\.isTrade), hidden: hidden)
                    } else {
                        let local = sources.filter { $0.language != nil }
                        if !local.isEmpty {
                            group("In the local language", sources: local, hidden: hidden)
                        }
                        group("In English", sources: sources.filter { $0.language == nil }, hidden: hidden)
                    }
                }
                .padding()
            }
            .background(Color(.canvas))
            .navigationTitle("Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") {
                        hiddenSources = ""
                        day = nil
                    }
                    .disabled(hiddenSources.isEmpty && day == nil)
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
        let isToday = day.map(calendar.isDateInToday) ?? false
        let isYesterday = day.map(calendar.isDateInYesterday) ?? false
        let isOther = day != nil && !isToday && !isYesterday

        return VStack(alignment: .leading, spacing: 12) {
            Text("Date")
                .font(.footnote.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    Chip(title: Text("Latest"), isOn: day == nil) {
                        day = nil
                        isPickingOther = false
                    }
                    Chip(title: Text("Today"), isOn: isToday) {
                        day = calendar.startOfDay(for: .now)
                        isPickingOther = false
                    }
                    Chip(title: Text("Yesterday"), isOn: isYesterday) {
                        day = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: .now))
                        isPickingOther = false
                    }
                    Chip(
                        title: isOther ? Text(day?.formatted(.dateTime.day().month(.abbreviated).locale(locale)) ?? "") : Text("Other date"),
                        symbol: "calendar",
                        isOn: isOther || isPickingOther
                    ) {
                        isPickingOther.toggle()
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            if isPickingOther {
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
                .panel()
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.snappy, value: isPickingOther)
    }

    private func group(_ title: LocalizedStringKey, sources: [NewsSource], hidden: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 2), alignment: .leading, spacing: 18) {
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
                Text(verbatim: source.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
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

private struct Chip: View {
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

struct NewsPreview: View {
    let items: [NewsItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let lead = items.first {
                NewsLink(item: lead) {
                    VStack(alignment: .leading, spacing: 8) {
                        NewsThumbnail(item: lead)
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .clipShape(.rect(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 3) {
                            NewsCaption(item: lead)
                            Text(lead.title)
                                .font(.headline)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(.horizontal, 2)
                    }
                }
            }
            ForEach(items.dropFirst()) { item in
                Divider()
                NewsRow(item: item)
            }
        }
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

private struct ArticleView: View {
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

private struct LogoTile: View {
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
