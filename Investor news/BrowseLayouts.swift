import SwiftUI

enum Browse {
    static let columns = [
        GridItem(.flexible(), spacing: 12, alignment: .top),
        GridItem(.flexible(), spacing: 12, alignment: .top),
    ]

    static func groups<Item>(_ items: [Item], by component: Calendar.Component, date: (Item) -> Date) -> [(start: Date, items: [Item])] {
        var groups: [(start: Date, items: [Item])] = []
        for item in items {
            let moment = date(item)
            let start = Calendar.current.dateInterval(of: component, for: moment)?.start ?? moment
            if let index = groups.firstIndex(where: { $0.start == start }) {
                groups[index].items.append(item)
            } else {
                groups.append((start: start, items: [item]))
            }
        }
        return groups
    }

    static func agenda<Item>(_ items: [Item], day: (Item) -> Date?) -> [(start: Date, items: [Item])] {
        var groups: [Date: [Item]] = [:]
        for item in items {
            guard let moment = day(item) else { continue }
            groups[Calendar.current.startOfDay(for: moment), default: []].append(item)
        }
        return groups.keys.sorted().map { (start: $0, items: groups[$0] ?? []) }
    }

    static func month(_ date: Date, locale: Locale) -> String {
        let format: Date.FormatStyle = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
            ? .dateTime.month(.wide)
            : .dateTime.month(.wide).year()
        return sentence(date.formatted(format.locale(locale)), locale: locale)
    }

    static func weekday(_ date: Date, locale: Locale) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return String(localized: LocalizedStringResource("Today", locale: locale))
        }
        if calendar.isDateInTomorrow(date) {
            return String(localized: LocalizedStringResource("Tomorrow", locale: locale))
        }
        if calendar.isDateInYesterday(date) {
            return String(localized: LocalizedStringResource("Yesterday", locale: locale))
        }
        return sentence(date.formatted(.dateTime.weekday(.wide).locale(locale)), locale: locale)
    }

    static func day(_ date: Date, locale: Locale) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) || calendar.isDateInYesterday(date) || calendar.isDateInTomorrow(date) {
            return weekday(date, locale: locale)
        }
        return sentence(date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)), locale: locale)
    }

    static func sentence(_ text: String, locale: Locale) -> String {
        text.prefix(1).uppercased(with: locale) + text.dropFirst()
    }

    static func companies(in list: [Company]) -> [Company] {
        var counts: [String: (company: Company, count: Int)] = [:]
        for company in list {
            counts[company.name, default: (company: company, count: 0)].count += 1
        }
        return counts.values
            .sorted { $0.count == $1.count ? $0.company.name < $1.company.name : $0.count > $1.count }
            .map { $0.company }
    }
}

struct GroupHeading: View {
    let title: Text
    var detail: Text?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            title
                .font(.title3.weight(.bold))
            Spacer(minLength: 8)
            if let detail {
                detail
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }
}

