import SwiftUI

struct RadarCompanyGroup: Identifiable {
    let company: Company
    let events: [RadarEvent]

    var id: String { company.slug ?? company.name }

    private var latest: Date {
        events.filter { !$0.isAhead }.map(\.date).max() ?? .distantPast
    }

    private var soonest: Date {
        events.filter(\.isAhead).map(\.date).min() ?? .distantFuture
    }

    static func groups(_ events: [RadarEvent]) -> [RadarCompanyGroup] {
        var order: [Company] = []
        var buckets: [String: [RadarEvent]] = [:]
        for event in events {
            let id = event.company.slug ?? event.company.name
            if buckets[id] == nil {
                order.append(event.company)
            }
            buckets[id, default: []].append(event)
        }
        return order
            .map { RadarCompanyGroup(company: $0, events: buckets[$0.slug ?? $0.name] ?? []) }
            .sorted { first, second in
                first.latest == second.latest ? first.soonest < second.soonest : first.latest > second.latest
            }
    }
}

enum RadarSince {
    static func label(_ since: Date?, locale: Locale, now: Date = .now) -> String {
        let L = Localizer(locale: locale)
        guard let since else { return L("Last 24 hours") }
        let calendar = Calendar.current
        if calendar.isDate(since, inSameDayAs: now) {
            return L("Since \(L.time(since)) today")
        }
        if calendar.isDateInYesterday(since) {
            return L("Since yesterday")
        }
        if now.timeIntervalSince(since) < RadarInbox.window {
            return L("Since \(since.formatted(.dateTime.weekday(.wide).locale(locale)))")
        }
        return L("Last 7 days")
    }
}

struct RadarInboxSection: View {
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared
    @State private var news = NewsStore.shared
    @State private var inbox = RadarInbox.shared
    @State private var filter: RadarEvent.Group?
    @Environment(MarketDesk.self) private var desk
    @Environment(\.locale) private var locale

    var body: some View {
        let events = RadarEvent.events(watchlist: watchlist, radar: radar, desk: desk, news: news, language: locale.language.languageCode?.identifier ?? "da")
        let shown = events.filter { inbox.isShown($0) }
        let kinds = RadarEvent.Group.allCases.filter { kind in shown.contains { $0.group == kind } }
        let active = filter.flatMap { kinds.contains($0) ? $0 : nil }
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Since last time") {
                RadarLedgerPage()
            }
            if radar.loadedAt == nil && events.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .panel()
            } else {
                RadarSinceLine(events: events)
                if kinds.count > 1 {
                    RadarKindChips(kinds: kinds, selection: active) { filter = $0 }
                }
                ForEach(RadarCompanyGroup.groups(shown.filter { active == nil || $0.group == active })) { group in
                    RadarCompanyCard(group: group, limit: 5)
                }
                RadarInboxFooter(events: events)
            }
        }
    }
}

