import SwiftUI

struct IndexesView: View {
    @Environment(\.locale) private var locale
    @State private var indexes: [MarketIndex] = []
    @State private var error: (any Error)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !indexes.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(indexes.enumerated()), id: \.element.id) { position, index in
                            if position > 0 {
                                Divider()
                            }
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(index.name)
                                        .font(.headline)
                                    if let ytd = index.returns?.ytd {
                                        Text("Year to date \((ytd / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(1)).locale(locale)))")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 8)
                                Sparkline(points: index.session, isUp: (index.priceData?.diff1dprc ?? 0) >= 0)
                                    .frame(width: 72, height: 30)
                                VStack(alignment: .trailing, spacing: 2) {
                                    if let price = index.priceData?.livePrice {
                                        Text(price.formatted(.number.precision(.fractionLength(2)).locale(locale)))
                                            .font(.headline)
                                            .monospacedDigit()
                                    }
                                    if let change = index.priceData?.diff1dprc {
                                        PercentChange(percent: change)
                                            .font(.subheadline)
                                    }
                                }
                            }
                        }
                    }
                    .panel()
                }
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

    private func load() async {
        do {
            indexes = try await InderesAPI.marketIndexes()
            error = nil
        } catch {
            self.error = error
        }
    }
}

struct MarketCalendarView: View {
    let dividends: Bool
    @Environment(\.locale) private var locale
    @State private var feed: Feed<MarketEvent>

    init(dividends: Bool) {
        self.dividends = dividends
        _feed = State(initialValue: Feed { cursor in try await InderesAPI.calendar(dividends: dividends, after: cursor) })
    }

    var body: some View {
        DayGroupedList(feed: feed, day: { $0.event.day }) {
            EmptyView()
        } row: { event in
            if let company = event.company {
                CompanyRow(summary: company) {
                    Text(detail(for: event))
                }
            }
        }
        .pageTitle(Text(dividends ? LocalizedStringKey("Dividend calendar") : LocalizedStringKey("Stock calendar")))
    }

    private func detail(for event: MarketEvent) -> String {
        guard dividends else { return event.event.title(locale: locale) }
        var parts: [String] = []
        if let amount = event.dividend {
            parts.append(amount.formatted(.currency(code: event.instrument?.priceData?.tradeCurrency ?? "DKK").locale(locale)))
        }
        if let payment = event.paymentDate.flatMap({ CalendarEvent.day(from: $0) }) {
            parts.append(String(localized: LocalizedStringResource("Paid \(payment.formatted(.dateTime.day().month(.abbreviated).locale(locale)))", locale: locale)))
        }
        return parts.joined(separator: " · ")
    }
}

struct GeneralMeetingsView: View {
    @Environment(\.locale) private var locale
    @State private var feed = Feed { cursor in try await InderesAPI.generalMeetings(after: cursor) }

    var body: some View {
        DayGroupedList(feed: feed, day: { $0.agmDate.map { Calendar.current.startOfDay(for: $0) } }) {
            EmptyView()
        } row: { meeting in
            if let company = meeting.company {
                HStack(alignment: .center, spacing: 8) {
                    CompanyRow(summary: company) {
                        Text(detail(for: meeting))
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
        .pageTitle(Text("General meetings"))
    }

    private func detail(for meeting: GeneralMeeting) -> String {
        var kind = meeting.isExtra == true ? LocalizedStringResource("Extraordinary general meeting") : LocalizedStringResource("Annual general meeting")
        kind.locale = locale
        var parts = [String(localized: kind)]
        if let date = meeting.agmDate, !Calendar(identifier: .gregorian).dateComponents(in: .gmt, from: date).isMidnight {
            parts.append(date.formatted(.dateTime.hour().minute().locale(locale)))
        }
        if let place = meeting.locationCity ?? meeting.locationVenue {
            parts.append(place)
        }
        return parts.joined(separator: " · ")
    }
}

private extension DateComponents {
    var isMidnight: Bool {
        hour == 0 && minute == 0
    }
}

struct ListingsView: View {
    @Environment(\.locale) private var locale
    @State private var listings: (upcoming: [StockListing], latest: [StockListing])?
    @State private var error: (any Error)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let listings {
                    section(title: "Upcoming listings", items: listings.upcoming, empty: "No upcoming listings")
                    section(title: "Recent listings", items: listings.latest, empty: "No recent listings")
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

    private func section(title: LocalizedStringKey, items: [StockListing], empty: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.title3.weight(.bold))
            if items.isEmpty {
                Text(empty)
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(items.enumerated()), id: \.element.id) { index, listing in
                if index > 0 {
                    Divider()
                }
                if let company = listing.company {
                    CompanyRow(summary: company) {
                        Text(detail(for: listing))
                    }
                }
            }
        }
        .panel()
    }

    private func detail(for listing: StockListing) -> String {
        var parts: [String] = []
        if let day = listing.tradingStartDate.flatMap({ CalendarEvent.day(from: $0) }) {
            parts.append(day.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))
        }
        if let market = listing.market ?? listing.company?.defaultInstrument?.marketplace?.name {
            parts.append(market)
        }
        if let price = listing.subscriptionPrice {
            parts.append(price.formatted(.currency(code: listing.subscriptionPriceCurrency ?? "DKK").locale(locale)))
        }
        return parts.joined(separator: " · ")
    }
}

private struct DayGroupedList<Item: Identifiable, Header: View, Row: View>: View {
    let feed: Feed<Item>
    let day: (Item) -> Date?
    @ViewBuilder let header: () -> Header
    @ViewBuilder let row: (Item) -> Row
    @Environment(\.locale) private var locale

    private var groups: [(day: Date, items: [Item])] {
        let grouped = Dictionary(grouping: feed.items) { day($0) ?? .distantFuture }
        return grouped.keys.sorted().map { ($0, grouped[$0] ?? []) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                header()
                ForEach(groups, id: \.day) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(title(for: group.day))
                            .font(.footnote.weight(.semibold))
                            .textCase(.uppercase)
                            .foregroundStyle(.secondary)
                            .padding(.leading, 4)
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                                if index > 0 {
                                    Divider()
                                }
                                row(item)
                            }
                        }
                        .panel()
                    }
                }
                if feed.canLoadMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .task(id: feed.items.count) {
                            await feed.loadMore()
                        }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if feed.items.isEmpty && !feed.canLoadMore {
                if let error = feed.error {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error.localizedDescription))
                } else if feed.hasLoaded {
                    ContentUnavailableView("Nothing scheduled", systemImage: "calendar")
                } else {
                    ProgressView()
                }
            }
        }
        .refreshable {
            await feed.reload()
        }
        .task {
            if !feed.hasLoaded {
                await feed.reload()
            }
        }
    }

    private func title(for day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) {
            return String(localized: LocalizedStringResource("Today", locale: locale))
        }
        if calendar.isDateInTomorrow(day) {
            return String(localized: LocalizedStringResource("Tomorrow", locale: locale))
        }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
    }
}