struct CompanyFilter: View {
    let companies: [Company]
    @Binding var selection: String?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Chip(title: Text("All"), isOn: selection == nil) {
                    withAnimation(.snappy) {
                        selection = nil
                    }
                }
                ForEach(companies, id: \.name) { company in
                    CompanyChip(company: company, isOn: selection == company.name) {
                        withAnimation(.snappy) {
                            selection = selection == company.name ? nil : company.name
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

private struct CompanyChip: View {
    let company: Company
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                CompanyAvatar(company: company, size: 26)
                Text(verbatim: company.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isOn ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.primary))
            .padding(.leading, 6)
            .padding(.trailing, 14)
            .padding(.vertical, 6)
            .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary.opacity(0.6)), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct PlayBadge: View {
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: "play.fill")
            .font(.system(size: size * 0.4, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(.black.opacity(0.5), in: .circle)
    }
}

struct VideoTile: View {
    let presentation: Presentation
    var showsCompany = true
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ContentImage(url: presentation.imgUrl)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 14))
                .overlay(alignment: .topLeading) {
                    if presentation.isLive == true {
                        LiveBadge()
                            .padding(8)
                    } else if SignUps.shared.isUpcoming(presentation) {
                        SignedUpBadge()
                            .padding(8)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    PlayBadge()
                        .padding(8)
                }
            VStack(alignment: .leading, spacing: 4) {
                if showsCompany, let company = presentation.company {
                    HStack(spacing: 6) {
                        CompanyAvatar(company: company, size: 18)
                        Text(verbatim: company.name)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                }
                Text(presentation.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                Text(verbatim: presentation.liveTime.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

struct VideoGrid: View {
    let items: [Presentation]
    var showsCompany = true

    var body: some View {
        LazyVGrid(columns: Browse.columns, alignment: .leading, spacing: 22) {
            ForEach(items) { presentation in
                NavigationLink {
                    PresentationDetailView(presentation: presentation)
                } label: {
                    VideoTile(presentation: presentation, showsCompany: showsCompany)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct ReportTile: View {
    let report: Report
    var showsCompany = true
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.secondary.opacity(0.12)
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay {
                    if report.imgUrl != nil {
                        ContentImage(url: report.imgUrl)
                    } else if let company = report.company {
                        CompanyAvatar(company: company, size: 52)
                    }
                }
                .clipShape(.rect(cornerRadius: 14))
                .overlay(alignment: .bottomLeading) {
                    if showsCompany, report.imgUrl != nil, let company = report.company {
                        CompanyAvatar(company: company, size: 30)
                            .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                            .padding(8)
                    }
                }
            VStack(alignment: .leading, spacing: 4) {
                if showsCompany, let company = report.company {
                    Text(verbatim: company.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                        .lineLimit(1)
                }
                Text(report.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                Text(verbatim: report.createdAt.formatted(.dateTime.day().month(.abbreviated).locale(locale)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

struct ReportGrid: View {
    let items: [Report]
    var showsCompany = true

    var body: some View {
        LazyVGrid(columns: Browse.columns, alignment: .leading, spacing: 22) {
            ForEach(items) { report in
                NavigationLink {
                    ReportDetailView(report: report)
                } label: {
                    ReportTile(report: report, showsCompany: showsCompany)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct DateTile: View {
    let date: Date
    var showsMonth = false
    @Environment(\.locale) private var locale

    var body: some View {
        let label: Date.FormatStyle = showsMonth ? .dateTime.month(.abbreviated) : .dateTime.weekday(.abbreviated)
        VStack(spacing: 0) {
            Text(verbatim: date.formatted(label.locale(locale)))
                .font(.caption2.weight(.bold))
                .textCase(.uppercase)
                .foregroundStyle(.tint)
                .lineLimit(1)
            Text(verbatim: "\(Calendar.current.component(.day, from: date))")
                .font(.title3.weight(.bold))
                .monospacedDigit()
        }
        .frame(width: 48, height: 48)
        .background(.tint.opacity(0.1), in: .rect(cornerRadius: 12))
    }
}

struct TimelineEntry<Marker: View, Content: View>: View {
    let isLast: Bool
    @ViewBuilder let marker: () -> Marker
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 6) {
                marker()
                    .frame(width: 30, height: 30)
                if !isLast {
                    Capsule()
                        .fill(.quaternary)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 30)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, isLast ? 0 : 18)
        }
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(.rect)
    }
}

struct AgendaDay<Content: View>: View {
    let day: Date
    var detail: Text?
    @ViewBuilder let content: () -> Content
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                DateTile(date: day)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: Browse.weekday(day, locale: locale))
                        .font(.title3.weight(.bold))
                    Text(verbatim: day.formatted(.dateTime.day().month(.wide).year().locale(locale)))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if let detail {
                    detail
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)
            content()
        }
    }
}

struct StripDay: Identifiable {
    let day: Date
    let count: Int?

    var id: Date { day }
}

struct DayStrip: View {
    let days: [StripDay]
    let select: (Date) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(days) { entry in
                    Button {
                        select(entry.day)
                    } label: {
                        VStack(spacing: 3) {
                            Text(verbatim: entry.day.formatted(.dateTime.weekday(.abbreviated).locale(locale)))
                                .font(.caption2.weight(.semibold))
                                .textCase(.uppercase)
                                .foregroundStyle(.secondary)
                            Text(verbatim: "\(Calendar.current.component(.day, from: entry.day))")
                                .font(.title3.weight(.bold))
                                .monospacedDigit()
                            Text(verbatim: entry.count.map { "\($0)" } ?? " ")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.tint)
                        }
                        .frame(width: 54, height: 74)
                        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
                        .overlay {
                            if Calendar.current.isDateInToday(entry.day) {
                                RoundedRectangle(cornerRadius: 16)
                                    .strokeBorder(.tint, lineWidth: 1.5)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

struct AgendaFeedPage<Item: Identifiable, Row: View>: View {
    let feed: Feed<Item>
    let day: (Item) -> Date?
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        ScrollViewReader { proxy in
            FeedList(feed: feed, emptyTitle: "Nothing scheduled", symbol: "calendar") { items in
                let days = Browse.agenda(items, day: day)
                if days.count > 1 {
                    DayStrip(days: days.indices.map { index in
                        StripDay(day: days[index].start, count: index == days.count - 1 && feed.canLoadMore ? nil : days[index].items.count)
                    }) { selected in
                        withAnimation(.snappy) {
                            proxy.scrollTo(selected, anchor: .top)
                        }
                    }
                }
                ForEach(days, id: \.start) { group in
                    AgendaDay(day: group.start) {
                        DividedRows(items: group.items, row: row)
                            .panel()
                    }
                    .id(group.start)
                }
            }
        }
    }
}

struct VideoLibrary: View {
    let title: LocalizedStringKey
    let feed: Feed<Presentation>
    var include: (Presentation) -> Bool = { _ in true }
    var showsCompany = true
    @State private var company: String?
    @Environment(\.locale) private var locale

    var body: some View {
        FeedList(feed: feed, emptyTitle: "No videos yet", symbol: "play.rectangle") { items in
            let included = items.filter(include)
            let companies = showsCompany ? Browse.companies(in: included.compactMap(\.company)) : []
            let shown = included.filter { company == nil || $0.company?.name == company }
            let upcoming = shown.filter(\.isLiveOrUpcoming).sorted { $0.liveTime < $1.liveTime }
            if companies.count > 1 {
                CompanyFilter(companies: companies, selection: $company)
            }
            if !upcoming.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text("Upcoming"))
                    ForEach(upcoming) { presentation in
                        NavigationLink {
                            PresentationDetailView(presentation: presentation)
                        } label: {
                            UpcomingCard(presentation: presentation, showsCompany: showsCompany)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            ForEach(Browse.groups(shown.filter { !$0.isLiveOrUpcoming }, by: .month, date: \.liveTime), id: \.start) { group in
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text(verbatim: Browse.month(group.start, locale: locale)))
                    VideoGrid(items: group.items, showsCompany: showsCompany)
                }
            }
        }
        .pageTitle(Text(title))
    }
}

private struct UpcomingCard: View {
    let presentation: Presentation
    let showsCompany: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        ContentCard(
            imageURL: presentation.imgUrl,
            title: presentation.title,
            caption: presentation.liveTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(locale)),
            isLive: presentation.isLive == true,
            isSignedUp: SignUps.shared.isUpcoming(presentation),
            isToday: Calendar.current.isDateInToday(presentation.liveTime),
            company: showsCompany ? presentation.company : nil,
            startsAt: presentation.liveTime
        )
    }
}

struct ResearchLibrary: View {
    let title: LocalizedStringKey
    let feed: Feed<Report>
    var showsCompany = true
    @State private var company: String?
    @Environment(\.locale) private var locale

    var body: some View {
        FeedList(feed: feed, emptyTitle: "No research yet", symbol: "doc.text") { items in
            let companies = showsCompany ? Browse.companies(in: items.compactMap(\.company)) : []
            let shown = items.filter { company == nil || $0.company?.name == company }
            if companies.count > 1 {
                CompanyFilter(companies: companies, selection: $company)
            }
            if let lead = shown.first {
                NavigationLink {
                    ReportDetailView(report: lead)
                } label: {
                    ContentCard(
                        imageURL: lead.imgUrl,
                        title: lead.title,
                        caption: lead.createdAt.formatted(.dateTime.day().month(.wide).year().locale(locale)),
                        company: showsCompany ? lead.company : nil
                    )
                }
                .buttonStyle(.plain)
            }
            ForEach(Browse.groups(Array(shown.dropFirst()), by: .month, date: \.createdAt), id: \.start) { group in
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text(verbatim: Browse.month(group.start, locale: locale)))
                    ReportGrid(items: group.items, showsCompany: showsCompany)
                }
            }
        }
        .pageTitle(Text(title))
    }
}

struct MorgenborsPage: View {
    let feed: Feed<Presentation>
    @Environment(\.locale) private var locale

    var body: some View {
        FeedList(feed: feed, emptyTitle: "No episodes yet", symbol: "sunrise") { items in
            if let latest = items.first {
                NavigationLink {
                    PresentationDetailView(presentation: latest)
                } label: {
                    EpisodeHero(episode: latest)
                }
                .buttonStyle(.plain)
            }
            ForEach(Browse.groups(Array(items.dropFirst()), by: .month, date: \.liveTime), id: \.start) { group in
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text(verbatim: Browse.month(group.start, locale: locale)))
                    DividedRows(items: group.items) { episode in
                        NavigationLink {
                            PresentationDetailView(presentation: episode)
                        } label: {
                            EpisodeRow(episode: episode)
                        }
                        .buttonStyle(.plain)
                    }
                    .panel()
                }
            }
        }
        .pageTitle(Text(verbatim: "Morgenbørs"))
    }
}

private struct EpisodeHero: View {
    let episode: Presentation
    @Environment(\.locale) private var locale

    var body: some View {
        Color.black
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay {
                Image("MorgenborsCover")
                    .resizable()
                    .scaledToFill()
            }
            .overlay {
                LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            }
            .overlay(alignment: .topLeading) {
                if episode.isLive == true {
                    LiveBadge()
                        .padding(16)
                }
            }
            .overlay(alignment: .bottomLeading) {
                HStack(alignment: .bottom, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Latest episode")
                            .font(.caption.weight(.bold))
                            .textCase(.uppercase)
                            .foregroundStyle(.white.opacity(0.75))
                        Text(episode.title)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                        Text(verbatim: Browse.sentence(episode.liveTime.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)), locale: locale))
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "play.fill")
                        .font(.title3)
                        .foregroundStyle(.black)
                        .frame(width: 52, height: 52)
                        .background(.white, in: .circle)
                }
                .padding(18)
            }
            .clipShape(.rect(cornerRadius: 24))
            .contentShape(.rect)
    }
}

private struct EpisodeRow: View {
    let episode: Presentation
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 14) {
            DateTile(date: episode.liveTime)
            VStack(alignment: .leading, spacing: 3) {
                Text(episode.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(verbatim: Browse.sentence(episode.liveTime.formatted(.dateTime.weekday(.wide).hour().minute().locale(locale)), locale: locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "play.circle.fill")
                .font(.title2)
                .foregroundStyle(.tint)
        }
        .contentShape(.rect)
    }
}

struct ReportTimelinePage: View {
    let title: LocalizedStringKey
    let feed: Feed<Report>
    var symbol = "newspaper"
    @Environment(\.locale) private var locale

    var body: some View {
        FeedList(feed: feed, emptyTitle: "No results", symbol: symbol) { items in
            ForEach(Browse.groups(items, by: .month, date: \.createdAt), id: \.start) { group in
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text(verbatim: Browse.month(group.start, locale: locale)))
                    DividedRows(items: group.items) { report in
                        NavigationLink {
                            ReportDetailView(report: report, showsImage: false)
                        } label: {
                            DatedRow(date: report.createdAt, title: report.title)
                        }
                        .buttonStyle(.plain)
                    }
                    .panel()
                }
            }
        }
        .pageTitle(Text(title))
    }
}

private struct DatedRow: View {
    let date: Date
    let title: String
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            DateTile(date: date)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: date.formatted(.dateTime.hour().minute().locale(locale)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}

struct UpcomingAgenda: View {
    let feed: Feed<Presentation>

    var body: some View {
        AgendaFeedPage(feed: feed, day: { $0.liveTime }) { presentation in
            NavigationLink {
                PresentationDetailView(presentation: presentation)
            } label: {
                AgendaPresentationRow(presentation: presentation)
            }
            .buttonStyle(.plain)
        }
        .pageTitle(Text("Upcoming"))
    }
}

private struct AgendaPresentationRow: View {
    let presentation: Presentation
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 12) {
            ContentImage(url: presentation.imgUrl)
                .frame(width: 112, height: 63)
                .clipShape(.rect(cornerRadius: 10))
                .overlay(alignment: .topLeading) {
                    if presentation.isLive == true {
                        LiveBadge()
                            .padding(5)
                    }
                }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(verbatim: presentation.liveTime.formatted(.dateTime.hour().minute().locale(locale)))
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.tint)
                    if let company = presentation.company {
                        Text(verbatim: company.name)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                }
                Text(presentation.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if SignUps.shared.isUpcoming(presentation) {
                    SignedUpBadge()
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}
