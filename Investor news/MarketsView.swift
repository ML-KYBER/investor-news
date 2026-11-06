import SwiftUI

struct MarketsView: View {
    @State private var search = GlobalSearch()
    @State private var desk = MarketDesk()
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase

    private var language: String {
        locale.language.languageCode?.identifier ?? "da"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 36) {
                    LiveTVSection()
                    IndexStrip(indexes: desk.indexes)
                    MoversSection(stocks: desk.stocks)
                    SectorsSection(stocks: desk.stocks)
                    AnnouncementsSection(announcements: desk.announcements)
                    TodayEventsSection(events: desk.events, hasLoaded: desk.hasLoaded)
                    QuotesSection(quotes: desk.quotes)
                    MacroSection(events: desk.macro)
                    MarketNewsSection(headlines: desk.news)
                    ToolsSection()
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(Color(.canvas))
            .overlay {
                if !desk.hasLoaded && desk.indexes.isEmpty && desk.stocks.isEmpty {
                    ProgressView()
                }
            }
            .refreshable {
                await desk.load(language: language)
            }
            .searchResults(search)
            .pageTitle(Text("Markets"))
            .expandingSearch(text: $search.query, prompt: "Search companies and content")
            .task(id: search.query) {
                await search.update()
            }
            .task {
                if !desk.hasLoaded {
                    await desk.load(language: language)
                }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    if scenePhase == .active {
                        await desk.refreshLive(language: language)
                    }
                }
            }
        }
        .environment(desk)
    }
}

private struct LiveTVSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Live TV")
            LiveTVShelf()
        }
    }
}

private struct IndexStrip: View {
    let indexes: [MarketIndex]

    var body: some View {
        let strip = ["OMXC25", "OMXCPI", "OMXS30", "OMXH25", "OMXO20PI"].compactMap { symbol in indexes.first { $0.symbol == symbol } }
        if let copenhagen = strip.first {
            VStack(alignment: .leading, spacing: 14) {
                ExchangeStatusView(index: copenhagen)
                Shelf(fraction: 2) {
                    ForEach(strip) { index in
                        NavigationLink {
                            IndexesView()
                        } label: {
                            IndexCard(index: index)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct IndexCard: View {
    let index: MarketIndex
    var showsReturns = false
    @Environment(\.locale) private var locale

    var body: some View {
        let change = index.priceData?.diff1dprc ?? 0
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: index.shortName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let price = index.priceData?.livePrice {
                Text(price.formatted(.number.precision(.fractionLength(2)).locale(locale)))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            if index.priceData?.diff1dprc != nil {
                PercentChange(percent: change)
                    .font(.footnote)
            }
            Sparkline(points: index.session, isUp: change >= 0)
                .frame(height: 38)
                .padding(.top, 6)
            if showsReturns, let returns = index.returns {
                HStack(alignment: .top, spacing: 4) {
                    ReturnFigure(label: Text("1W"), value: returns.week)
                    ReturnFigure(label: Text("1M"), value: returns.month)
                    ReturnFigure(label: Text("YTD"), value: returns.ytd)
                }
                .padding(.top, 8)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
        .contentShape(.rect)
    }
}

private struct ExchangeState {
    let isOpen: Bool
    let opens: Date?
    let closes: Date?

    init(index: MarketIndex, now: Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        func time(_ string: String?, on day: Date) -> Date? {
            let parts = (string ?? "").split(separator: ":").compactMap { Int($0) }
            guard parts.count >= 2 else { return nil }
            return calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: day)
        }
        let open = time(index.marketOpen, on: now)
        let close = time(index.marketClose, on: now)
        let updated = index.priceData?.updatedAt ?? .distantPast
        if !calendar.isDateInWeekend(now), let open, let close, now >= open, now < close,
           now.timeIntervalSince(updated) < 30 * 60 || now.timeIntervalSince(open) < 15 * 60 {
            isOpen = true
            opens = nil
            closes = close
            return
        }
        isOpen = false
        closes = nil
        var day = now
        var next: Date?
        for _ in 0..<8 {
            if !calendar.isDateInWeekend(day), let candidate = time(index.marketOpen, on: day), candidate > now {
                next = candidate
                break
            }
            day = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day)) ?? day
        }
        opens = next
    }
}

private struct ExchangeStatusView: View {
    let index: MarketIndex
    @Environment(\.locale) private var locale

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let state = ExchangeState(index: index, now: context.date)
            HStack(spacing: 8) {
                Circle()
                    .fill(state.isOpen ? Color.green : Color.secondary.opacity(0.5))
                    .frame(width: 8, height: 8)
                Text(state.isOpen ? "The exchange is open" : "The exchange is closed")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                detail(state, now: context.date)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
    }

    @ViewBuilder
    private func detail(_ state: ExchangeState, now: Date) -> some View {
        if let closes = state.closes {
            Text("Closes at \(clock(closes))")
        } else if let opens = state.opens {
            if Calendar.current.isDate(opens, inSameDayAs: now) {
                Text("Opens at \(clock(opens))")
            } else if Calendar.current.isDateInTomorrow(opens) {
                Text("Opens tomorrow at \(clock(opens))")
            } else {
                Text("Opens \(opens.formatted(.dateTime.weekday(.wide).locale(locale))) at \(clock(opens))")
            }
        }
    }

    private func clock(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute().locale(locale))
    }
}

private struct MoversSection: View {
    let stocks: [DanishStock]
    @State private var ranking = StockRanking.gainers
    @State private var segment = StockSegment.all

    var body: some View {
        if !stocks.isEmpty {
            let list = Array(ranking.sorted(segment.filter(stocks)).prefix(5))
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Today's movers") {
                    MoversView(ranking: ranking, segment: segment)
                }
                Picker("Movers", selection: $ranking) {
                    ForEach(StockRanking.movers) { entry in
                        Text(entry.title)
                            .tag(entry)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
                SegmentChips(segment: $segment)
                if !list.isEmpty {
                    DividedRows(items: list) { stock in
                        StockRow(stock: stock, value: ranking.value)
                    }
                    .panel()
                }
            }
        }
    }
}

private struct SectorsSection: View {
    let stocks: [DanishStock]

    var body: some View {
        let sectors = SectorSummary.make(from: stocks)
        if !sectors.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Sectors today")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(sectors) { sector in
                        NavigationLink {
                            SectorView(sector: sector.name)
                        } label: {
                            SectorTile(sector: sector)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

private struct AnnouncementsSection: View {
    let announcements: [Announcement]

    var body: some View {
        if !announcements.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Company announcements") {
                    AnnouncementsView()
                }
                DividedRows(items: Array(announcements.prefix(5))) { announcement in
                    AnnouncementRow(announcement: announcement)
                }
                .panel()
            }
        }
    }
}

private struct TodayEventsSection: View {
    let events: [MarketEvent]
    let hasLoaded: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let listed = events.filter { $0.company != nil }
        if hasLoaded || !listed.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "On the exchange today") {
                    MarketCalendarView(dividends: false)
                }
                Group {
                    if listed.isEmpty {
                        Text("No company events today")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        DividedRows(items: Array(listed.prefix(5))) { event in
                            if let company = event.company {
                                CompanyRow(summary: company) {
                                    Text(event.event.title(locale: locale))
                                }
                            }
                        }
                    }
                }
                .panel()
            }
        }
    }
}

private struct QuotesSection: View {
    let quotes: [MarketQuote]

