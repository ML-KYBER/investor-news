import SwiftUI

struct MarketsView: View {
    @State private var desk = MarketDesk.shared
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase

    private var language: String {
        locale.language.languageCode?.identifier ?? "da"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 36) {
                    MarketPulse()
                    CompanyBoard()
                    MoversSection(stocks: desk.stocks)
                    AnnouncementsSection(announcements: desk.announcements)
                    LiveTVSection()
                    MediaBarometerSection()
                    ExchangeDay()
                    SectorsSection(stocks: desk.stocks)
                    CapitalMarketsSection()
                    QuotesSection(quotes: desk.quotes)
                    ToolsSection()
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(Color(.canvas))
            .navigationDestination(for: MarketRoute.self) { route in
                route.destination
            }
            .overlay {
                if !desk.hasLoaded && desk.indexes.isEmpty && desk.stocks.isEmpty {
                    ProgressView()
                }
            }
            .refreshable {
                await desk.load(language: language)
            }
            .pageTitle(Text("The market"))
            .searchPage {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: MarketRoute.tools) {
                        Image(systemName: "wrench.and.screwdriver")
                    }
                    .accessibilityLabel("Tools")
                }
            }
        }
        .environment(desk)
        .task(id: scenePhase != .background) {
            guard scenePhase != .background else { return }
            if desk.hasLoaded {
                await desk.refreshLive(language: language)
            } else {
                await desk.load(language: language)
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                if !Task.isCancelled {
                    await desk.refreshLive(language: language)
                }
            }
        }
    }
}

private struct LiveTVSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Live finance") {
                LiveChannelsPage()
            }
            LiveTVShelf()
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
        .card()
        .contentShape(.rect)
    }
}

struct ExchangeState {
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
        let danish = index.region == "DENMARK"
        func isClosed(_ day: Date) -> Bool {
            danish ? TradingDay.isClosed(day, in: calendar) : calendar.isDateInWeekend(day)
        }
        let open = time(index.marketOpen, on: now)
        let close = time(index.marketClose, on: now)
        let updated = index.priceData?.updatedAt ?? .distantPast
        if !isClosed(now), let open, let close, now >= open, now < close,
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
            if !isClosed(day), let candidate = time(index.marketOpen, on: day), candidate > now {
                next = candidate
                break
            }
            day = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day)) ?? day
        }
        opens = next
    }
}

struct ExchangeStatusView: View {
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
    @Environment(MarketDesk.self) private var desk

    var body: some View {
        if !stocks.isEmpty {
            let list = Array(ranking.sorted(segment.filter(stocks)).prefix(5))
            let scale = list.map { ranking.magnitude($0) }.max() ?? 0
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
                    BarRows(items: list) { stock in
                        MoverEntry(stock: stock, value: ranking.value, reason: desk.reason(for: stock), ratio: scale > 0 ? ranking.magnitude(stock) / scale : 0, color: ranking.barColor(stock))
                    }
                }
            }
        }
    }
}

private struct SectorsSection: View {
    let stocks: [DanishStock]

    var body: some View {
        let sectors = SectorSummary.make(from: stocks).sorted { $0.change > $1.change }
        if !sectors.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Sectors today") {
                    SectorsPage()
                }
                SectorBars(sectors: sectors)
            }
        }
    }
}

private struct AnnouncementsSection: View {
    let announcements: [Announcement]

