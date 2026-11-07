import SwiftUI

struct RadarEvent: Identifiable {
    enum Kind {
        case announcement(Announcement)
        case media(Headline)
        case hca(Report)
        case insider(InsiderTrade)
        case short(holder: String, percent: Double)
    }

    let id: String
    let company: Company
    let date: Date
    let hasTime: Bool
    let kind: Kind

    static func events(watchlist: Watchlist, radar: RadarStore, desk: MarketDesk, news: NewsStore, language: String, now: Date = .now) -> [RadarEvent] {
        let weekAgo = now.addingTimeInterval(-7 * 86_400)
        var events: [RadarEvent] = []
        for company in watchlist.companies {
            guard let slug = company.slug else { continue }
            let own = ((radar.details[slug]?.announcements ?? []) + desk.announcements.filter { $0.report.companies?.contains { $0.slug == slug } == true }).preferring(language)
            for announcement in own where announcement.report.createdAt > weekAgo {
                events.append(RadarEvent(id: "a-" + announcement.id, company: company, date: announcement.report.createdAt, hasTime: true, kind: .announcement(announcement)))
            }
            var stories = Set<Int>()
            for headline in news.danish where headline.date > weekAgo && headline.companies.contains(slug) {
                if let story = headline.story, !stories.insert(story).inserted {
                    continue
                }
                events.append(RadarEvent(id: "m-" + slug + headline.url.absoluteString, company: company, date: headline.date, hasTime: true, kind: .media(headline)))
            }
            for post in news.comments.items where post.createdAt > weekAgo && post.companies?.contains(where: { $0.slug == slug }) == true {
                events.append(RadarEvent(id: "h-" + slug + post.id, company: company, date: post.createdAt, hasTime: true, kind: .hca(post)))
            }
            for trade in radar.details[slug]?.insiderTrades ?? [] {
                guard let day = trade.day, day > weekAgo else { continue }
                events.append(RadarEvent(id: "i-" + trade.id, company: company, date: day, hasTime: false, kind: .insider(trade)))
            }
            for shorted in desk.shorts where shorted.company?.slug == slug {
                for position in shorted.positions {
                    guard let day = position.day, day > weekAgo else { continue }
                    events.append(RadarEvent(id: "s-" + slug + position.id, company: company, date: day, hasTime: false, kind: .short(holder: position.positionHolder, percent: position.netShortPercent)))
                }
            }
        }
        return events.sorted { $0.date > $1.date }
    }
}

struct RadarFeedSection: View {
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared
    @State private var news = NewsStore.shared
    @Environment(MarketDesk.self) private var desk
    @Environment(\.locale) private var locale

    var body: some View {
        let events = RadarEvent.events(watchlist: watchlist, radar: radar, desk: desk, news: news, language: locale.language.languageCode?.identifier ?? "da")
        let shown = Array(events.filter { Calendar.current.isDateInToday($0.date) }.prefix(8))
        VStack(alignment: .leading, spacing: 14) {
            if events.count > shown.count {
                SectionTitle(title: "On your radar") {
                    RadarFeedPage(events: events)
                }
            } else {
                SectionTitle(title: "On your radar")
            }
            if shown.isEmpty {
                Text(events.isEmpty ? "Nothing new about your companies in the last week." : "Nothing new about your companies today.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .panel()
            } else {
                RadarTimeline(events: shown)
            }
        }
    }
}

private struct RadarTimeline: View {
    let events: [RadarEvent]
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(Browse.groups(events, by: .day, date: \.date), id: \.start) { group in
                VStack(alignment: .leading, spacing: 12) {
                    GroupHeading(title: Text(verbatim: Browse.day(group.start, locale: locale)))
                    DividedRows(items: group.items) { event in
                        RadarEventRow(event: event)
                    }
                    .panel()
                }
            }
        }
    }
}

private struct RadarFeedPage: View {
    let events: [RadarEvent]

    var body: some View {
        ScrollView {
            RadarTimeline(events: events)
                .padding(.horizontal)
                .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("On your radar"))
    }
}

