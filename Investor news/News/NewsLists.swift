import SwiftUI
import WidgetKit

struct NewsListPage: View {
    let title: Text
    let items: [NewsItem]
    var leadsWithCompany = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 32) {
                if hasSamples {
                    DemoBadge()
                }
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

    private var hasSamples: Bool {
        items.contains { item in
            if case .external(let headline) = item { headline.isSample } else { false }
        }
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

func newsDayTitle(_ day: Date, locale: Locale) -> Text {
    if Calendar.current.isDateInToday(day) {
        Text("Today")
    } else if Calendar.current.isDateInYesterday(day) {
        Text("Yesterday")
    } else {
        Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)))
    }
}

struct NewsSearchResults: View {
    let items: [NewsItem]
    let query: String
    @State private var source: String?
    @State private var topic: NewsTopic?
    @State private var debounced = ""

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
                    if !debounced.isEmpty {
                        ContentUnavailableView.search(text: debounced)
                            .padding(.top, 40)
                    }
                } else {
                    NewsTimeline(items: Array(results.prefix(150)))
                    if results.count > 150 {
                        Text("Only the newest 150 results are shown.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(.canvas))
        .task(id: query) {
            guard !query.isEmpty else {
                debounced = ""
                return
            }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            debounced = query
        }
    }

    private var matches: [NewsItem] {
        let terms = debounced.split(whereSeparator: \.isWhitespace)
        guard !terms.isEmpty else { return [] }
        return items.filter { item in
            let text = [item.title, item.source, item.company ?? ""].joined(separator: " ")
            return terms.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }
}

struct LatestTimeline: View {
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
                        LogoTile(name: item.source, color: source?.color ?? .accentColor)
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
        LazyVStack(alignment: .leading, spacing: 12) {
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

struct NewsCard: View {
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