private struct RadarSinceLine: View {
    let events: [RadarEvent]
    var showsCompanies = true
    @State private var inbox = RadarInbox.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let L = Localizer(locale: locale)
        let fresh = events.filter { inbox.isNew($0) }
        let count = Set(fresh.map(\.key)).count
        let companies = Set(fresh.map(\.company)).count
        let unread = inbox.unreadCount(events)
        let since = RadarSince.label(inbox.since, locale: locale)
        let things = L("\(count) new things")
        let line = if count == 0 {
            L("\(since): nothing new")
        } else if showsCompanies {
            L("\(since): \(things) at \(companies) of your companies")
        } else {
            since + ": " + things
        }
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: line)
                .font(.headline)
            if unread > count {
                Text(verbatim: count > 0 ? L("\(unread) unread in total") : L("\(unread) unread from earlier"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }
}

private struct RadarKindChips: View {
    let kinds: [RadarEvent.Group]
    let selection: RadarEvent.Group?
    let select: (RadarEvent.Group?) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Chip(title: Text("All"), isOn: selection == nil) {
                    pick(nil)
                }
                ForEach(kinds) { kind in
                    Chip(title: kind.title, isOn: selection == kind) {
                        pick(kind)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func pick(_ kind: RadarEvent.Group?) {
        withAnimation(.snappy) {
            select(kind)
        }
    }
}

private struct RadarCompanyCard: View {
    let group: RadarCompanyGroup
    var limit: Int?
    @State private var inbox = RadarInbox.shared

    var body: some View {
        let fresh = group.events.filter { inbox.isNew($0) }.count
        let rows = limit.map { Array(group.events.prefix($0)) } ?? group.events
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink {
                CompanyView(company: group.company)
            } label: {
                HStack(spacing: 10) {
                    CompanyAvatar(company: group.company, size: 32)
                    Text(verbatim: group.company.name)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    if fresh > 0 {
                        Text("\(fresh) new")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.tint.opacity(0.12), in: .capsule)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Divider()
            DividedRows(items: rows) { event in
                RadarEventRow(event: event)
            }
            if rows.count < group.events.count {
                Divider()
                NavigationLink {
                    RadarLedgerPage(company: group.company)
                } label: {
                    Text("Show \(group.events.count - rows.count) more")
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
        .panel()
    }
}

struct RadarEventRow: View {
    let event: RadarEvent
    @State private var inbox = RadarInbox.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let isRead = inbox.isRead(event)
        let isNew = inbox.isNew(event)
        NavigationLink {
            destination
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(tint, in: .circle)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        label
                        Text(verbatim: when)
                        if case .media(let headline) = event.kind, headline.isSample {
                            DemoBadge()
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    Text(verbatim: title)
                        .font(.subheadline.weight(isRead ? .regular : .semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if case .media(let headline) = event.kind, headline.outlets.count > 1 {
                        Coverage(item: .external(headline))
                    }
                }
                Spacer(minLength: 0)
                if !isRead {
                    Circle()
                        .strokeBorder(.tint, lineWidth: 1.5)
                        .background(Circle().fill(isNew ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear)))
                        .frame(width: 9, height: 9)
                        .padding(.top, 4)
                        .accessibilityLabel(isNew ? Text("New") : Text("Unread"))
                }
            }
            .opacity(isRead ? 0.5 : isNew ? 1 : 0.72)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture().onEnded {
            inbox.markRead(event.keys)
        })
        .contextMenu {
            if event.date >= inbox.baseline {
                let action: LocalizedStringKey = isRead ? "Mark as unread" : "Mark as read"
                Button(action, systemImage: isRead ? "circle.fill" : "checkmark.circle") {
                    if isRead {
                        inbox.markUnread(event.keys)
                    } else {
                        inbox.markRead(event.keys)
                    }
                }
            }
        }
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
        case .research(let report):
            ReportDetailView(report: report)
        case .webcast(let webcast):
            PresentationDetailView(presentation: webcast)
        case .insider(let trade):
            InsiderTradePage(company: event.company, trade: trade)
        case .short(let stock, let position):
            ShortDetailView(stock: stock, holder: position.positionHolder)
        case .upcoming:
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
        case .research:
            Text("Analysis")
        case .webcast(let webcast):
            webcast.isLive == true ? Text("Live now") : Text("Webcast")
        case .insider:
            Text("Insider trade")
        case .short:
            Text("Short position")
        case .upcoming(let upcoming):
            Text(upcoming.event.kind)
        }
    }

    private var when: String {
        let L = Localizer(locale: locale)
        let calendar = Calendar.current
        let day: String? = if calendar.isDateInToday(event.date) {
            event.hasTime ? nil : L("today")
        } else if calendar.isDateInYesterday(event.date) {
            L("yesterday")
        } else if calendar.isDateInTomorrow(event.date) {
            L("tomorrow")
        } else {
            event.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(locale))
        }
        return [day, event.hasTime ? L.time(event.date) : nil].compactMap { $0 }.joined(separator: " ")
    }

    private var title: String {
        let L = Localizer(locale: locale)
        switch event.kind {
        case .announcement(let announcement):
            return announcement.report.title
        case .media(let headline):
            return headline.title
        case .hca(let post):
            return post.title
        case .research(let report):
            return report.title
        case .webcast(let webcast):
            return webcast.title
        case .insider(let trade):
            let who = [trade.role.map { L.resource($0) }, trade.insider?.capitalized(with: locale)].compactMap { $0 }.joined(separator: " ")
            return L("\(who): \(L.resource(trade.kind)), \(L.number(trade.volume ?? 0)) shares")
        case .short(_, let position):
            return L("\(position.positionHolder) holds \(L.percent(position.netShortPercent, digits: 2)) short")
        case .upcoming(let upcoming):
            return upcoming.event.title(locale: locale)
        }
    }

    private var symbol: String {
        switch event.kind {
        case .announcement(let announcement): announcement.kind?.symbol ?? "megaphone.fill"
        case .media: "newspaper.fill"
        case .hca: "text.bubble.fill"
        case .research: "doc.text.fill"
        case .webcast: "play.fill"
        case .insider(let trade): trade.isBuy ? "arrow.up" : trade.isSell ? "arrow.down" : "person.fill"
        case .short: "chart.line.downtrend.xyaxis"
        case .upcoming: "calendar"
        }
    }

    private var tint: Color {
        switch event.kind {
        case .announcement, .hca, .research, .webcast: .accentColor
        case .media: .orange
        case .insider(let trade): trade.isBuy ? .green : trade.isSell ? .red : .gray
        case .short: .purple
        case .upcoming: .indigo
        }
    }
}

struct RadarInboxFooter: View {
    let events: [RadarEvent]
    @State private var inbox = RadarInbox.shared
    @State private var radar = RadarStore.shared
    @State private var news = NewsStore.shared
    @Environment(\.locale) private var locale

    private var newsTime: Date? {
        news.loadedAt.filter { $0.key.hasPrefix(NewsCountry.denmark.rawValue + "\n") }.values.max()
    }

    private var hcaTime: Date? {
        [radar.contentAt, newsTime].compactMap { $0 }.min()
    }

    var body: some View {
        let L = Localizer(locale: locale)
        let unread = inbox.unreadCount(events)
        let title: LocalizedStringKey = unread == 0 ? "No new filings seen" : "No more new filings seen"
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: unread == 0 ? "checkmark.circle.fill" : "tray.fill")
                .font(.subheadline.weight(.semibold))
            if radar.detailsAt != nil || newsTime != nil {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Sources and last update")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 4) {
                        ForEach(RadarEvent.Group.allCases) { kind in
                            GridRow {
                                kind.title
                                Text(verbatim: origin(kind, L))
                                    .foregroundStyle(.secondary)
                                Text(verbatim: time(kind).map { stamp($0, L) } ?? "")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                    .gridColumnAlignment(.trailing)
                            }
                        }
                    }
                    .font(.caption)
                }
            }
            Divider()
            HStack(spacing: 12) {
                if unread > 0 {
                    Button("Mark all as read") {
                        withAnimation(.snappy) {
                            inbox.markAllRead(events)
                        }
                    }
                }
                Spacer(minLength: 0)
                NavigationLink {
                    BriefingPage()
                } label: {
                    HStack(spacing: 4) {
                        Text(BriefingVariant.current().title)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                }
            }
            .font(.subheadline.weight(.semibold))
        }
        .panel()
    }

    private func origin(_ kind: RadarEvent.Group, _ L: Localizer) -> String {
        switch kind {
        case .announcements, .insiders, .upcoming: "Inderes"
        case .shorts: radar.details.values.contains { ($0.defaultInstrument?.shortPositionJurisdiction ?? "DENMARK") != "DENMARK" } ? L("Regulators via Inderes") : L("Danish FSA via Inderes")
        case .media: L("Your news sources")
        case .hca: "HC Andersen Capital"
        }
    }

    private func time(_ kind: RadarEvent.Group) -> Date? {
        switch kind {
        case .announcements, .insiders, .shorts: radar.detailsAt
        case .upcoming: radar.eventsAt
        case .media: newsTime
        case .hca: hcaTime
        }
    }

    private func stamp(_ date: Date, _ L: Localizer) -> String {
        Calendar.current.isDateInToday(date) ? L.time(date) : L.shortDate(date) + " " + L.time(date)
    }
}

struct RadarLedgerPage: View {
    var company: Company?
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared
    @State private var news = NewsStore.shared
    @State private var desk = MarketDesk.shared
    @State private var inbox = RadarInbox.shared
    @State private var filter: RadarEvent.Group?
    @Environment(\.locale) private var locale

    var body: some View {
        let all = RadarEvent.events(watchlist: watchlist, radar: radar, desk: desk, news: news, language: locale.language.languageCode?.identifier ?? "da")
        let events = all.filter { company == nil || $0.company.slug == company?.slug }
        let kinds = RadarEvent.Group.allCases.filter { kind in events.contains { $0.group == kind } }
        let active = filter.flatMap { kinds.contains($0) ? $0 : nil }
        let groups = RadarCompanyGroup.groups(events.filter { active == nil || $0.group == active })
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                RadarSinceLine(events: events, showsCompanies: company == nil)
                if kinds.count > 1 {
                    RadarKindChips(kinds: kinds, selection: active) { filter = $0 }
                }
                if groups.isEmpty {
                    Text("Nothing new about your companies in the last week.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .panel()
                }
                ForEach(groups) { group in
                    RadarCompanyCard(group: group)
                }
                RadarInboxFooter(events: events)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(company.map { Text(verbatim: $0.name) } ?? Text("Since last time"))
        .toolbar {
            if inbox.unreadCount(events) > 0 {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Mark all as read", systemImage: "checkmark.circle") {
                        inbox.markAllRead(events)
                    }
                }
            }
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
                if let day = event.event.day, let company = event.company?.company {
                    UnreadDot(key: RadarEvent.upcomingKey(event.id), date: day, companies: [company])
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture().onEnded {
            RadarInbox.shared.markRead([RadarEvent.upcomingKey(event.id)])
        })
    }
}