private struct RadarEventRow: View {
    let event: RadarEvent
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            destination
        } label: {
            HStack(alignment: .top, spacing: 12) {
                CompanyAvatar(company: event.company, size: 36)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: symbol)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 18, height: 18)
                            .background(tint, in: .circle)
                            .overlay(Circle().strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 2))
                            .offset(x: 5, y: 5)
                    }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: event.company.name)
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                        label
                        if event.hasTime {
                            Text(verbatim: event.date.formatted(.dateTime.hour().minute().locale(locale)))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    Text(verbatim: title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if case .media(let headline) = event.kind, headline.outlets.count > 1 {
                        Coverage(item: .external(headline))
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var destination: some View {
        switch event.kind {
        case .announcement(let announcement):
            ReportDetailView(report: announcement.report, showsImage: false)
        case .media(let headline):
            ArticleView(headline: headline)
        case .hca(let post):
            ReportDetailView(report: post, showsImage: false)
        case .insider, .short:
            CompanyView(company: event.company)
        }
    }

    private var label: Text {
        switch event.kind {
        case .announcement(let announcement):
            announcement.kind.map { Text($0.title) } ?? Text("Company announcement")
        case .media(let headline):
            Text(verbatim: headline.source)
        case .hca:
            Text(verbatim: "HCA")
        case .insider:
            Text("Insider trade")
        case .short:
            Text("Short position")
        }
    }

    private var title: String {
        switch event.kind {
        case .announcement(let announcement):
            return announcement.report.title
        case .media(let headline):
            return headline.title
        case .hca(let post):
            return post.title
        case .insider(let trade):
            let who = trade.role.map { resolve($0) } ?? trade.insider ?? ""
            let volume = (trade.volume ?? 0).formatted(.number.precision(.fractionLength(0)).locale(locale))
            return String(localized: LocalizedStringResource("\(who): \(resolve(trade.kind)), \(volume) shares", locale: locale))
        case .short(let holder, let percent):
            let value = (percent / 100).formatted(.percent.precision(.fractionLength(2)).locale(locale))
            return String(localized: LocalizedStringResource("\(holder) holds \(value) short", locale: locale))
        }
    }

    private func resolve(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }

    private var symbol: String {
        switch event.kind {
        case .announcement(let announcement): announcement.kind?.symbol ?? "megaphone.fill"
        case .media: "newspaper.fill"
        case .hca: "text.bubble.fill"
        case .insider(let trade): trade.isBuy ? "arrow.up" : trade.isSell ? "arrow.down" : "person.fill"
        case .short: "chart.line.downtrend.xyaxis"
        }
    }

    private var tint: Color {
        switch event.kind {
        case .announcement: .accentColor
        case .media: .orange
        case .hca: .accentColor
        case .insider(let trade): trade.isBuy ? .green : trade.isSell ? .red : .gray
        case .short: .purple
        }
    }
}

struct RadarUpcomingSection: View {
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared

    var body: some View {
        let slugs = Set(watchlist.slugs)
        let today = Calendar.current.startOfDay(for: .now)
        let events = radar.upcoming
            .filter { event in event.company?.slug.map(slugs.contains) == true && (event.event.day ?? .distantPast) >= today }
            .sorted { ($0.event.day ?? .distantFuture) < ($1.event.day ?? .distantFuture) }
        if !events.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Upcoming")
                        .font(.title3.weight(.bold))
                    Spacer()
                    CalendarSyncButton()
                }
                .padding(.horizontal, 4)
                DividedRows(items: Array(events.prefix(6))) { event in
                    UpcomingRow(event: event)
                }
                .panel()
            }
        }
    }
}

private struct UpcomingRow: View {
    let event: MarketEvent
    @State private var holdings = Holdings.shared
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            if let company = event.company {
                CompanyView(company: company.company)
            }
        } label: {
            HStack(spacing: 14) {
                if let day = event.event.day {
                    VStack(spacing: 0) {
                        Text(verbatim: day.formatted(.dateTime.weekday(.abbreviated).locale(locale)))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tint)
                        Text(verbatim: day.formatted(.dateTime.day().locale(locale)))
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                        Text(verbatim: day.formatted(.dateTime.month(.abbreviated).locale(locale)))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: 48)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: event.company?.name ?? "")
                        .font(.headline)
                        .lineLimit(1)
                    Text(verbatim: event.event.title(locale: locale))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if let dividend = event.dividend {
                        Text(verbatim: dividend.formatted(.currency(code: event.instrument?.priceData?.tradeCurrency ?? "DKK").locale(locale)))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                        if let holding = holdings.holding(event.company?.slug) {
                            Text("\((dividend * holding.shares).formatted(.currency(code: holding.currency).precision(.fractionLength(0)).locale(locale))) for your \(holding.shares.formatted(.number.precision(.fractionLength(0...2)).locale(locale))) shares")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