    var body: some View {
        let picks = ["USDDKK", "EURUSD", "DKPOLICY", "US10Y", "BRENT", "BTC"].compactMap { id in quotes.first { $0.id == id } }
        if !picks.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "FX, rates and commodities") {
                    RatesView()
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(picks) { quote in
                        QuoteTile(quote: quote)
                    }
                }
            }
        }
    }
}

private struct QuoteTile: View {
    let quote: MarketQuote

    var body: some View {
        NavigationLink {
            RatesView()
        } label: {
            QuoteCard(quote: quote)
        }
        .buttonStyle(.plain)
    }
}

private struct ReturnFigure: View {
    let label: Text
    let value: Double?
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            label
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            if let value {
                Text((value / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(1)).locale(locale)))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(value >= 0 ? .green : .red)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MacroSection: View {
    let events: [MacroEvent]

    var body: some View {
        let upcoming = Array(events.filter(\.isKey).prefix(4))
        if !upcoming.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Macro calendar") {
                    MacroCalendarView()
                }
                DividedRows(items: upcoming) { event in
                    MacroRow(event: event)
                }
                .panel()
            }
        }
    }
}

private struct MarketNewsSection: View {
    let headlines: [Headline]
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""
    @Environment(\.selectTab) private var selectTab

    private static let topics: Set<NewsTopic> = [.economy, .business, .announcements, .banking, .shipping, .energy, .health, .realEstate, .tech, .crypto]

    var body: some View {
        let items = NewsItem.visible(headlines.map(NewsItem.external), hiddenSources: hiddenSources, hiddenTopics: "")
            .filter { Self.topics.contains($0.topic) }
        let top = NewsItem.topStories(items, count: 3)
        if !top.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Market news")
                        .font(.title3.weight(.bold))
                    Spacer()
                    Button {
                        selectTab(.news)
                    } label: {
                        Text("Show all")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(.horizontal, 4)
                DividedRows(items: top) { item in
                    NewsRow(item: item)
                }
                .panel()
            }
        }
    }
}

private struct ToolsSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Tools")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ToolTile(title: "Markets", symbol: "chart.bar.fill") {
                    IndexesView()
                }
                ToolTile(title: "Screener", symbol: "line.3.horizontal.decrease.circle.fill") {
                    ScreenerView()
                }
                ToolTile(title: "Company announcements", symbol: "megaphone.fill") {
                    AnnouncementsView()
                }
                ToolTile(title: "Short positions", symbol: "chart.line.downtrend.xyaxis") {
                    ShortsView()
                }
                ToolTile(title: "Stock calendar", symbol: "calendar") {
                    MarketCalendarView(dividends: false)
                }
                ToolTile(title: "Dividend calendar", symbol: "banknote.fill") {
                    MarketCalendarView(dividends: true)
                }
                ToolTile(title: "FX and rates", symbol: "dollarsign.arrow.circlepath") {
                    RatesView()
                }
                ToolTile(title: "Macro calendar", symbol: "globe.europe.africa.fill") {
                    MacroCalendarView()
                }
                ToolTile(title: "Listings", symbol: "storefront.fill") {
                    ListingsView()
                }
                ToolTile(title: "General meetings", symbol: "person.3.fill") {
                    GeneralMeetingsView()
                }
            }
        }
    }
}

private struct ToolTile<Destination: View>: View {
    let title: LocalizedStringKey
    let symbol: String
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 42, height: 42)
                    .background(.tint.opacity(0.12), in: .rect(cornerRadius: 12))
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct PercentChange: View {
    let percent: Double
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: percent >= 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                .font(.caption2)
            Text((percent / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale)))
        }
        .fontWeight(.semibold)
        .monospacedDigit()
        .foregroundStyle(percent >= 0 ? .green : .red)
    }
}
