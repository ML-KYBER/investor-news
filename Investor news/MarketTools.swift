import SwiftUI

struct IndexesView: View {
    @State private var indexes: [MarketIndex] = []
    @State private var error: (any Error)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                section(Text("Denmark"), items: indexes.filter(\.isDanish))
                section(Text("Nordics"), items: indexes.filter { !$0.isDanish })
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if indexes.isEmpty {
                if let error {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error.localizedDescription))
                } else {
                    ProgressView()
                }
            }
        }
        .pageTitle(Text("Markets"))
        .refreshable {
            await load()
        }
        .task {
            if indexes.isEmpty {
                await load()
            }
        }
    }

    @ViewBuilder
    private func section(_ title: Text, items: [MarketIndex]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                GroupHeading(title: title)
                LazyVGrid(columns: Browse.columns, spacing: 12) {
                    ForEach(items) { index in
                        NavigationLink {
                            IndexOverview(index: index)
                        } label: {
                            IndexCard(index: index, showsReturns: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func load() async {
        do {
            indexes = try await InderesAPI.marketIndexes()
            error = nil
        } catch {
            self.error = error
        }
    }
}

enum EventGroup: CaseIterable {
    case reports, dividends, meetings, other

    init(type: String?) {
        switch type {
        case "ANNUAL_REPORT", "INTERIM_REPORT": self = .reports
        case "GENERAL_MEETING", "EXTRAORDINARY_GENERAL_MEETING": self = .meetings
        case let type? where type.hasSuffix("DIVIDEND"): self = .dividends
        default: self = .other
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .reports: "Reports"
        case .dividends: "Dividends"
        case .meetings: "General meetings"
        case .other: "Other events"
        }
    }

    var symbol: String {
        switch self {
        case .reports: "doc.text.fill"
        case .dividends: "banknote.fill"
        case .meetings: "person.3.fill"
        case .other: "calendar"
        }
    }

    var color: Color {
        switch self {
        case .reports: .accentColor
        case .dividends: .green
        case .meetings: .orange
        case .other: .purple
        }
    }
}

struct EventTag: View {
    let title: Text
    let color: Color

    init(title: Text, color: Color) {
        self.title = title
        self.color = color
    }

    init(event: CalendarEvent) {
        title = Text(event.kind)
        color = EventGroup(type: event.type).color
    }

    var body: some View {
        title
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: .capsule)
    }
}

struct CompanyLine<Detail: View, Trailing: View>: View {
    let summary: CompanySummary
    @ViewBuilder let detail: () -> Detail
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        NavigationLink {
            CompanyView(company: summary.company)
        } label: {
            HStack(spacing: 12) {
                CompanyAvatar(company: summary.company, size: 40)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Text(verbatim: summary.name)
                            .font(.headline)
                            .lineLimit(1)
                        if summary.isClient {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.caption)
                                .foregroundStyle(.tint)
                                .accessibilityLabel(Text("HCA client"))
                        }
                    }
                    detail()
                }
                Spacer(minLength: 8)
                trailing()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(summary.slug == nil)
    }
}

struct CalendarEventRow: View {
    let event: MarketEvent

    var body: some View {
        if let company = event.company {
            CompanyLine(summary: company) {
                HStack(spacing: 6) {
                    EventTag(event: event.event)
                    if let period = event.event.periodLabel {
                        Text(verbatim: period)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            } trailing: {
                EmptyView()
            }
        }
    }
}

struct DividendRow: View {
    let event: MarketEvent
    @Environment(\.locale) private var locale

    var body: some View {
        if let company = event.company {
            CompanyLine(summary: company) {
                if let payment = event.paymentDate.flatMap({ CalendarEvent.day(from: $0) }) {
                    Text("Paid \(payment.formatted(.dateTime.day().month(.abbreviated).locale(locale)))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } trailing: {
                VStack(alignment: .trailing, spacing: 2) {
                    if let amount = event.dividend {
                        Text(amount.formatted(.currency(code: event.instrument?.priceData?.tradeCurrency ?? "DKK").locale(locale)))
                            .font(.headline)
                            .monospacedDigit()
                    }
                    if let yield {
                        Text(MarketFormat.percent(yield, locale: locale, digits: 1))
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.green)
                    }
                }
            }
        }
    }

    private var yield: Double? {
        guard let amount = event.dividend, let price = event.instrument?.priceData?.lastPrice, price > 0 else { return nil }
        return amount / price * 100
    }
}

struct MarketCalendarView: View {
    let dividends: Bool
    @State private var feed: Feed<MarketEvent>

    init(dividends: Bool) {
        self.dividends = dividends
        _feed = State(initialValue: Feed { cursor in try await InderesAPI.calendar(dividends: dividends, after: cursor) })
    }

    var body: some View {
        AgendaFeedPage(feed: feed, day: { $0.event.day }) { event in
            if dividends {
                DividendRow(event: event)
            } else {
                CalendarEventRow(event: event)
            }
        }
        .pageTitle(Text(dividends ? LocalizedStringKey("Dividend calendar") : LocalizedStringKey("Stock calendar")))
    }
}

struct DayCalendarPage: View {
    let events: [MarketEvent]

    var body: some View {
        let groups = EventGroup.allCases.compactMap { group -> (group: EventGroup, items: [MarketEvent])? in
            let items = events.filter { EventGroup(type: $0.type) == group }
            return items.isEmpty ? nil : (group: group, items: items)
        }
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    if let day = events.first?.event.day {
                        AgendaDay(day: day) {
                            LazyVGrid(columns: Browse.columns, spacing: 12) {
                                ForEach(groups, id: \.group) { entry in
                                    Button {
                                        withAnimation(.snappy) {
                                            proxy.scrollTo(entry.group, anchor: .top)
                                        }
                                    } label: {
                                        EventCountTile(group: entry.group, count: entry.items.count)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    ForEach(groups, id: \.group) { entry in
                        VStack(alignment: .leading, spacing: 14) {
                            GroupHeading(title: Text(entry.group.title))
                            DividedRows(items: entry.items) { event in
                                if entry.group == .dividends {
                                    DividendRow(event: event)
                                } else {
                                    CalendarEventRow(event: event)
                                }
                            }
                            .panel()
                        }
                        .id(entry.group)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(Color(.canvas))
        }
        .pageTitle(Text("Stock calendar"))
    }
}

private struct EventCountTile: View {
    let group: EventGroup
    let count: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: group.symbol)
                .font(.headline)
                .foregroundStyle(group.color)
                .frame(width: 40, height: 40)
                .background(group.color.opacity(0.14), in: .circle)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "\(count)")
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
                Text(group.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
        .contentShape(.rect)
    }
}

struct GeneralMeetingsView: View {
    @State private var feed = Feed { cursor in try await InderesAPI.generalMeetings(after: cursor) }

    var body: some View {
        AgendaFeedPage(feed: feed, day: { $0.agmDate.map { Calendar.current.startOfDay(for: $0) } }) { meeting in
            MeetingRow(meeting: meeting)
        }
        .pageTitle(Text("General meetings"))
    }
}

private struct MeetingRow: View {
    let meeting: GeneralMeeting
    @Environment(\.locale) private var locale

    var body: some View {
        if let company = meeting.company {
            HStack(alignment: .center, spacing: 8) {
                CompanyLine(summary: company) {
                    VStack(alignment: .leading, spacing: 6) {
                        EventTag(
                            title: meeting.isExtra == true ? Text("Extraordinary general meeting") : Text("Annual general meeting"),
                            color: EventGroup.meetings.color
                        )
                        HStack(spacing: 12) {
                            if let date = meeting.agmDate, !Calendar(identifier: .gregorian).dateComponents(in: .gmt, from: date).isMidnight {
                                Label {
                                    Text(verbatim: date.formatted(.dateTime.hour().minute().locale(locale)))
                                } icon: {
                                    Image(systemName: "clock")
                                }
                            }
                            if let place = meeting.locationCity ?? meeting.locationVenue {
                                Label {
                                    Text(verbatim: place)
                                } icon: {
                                    Image(systemName: "mappin.and.ellipse")
                                }
                                .lineLimit(1)
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                } trailing: {
                    EmptyView()
                }
                if let link = meeting.invitationLink.flatMap(URL.init(string:)) {
                    Link(destination: link) {
                        Image(systemName: "doc.text")
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Invitation")
                }
            }
        }
    }
}

private extension DateComponents {
    var isMidnight: Bool {
        hour == 0 && minute == 0
    }
}

struct ListingsView: View {
    @State private var listings: (upcoming: [StockListing], latest: [StockListing])?
    @State private var error: (any Error)?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 32) {
                if let listings {
                    VStack(alignment: .leading, spacing: 14) {
                        GroupHeading(title: Text("Upcoming listings"))
                        if listings.upcoming.isEmpty {
                            Text("No upcoming listings")
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        }
                        ForEach(listings.upcoming) { listing in
                            ListingCard(listing: listing)
                        }
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        GroupHeading(title: Text("Recent listings"))
                        let recent = listings.latest.filter { $0.company != nil }
                        if recent.isEmpty {
                            Text("No recent listings")
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        } else {
                            DividedRows(items: recent) { listing in
                                RecentListingRow(listing: listing)
                            }
                            .panel()
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if listings == nil {
                if let error {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error.localizedDescription))
                } else {
                    ProgressView()
                }
            }
        }
        .pageTitle(Text("Listings"))
        .task {
            guard listings == nil else { return }
            do {
                listings = try await InderesAPI.stockListings()
            } catch {
                self.error = error
            }
        }
    }
}

private extension StockListing {
    var firstDay: Date? {
        tradingStartDate.flatMap { CalendarEvent.day(from: $0) }
    }

    var marketName: String? {
        market ?? company?.defaultInstrument?.marketplace?.name
    }
}

private struct ListingCard: View {
    let listing: StockListing
    @Environment(\.locale) private var locale

    var body: some View {
        if let company = listing.company {
            NavigationLink {
                CompanyView(company: company.company)
            } label: {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        CompanyAvatar(company: company.company, size: 52)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(verbatim: company.name)
                                .font(.title3.weight(.bold))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            if let market = listing.marketName {
                                EventTag(title: Text(verbatim: market), color: .accentColor)
                            }
                        }
                        Spacer(minLength: 8)
                        if let day = listing.firstDay {
                            DateTile(date: day, showsMonth: true)
                        }
                    }
                    HStack(alignment: .top, spacing: 12) {
                        if let day = listing.firstDay {
                            figure(Text("First trading day"), value: day.formatted(.dateTime.day().month(.wide).year().locale(locale)))
                        }
                        if let price = listing.subscriptionPrice {
                            figure(Text("Subscription price"), value: price.formatted(.currency(code: listing.subscriptionPriceCurrency ?? "DKK").locale(locale)))
                        }
                    }
                }
                .panel()
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(company.slug == nil)
        }
    }

    private func figure(_ label: Text, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            label
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(verbatim: value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct RecentListingRow: View {
    let listing: StockListing
    @Environment(\.locale) private var locale

    var body: some View {
        if let company = listing.company {
            CompanyLine(summary: company) {
                HStack(spacing: 6) {
                    if let day = listing.firstDay {
                        Text("Listed \(day.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            } trailing: {
                if let quote = company.defaultInstrument?.priceData {
                    VStack(alignment: .trailing, spacing: 2) {
                        if let price = quote.lastPrice {
                            Text(price.formatted(.currency(code: quote.tradeCurrency ?? "DKK").locale(locale)))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                        }
                        if let change = quote.diff1dPercentage {
                            PercentChange(percent: change)
                                .font(.caption)
                        }
                    }
                }
            }
        }
    }
}