    var body: some View {
        if let newest = announcements.first?.report.createdAt {
            let shown = Array(announcements.prefix(4))
            let calendar = Calendar.current
            let sameDay = announcements.filter { calendar.isDate($0.report.createdAt, inSameDayAs: newest) }.count
            let more = sameDay - shown.filter { calendar.isDate($0.report.createdAt, inSameDayAs: newest) }.count
            let label: LocalizedStringKey = more == 0 ? "All company announcements" : calendar.isDateInToday(newest) ? "\(more) more today" : "\(more) more announcements"
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Company announcements") {
                    AnnouncementsView()
                }
                VStack(alignment: .leading, spacing: 14) {
                    DividedRows(items: shown) { announcement in
                        AnnouncementRow(announcement: announcement)
                    }
                    Divider()
                    NavigationLink {
                        AnnouncementsView()
                    } label: {
                        HStack(spacing: 6) {
                            Text(label)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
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

private enum MarketRoute: Hashable {
    case tools, indexes, companies, season, compare, screener, announcements, shorts, stockCalendar, dividendCalendar, rates, macro, listings, meetings, transcripts
    case analysis(AnalysisTool)

    @ViewBuilder
    var destination: some View {
        switch self {
        case .tools: ToolsPage()
        case .indexes: IndexesView()
        case .companies: CompaniesPage()
        case .season: ResultsSeasonView()
        case .compare: StockComparisonView()
        case .screener: ScreenerView()
        case .announcements: AnnouncementsView()
        case .shorts: ShortsView()
        case .stockCalendar: MarketCalendarView(dividends: false)
        case .dividendCalendar: MarketCalendarView(dividends: true)
        case .rates: RatesView()
        case .macro: MacroCalendarView()
        case .listings: ListingsView()
        case .meetings: GeneralMeetingsView()
        case .transcripts: TranscriptsPage()
        case .analysis(let tool): AnalysisCompanyPicker(tool: tool)
        }
    }
}

private struct ToolsSection: View {
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Tools") {
                ToolsPage()
            }
            LazyVGrid(columns: columns, spacing: 12) {
                ToolTile(title: "Compare stocks", symbol: "square.split.2x1.fill", route: .compare)
                ToolTile(title: "Screener", symbol: "line.3.horizontal.decrease.circle.fill", route: .screener)
                ToolTile(title: "Results season", symbol: "chart.bar.doc.horizontal.fill", route: .season)
                ToolTile(title: "Stock calendar", symbol: "calendar", route: .stockCalendar)
            }
        }
    }
}

struct ToolsPage: View {
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Analysis")
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(AnalysisTool.allCases) { tool in
                        NavigationLink(value: tool == .transcripts ? MarketRoute.transcripts : MarketRoute.analysis(tool)) {
                            tool.tile
                        }
                        .buttonStyle(.plain)
                    }
                }
                SectionTitle(title: "Market data")
                    .padding(.top, 14)
                LazyVGrid(columns: columns, spacing: 12) {
                    ToolTile(title: "Markets", symbol: "chart.bar.fill", route: .indexes)
                    ToolTile(title: "Companies", symbol: "building.2.fill", route: .companies)
                    ToolTile(title: "Results season", symbol: "chart.bar.doc.horizontal.fill", route: .season)
                    ToolTile(title: "Compare stocks", symbol: "square.split.2x1.fill", route: .compare)
                    ToolTile(title: "Screener", symbol: "line.3.horizontal.decrease.circle.fill", route: .screener)
                    ToolTile(title: "Company announcements", symbol: "megaphone.fill", route: .announcements)
                    ToolTile(title: "Short positions", symbol: "chart.line.downtrend.xyaxis", route: .shorts)
                    ToolTile(title: "Stock calendar", symbol: "calendar", route: .stockCalendar)
                    ToolTile(title: "Dividend calendar", symbol: "banknote.fill", route: .dividendCalendar)
                    ToolTile(title: "FX and rates", symbol: "dollarsign.arrow.circlepath", route: .rates)
                    ToolTile(title: "Macro calendar", symbol: "globe.europe.africa.fill", route: .macro)
                    ToolTile(title: "Listings", symbol: "storefront.fill", route: .listings)
                    ToolTile(title: "General meetings", symbol: "person.3.fill", route: .meetings)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Tools"))
    }
}

private struct ToolTile: View {
    let title: LocalizedStringKey
    let symbol: String
    let route: MarketRoute

    var body: some View {
        NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 42, height: 42)
                    .background(.tint.opacity(0.12), in: .rect(cornerRadius: 12))
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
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
