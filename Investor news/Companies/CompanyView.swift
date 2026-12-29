import Charts
import SwiftUI
import TipKit

struct CompanyView: View {
    let company: Company
    @Environment(\.locale) private var locale
    @State private var profile: CompanyProfile?
    @State private var history: [PricePoint] = []
    @State private var feeds: CompanyFeeds?
    @State private var error: (any Error)?
    @State private var hasLoaded = false
    @State private var showsNumbers = false
    @State private var showsTools = false
    @State private var showsAlerts = false
    @State private var isAsking = false
    @State private var earnings = EarningsStore.shared
    @State private var holdings = Holdings.shared
    @State private var resultsTranscript: Transcript?

    private var resultsWebcast: Presentation? {
        guard let report = earnings.report(for: company.slug), report.phase() == .scorecard else { return nil }
        return feeds?.presentations.items.first { $0.hasStarted && $0.liveTime > Date.now.addingTimeInterval(-EarningsReport.after) }
    }

    private var hero: Presentation? {
        feeds?.presentations.items.filter(\.isLiveOrUpcoming).min { $0.liveTime < $1.liveTime }
    }

    private var isClient: Bool? {
        guard let profile, let feeds, feeds.hasLoaded else { return nil }
        return profile.isClient || feeds.hasHCAContent
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                VStack(alignment: .leading, spacing: 20) {
                    CompanyHeader(company: company, profile: profile, isClient: isClient)
                    if let hero {
                        HeroCard(presentation: hero)
                    }
                    if let profile, let price = profile.price {
                        PriceCard(profile: profile, slug: company.slug, price: price, history: history)
                        HoldingRow(company: company, price: price, change: profile.defaultInstrument?.priceData?.diff1dPercentage, currency: profile.currency)
                    }
                }

                if let profile {
                    let change = profile.defaultInstrument?.priceData?.diff1dPercentage
                    MoveCard(company: company, change: change, sector: profile.sector?.sectorname, announcements: feeds?.announcements.items ?? [], priceData: profile.defaultInstrument?.priceData)
                    if let report = earnings.report(for: company.slug) {
                        EarningsCard(report: report, showsCompany: false)
                            .panel()
                        if let webcast = resultsWebcast, let resultsTranscript, !resultsTranscript.text.isEmpty {
                            TranscriptCard(presentation: webcast, transcript: resultsTranscript)
                        }
                    }
                    if let feeds {
                        CompanyContent(company: company, feeds: feeds, hidden: hero?.id, part: .updates)
                    }
                    CompanyStatusCard(company: company, isHidden: isNotable(change: change, profile: profile))
                    ReturnsSection(profile: profile)
                    KeyFactsSection(profile: profile) {
                        showsNumbers = true
                    }
                    let agenda = AgendaItem.items(for: profile, locale: locale, holding: holdings.holding(company.slug))
                    if !agenda.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionTitle(title: "Upcoming")
                            AgendaList(items: Array(agenda.prefix(4)), companyName: company.name)
                        }
                    }
                    ReactionCard(profile: profile, slug: company.slug)
                    PeerCard(company: company)
                } else if hasLoaded {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: error.map { Text($0.localizedDescription) })
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                }

                CompanyMediaSection(company: company)

                if let feeds {
                    CompanyContent(company: company, feeds: feeds, hidden: hero?.id, part: .library)
                }

                if let profile {
                    AboutSection(profile: profile, slug: company.slug)
                    if !profile.owners.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            if profile.owners.count > 5 {
                                SectionTitle(title: "Largest shareholders") {
                                    OwnersView(company: company, owners: profile.owners)
                                }
                            } else {
                                SectionTitle(title: "Largest shareholders")
                            }
                            OwnerBars(owners: Array(profile.owners.prefix(5)))
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsAlerts) {
            if let profile, let price = profile.price {
                PriceAlertSheet(company: company, price: price, currency: profile.currency)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showsTools = true
                } label: {
                    Image(systemName: "wrench.and.screwdriver")
                }
                .accessibilityLabel(Text("Tools"))
                Button {
                    PriceAlertTip().invalidate(reason: .actionPerformed)
                    showsAlerts = true
                } label: {
                    Image(systemName: "bell.badge")
                }
                .accessibilityLabel(Text("Price alerts"))
                .popoverTip(PriceAlertTip())
                .disabled(profile?.price == nil || company.slug == nil)
                if OnDeviceAI.isAvailable(locale: locale) {
                    Button {
                        isAsking = true
                    } label: {
                        Image(systemName: "apple.intelligence")
                    }
                    .accessibilityLabel(Text("Ask Radar"))
                }
            }
        }
        .sheet(isPresented: $isAsking) {
            AskRadarSheet(company: company)
        }
        .navigationDestination(isPresented: $showsNumbers) {
            CompanyNumbersView(company: company, profile: profile)
        }
        .navigationDestination(isPresented: $showsTools) {
            CompanyToolsView(company: company, profile: profile, history: history)
        }
        .refreshable {
            await load()
        }
        .task {
            if !hasLoaded {
                await load()
            }
        }
        .task(id: resultsWebcast?.id) {
            guard let webcast = resultsWebcast else { return }
            resultsTranscript = try? await InderesAPI.transcript(id: webcast.id)
        }
    }

    private func isNotable(change: Double?, profile: CompanyProfile) -> Bool {
        guard let slug = company.slug else { return false }
        return MoveExplanation.make(slug: slug, change: change, sector: profile.sector?.sectorname, announcements: feeds?.announcements.items ?? [], desk: MarketDesk.shared, news: NewsStore.shared, language: locale.language.languageCode?.identifier ?? "da").isNotable
    }

    private func load() async {
        guard let slug = company.slug else { return }
        let feeds = self.feeds ?? CompanyFeeds(slug: slug, language: locale.language.languageCode?.identifier ?? "da")
        self.feeds = feeds

        async let profileLoad = InderesAPI.companyProfile(slug)
        async let historyLoad = InderesAPI.priceHistory(slug)
        async let contentLoad: Void = feeds.reload()

        do {
            profile = try await profileLoad
            error = nil
            if let instrument = profile?.defaultInstrument?.instrumentInsref {
                Task {
                    _ = await ReactionStore.shared.load(slug: slug, instrument: instrument)
                }
            }
        } catch is CancellationError {
        } catch let error as URLError where error.code == .cancelled {
        } catch {
            self.error = error
        }
        if let history = try? await historyLoad {
            self.history = history
        }
        await contentLoad
        hasLoaded = true
        if let profile, Self.nearsResults(profile: profile, announcements: feeds.announcements.items) {
            await earnings.load(slugs: [slug], language: locale.language.languageCode?.identifier ?? "da")
            await earnings.write(locale: locale)
        }
    }

    private static func nearsResults(profile: CompanyProfile, announcements: [Announcement]) -> Bool {
        let today = Calendar.current.startOfDay(for: .now)
        let events = profile.defaultInstrument?.calendarEvents?.edges.map(\.node) ?? []
        if events.contains(where: { event in
            guard event.type?.hasSuffix("REPORT") == true, let day = event.day else { return false }
            return day >= today && day < today.addingTimeInterval(EarningsReport.before)
        }) {
            return true
        }
        return announcements.contains { $0.kind == .results && $0.report.createdAt > Date.now.addingTimeInterval(-EarningsReport.after) }
    }
}

private struct CompanyFeeds {
    let comments: Feed<Report>
    let presentations: Feed<Presentation>
    let videos: Feed<Presentation>
    let research: Feed<Report>
    let external: Feed<Report>
    let announcements: Feed<Announcement>

    init(slug: String, language: String) {
        comments = Feed { cursor in try await InderesAPI.companyComments(slug, after: cursor) }
        presentations = Feed { cursor in try await InderesAPI.companyPresentations(slug, after: cursor) }
        videos = Feed { cursor in try await InderesAPI.companyVideos(slug, after: cursor) }
        research = Feed { cursor in try await InderesAPI.companyReports(slug, after: cursor) }
        external = Feed { cursor in try await InderesAPI.companyExternalReports(slug, after: cursor) }
        announcements = Feed { cursor in try await InderesAPI.companyAnnouncements(slug, language: language, after: cursor) }
    }

    var hasLoaded: Bool {
        presentations.hasLoaded && research.hasLoaded
    }

    var hasHCAContent: Bool {
        !presentations.items.isEmpty || !research.items.isEmpty
    }

    func reload() async {
        await withDiscardingTaskGroup { group in
            group.addTask { @MainActor in await comments.reload() }
            group.addTask { @MainActor in await presentations.reload() }
            group.addTask { @MainActor in await videos.reload() }
            group.addTask { @MainActor in await research.reload() }
            group.addTask { @MainActor in await external.reload() }
            group.addTask { @MainActor in await announcements.reload() }
        }
    }
}

private struct CompanyHeader: View {
    let company: Company
    let profile: CompanyProfile?
    let isClient: Bool?
    @State private var titleWidth: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 14) {
            CompanyAvatar(company: company, size: 64)
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: company.name)
                    .font(.system(size: titleSize, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { titleWidth = $0 }
                if let instrument = profile?.defaultInstrument, instrument.symbol != nil || instrument.marketplace != nil {
                    HStack(spacing: 6) {
                        if let symbol = instrument.symbol {
                            Text(verbatim: symbol)
                                .fontWeight(.semibold)
                        }
                        if let market = instrument.marketplace?.name {
                            Text(verbatim: market)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline)
                    .lineLimit(1)
                }
                if let isClient {
                    CoverageBadge(isClient: isClient)
                }
                if company.isSample {
                    DemoBadge()
                }
            }
            .padding(.trailing, 8)
            FollowButton(company: company)
        }
        .padding(.horizontal, 4)
    }

    private var titleSize: CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
        let base = UIFont.preferredFont(forTextStyle: .title2, compatibleWith: traits).pointSize
        guard titleWidth > 0 else { return base }
        let font = UIFont.systemFont(ofSize: base, weight: .bold)
        let longest = company.name.split(whereSeparator: \.isWhitespace).map { (String($0) as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        guard longest > titleWidth else { return base }
        return max(base * titleWidth / longest * 0.97, base * 0.6)
    }
}

private enum ChartRange: CaseIterable, Identifiable {
    case month, quarter, ytd, year, fiveYears, all

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .month: "1M"
        case .quarter: "3M"
        case .ytd: "YTD"
        case .year: "1Y"
        case .fiveYears: "5Y"
        case .all: "Max"
        }
    }

    func start(before end: Date) -> Date? {
        let calendar = Calendar.current
        switch self {
        case .month: return calendar.date(byAdding: .month, value: -1, to: end)
        case .quarter: return calendar.date(byAdding: .month, value: -3, to: end)
        case .ytd: return calendar.dateInterval(of: .year, for: end)?.start
        case .year: return calendar.date(byAdding: .year, value: -1, to: end)
        case .fiveYears: return calendar.date(byAdding: .year, value: -5, to: end)
        case .all: return nil
        }
    }

    var axisFormat: Date.FormatStyle {
        switch self {
        case .month, .quarter: .dateTime.day().month(.abbreviated)
        case .ytd, .year: .dateTime.month(.abbreviated)
        case .fiveYears, .all: .dateTime.year()
        }
    }

    func summary(since start: Date, locale: Locale) -> LocalizedStringKey {
        switch self {
        case .month: "Past month"
        case .quarter: "Past 3 months"
        case .ytd: "This year"
        case .year: "Past year"
        case .fiveYears: "Past 5 years"
        case .all: "Since \(start.formatted(.dateTime.year().locale(locale)))"
        }
    }
}

private struct PriceCard: View {
    let profile: CompanyProfile
    let slug: String?
    let price: Double
    let history: [PricePoint]
    @Environment(\.locale) private var locale
    @State private var levels = PriceLevels.shared
    @State private var range = ChartRange.year
    @State private var selectedDate: Date?
    @State private var measure: ClosedRange<Date>?
    @State private var tools = ChartTools.shared

    private var data: CompanyProfile.Instrument.PriceData? {
        profile.defaultInstrument?.priceData
    }

    private var points: [PricePoint] {
        guard let updatedAt = data?.updatedAt, let last = history.last, updatedAt > last.date else { return history }
        return history + [PricePoint(price: price, date: updatedAt)]
    }

    private func visible(_ points: [PricePoint]) -> [PricePoint] {
        guard let last = points.last else { return [] }
        let slice = range.start(before: last.date).map { start in points.filter { $0.date >= start } } ?? points
        let step = max(1, slice.count / 300)
        var sampled = stride(from: 0, to: slice.count, by: step).map { slice[$0] }
        if let final = slice.last, sampled.last?.date != final.date {
            sampled.append(final)
        }
        return sampled
    }

    var body: some View {
        let visible = visible(points)
        let first = visible.first
        let change = first.flatMap { start in visible.last.map { start.price > 0 ? ($0.price / start.price - 1) * 100 : 0 } }
        let selected = selectedDate.flatMap { date in
            visible.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        }
        let series = ChartSeries(dates: visible.map(\.date), values: visible.map(\.price))
        let measured = tools.isOn ? measure.flatMap(series.indices(for:)) : nil
        let format: (Double) -> String = { CompanyFormat.price($0, locale: locale) }
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: CompanyFormat.price(price, locale: locale))
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText(value: price))
                        .animation(.snappy, value: price)
                    Text(verbatim: profile.currency)
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    if let percent = data?.diff1dPercentage {
                        ChangePill(percent: percent)
                        if let amount = data?.diff1d {
                            Text(verbatim: amount.formatted(.number.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale)))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(percent >= 0 ? .green : .red)
                        }
                        Text(verbatim: TradingDay.moveLabel(data?.updatedAt, locale: locale))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if let updatedAt = data?.updatedAt {
                        Text(verbatim: CompanyFormat.when(updatedAt, locale: locale))
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if visible.count > 1, let first {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        if let measured, let change = series.change(from: measured.0, to: measured.1) {
                            MeasureReadout(measure: change, format: format)
                        } else if let selected {
                            Text(verbatim: CompanyFormat.price(selected.price, locale: locale))
                                .fontWeight(.semibold)
                                .monospacedDigit()
                            Text(verbatim: selected.date.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))
                                .foregroundStyle(.secondary)
                        } else if let change {
                            PercentChange(percent: change)
                            Text(range.summary(since: first.date, locale: locale))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline)

                    PriceChart(points: visible, series: series, range: range, isUp: (change ?? 0) >= 0, selected: selected, measure: measured, levels: levels.levels(for: slug), selectedDate: $selectedDate, measureRange: $measure, format: format)
                        .frame(height: 200)

                    if tools.isOn, let first = visible.first?.date, let last = visible.last?.date, first < last {
                        IndicatorPanels(series: series, x: { visible[$0].date }, domain: first...last)
                    }

                    RangePicker(selection: $range)

                    if tools.isOn {
                        ChartToolbar()
                        ChartStats(series: series, format: format)
                    }
                }
            }
        }
        .panel()
        .overlay(alignment: .topTrailing) {
            ChartToolsButton()
                .padding(12)
        }
        .onChange(of: range) {
            measure = nil
        }
        .onChange(of: tools.isOn) {
            measure = nil
            selectedDate = nil
        }
    }
}

private struct PriceChart: View {
    let points: [PricePoint]
    let series: ChartSeries
    let range: ChartRange
    let isUp: Bool
    let selected: PricePoint?
    let measure: (Int, Int)?
    let levels: [PriceLevel]
    @Binding var selectedDate: Date?
    @Binding var measureRange: ClosedRange<Date>?
    let format: (Double) -> String
    @State private var tools = ChartTools.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let tint: Color = isUp ? .green : .red
        let prices = points.map(\.price)
        let averages = tools.isOn ? Dictionary(uniqueKeysWithValues: tools.averages.map { ($0, series.sma($0)) }) : [:]
        let low = min(prices.min() ?? 0, averages.values.flatMap { $0.compactMap { $0 } }.min() ?? .infinity)
        let high = max(prices.max() ?? 1, averages.values.flatMap { $0.compactMap { $0 } }.max() ?? 0)
        let padding = max((high - low) * 0.08, high * 0.005)
        Chart {
            ForEach(points) { point in
                AreaMark(
                    x: .value("Date", point.date),
                    yStart: .value("Price", low - padding),
                    yEnd: .value("Price", point.price)
                )
                .foregroundStyle(LinearGradient(colors: [tint.opacity(0.22), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Date", point.date), y: .value("Price", point.price))
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
            if let base = points.first?.price {
                RuleMark(y: .value("Price", base))
                    .foregroundStyle(Color.secondary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
            }
            if let selected {
                RuleMark(x: .value("Date", selected.date))
                    .foregroundStyle(.secondary.opacity(0.35))
                PointMark(x: .value("Date", selected.date), y: .value("Price", selected.price))
                    .foregroundStyle(tint)
                    .symbolSize(70)
            }
            if tools.isOn {
                ToolMarks(series: series, averages: averages, showsExtremes: tools.showsExtremes, average: tools.showsAverage ? series.average : nil, measure: measure, x: { points[$0].date }, tint: tint, format: format)
            }
            ForEach(levels.filter { $0.price >= low - padding && $0.price <= high + padding }) { level in
                RuleMark(y: .value("Level", level.price))
                    .foregroundStyle(level.hitAt == nil ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary.opacity(0.5)))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        Text(verbatim: format(level.price))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(level.hitAt == nil ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    }
            }
        }
        .chartYScale(domain: max(low - padding, tools.isOn && tools.isLog ? low * 0.98 : low - padding)...(high + padding), type: tools.isOn && tools.isLog ? .log : .linear)
        .modifier(ChartSelection(isMeasuring: tools.isOn, value: $selectedDate, range: $measureRange))
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(.secondary.opacity(0.2))
                if tools.isOn {
                    AxisValueLabel {
                        if let number = value.as(Double.self) {
                            Text(verbatim: format(number))
                                .frame(width: ChartTools.labelWidth, alignment: .trailing)
                        }
                    }
                } else {
                    AxisValueLabel()
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: range.axisFormat.locale(locale))
            }
        }
    }
}

private struct RangePicker: View {
    @Binding var selection: ChartRange

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ChartRange.allCases) { range in
                Button {
                    withAnimation(.snappy) {
                        selection = range
                    }
                } label: {
                    Text(range.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selection == range ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background {
                            if selection == range {
                                Capsule()
                                    .fill(.quaternary)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == range ? .isSelected : [])
            }
        }
    }
}

private struct ReturnsSection: View {
    let profile: CompanyProfile

    var body: some View {
        let returns = profile.defaultInstrument?.returns
        let entries: [(title: LocalizedStringKey, value: Double?, scale: Double)] = [
            ("1 month", returns?.month, 10),
            ("3 months", returns?.threeMonths, 20),
            ("Year to date", returns?.ytd, 30),
            ("1 year", returns?.year, 40),
            ("3 years", returns?.threeYears, 80),
            ("5 years", returns?.fiveYears, 120),
        ]
        let shown = entries.compactMap { entry in entry.value.map { (title: entry.title, value: $0, scale: entry.scale) } }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Returns")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                    ForEach(shown.indices, id: \.self) { index in
                        ReturnTile(title: shown[index].title, value: shown[index].value, scale: shown[index].scale)
                    }
                }
            }
        }
    }
}

private struct KeyFactsSection: View {
    let profile: CompanyProfile
    let open: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let data = profile.defaultInstrument?.priceData
        let fundamentals = profile.defaultInstrument?.fundamentalData
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Key figures")
                    .font(.title3.weight(.bold))
                Spacer()
                Button(action: open) {
                    Text("Show all")
                        .font(.subheadline.weight(.semibold))
                }
            }
            .padding(.horizontal, 4)

            LazyVGrid(columns: Browse.columns, spacing: 12) {
                if let cap = profile.marketCap {
                    tile("Market value", symbol: "building.columns") {
                        figure(CompanyFormat.compactMoney(cap, currency: profile.currency, locale: locale))
                    } detail: {
                        if let shares = profile.shares {
                            Text("\(CompanyFormat.compact(shares, locale: locale)) shares")
                        }
                    }
                }
                if let eps = fundamentals?.eps {
                    tile("P/E", symbol: "divide") {
                        if let pe = profile.priceToEarnings {
                            figure(CompanyFormat.ratio(pe, locale: locale))
                        } else {
                            figure(String(localized: LocalizedStringResource("Loss", locale: locale)), color: .red)
                        }
                    } detail: {
                        Text(verbatim: "EPS " + eps.formatted(.number.precision(.fractionLength(2)).locale(locale)))
                    }
                }
                if let yield = profile.dividendYield {
                    tile("Dividend yield", symbol: "banknote") {
                        figure(CompanyFormat.percent(yield, locale: locale))
                    } detail: {
                        if let dividend = fundamentals?.dividend, dividend > 0 {
                            Text("\(CompanyFormat.money(dividend, currency: profile.currency, locale: locale)) per share")
                        } else {
                            Text("No dividend")
                        }
                    }
                }
                if let turnover = data?.dailyTurnover {
                    tile("Turnover today", symbol: "arrow.left.arrow.right") {
                        figure(CompanyFormat.compactMoney(turnover, currency: profile.currency, locale: locale))
                    } detail: {
                        if let volume = data?.dailyVolume {
                            Text("\(volume.formatted(.number.precision(.fractionLength(0)).locale(locale))) shares traded")
                        }
                    }
                }
                if let low = data?.yearLowPrice, let high = data?.yearHighPrice, let price = profile.price {
                    tile("52 weeks", symbol: "calendar") {
                        RangeFigure(low: min(low, price), high: max(high, price), value: price)
                    } detail: {
                        EmptyView()
                    }
                }
                if let low = data?.dayLowPrice, let high = data?.dayHighPrice, let price = profile.price {
                    tile("Today's range", symbol: "sun.max") {
                        RangeFigure(low: min(low, price), high: max(high, price), value: price)
                    } detail: {
                        EmptyView()
                    }
                }
            }
        }
    }

    private func tile<Value: View, Detail: View>(_ title: LocalizedStringKey, symbol: String, @ViewBuilder value: @escaping () -> Value, @ViewBuilder detail: @escaping () -> Detail) -> some View {
        Button(action: open) {
            FactTile(title: Text(title), symbol: symbol, value: value, detail: detail)
        }
        .buttonStyle(.plain)
    }

    private func figure(_ text: String, color: Color = .primary) -> some View {
        Text(verbatim: text)
            .font(.system(.title2, design: .rounded).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

private struct CompanyContent: View {
    enum Part {
        case updates, library
    }

    let company: Company
    let feeds: CompanyFeeds
    let hidden: String?
    let part: Part

    var body: some View {
        switch part {
        case .updates: updates
        case .library: library
        }
    }

    @ViewBuilder private var updates: some View {
        if !feeds.announcements.items.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Announcements") {
                    CompanyAnnouncementsPage(company: company, feed: feeds.announcements)
                }
                DividedRows(items: Array(feeds.announcements.items.prefix(3))) { announcement in
                    CompanyAnnouncementLine(announcement: announcement)
                }
                .panel()
            }
        }

        if !feeds.comments.items.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "News") {
                    CompanyNewsPage(company: company, feed: feeds.comments)
                }
                DividedRows(items: Array(feeds.comments.items.prefix(3))) { report in
                    NewsLine(report: report)
                }
                .panel()
            }
        }
    }

    @ViewBuilder private var library: some View {
        let presentations = feeds.presentations.items.filter { $0.id != hidden }
        if !presentations.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Presentations") {
                    CompanyVideosPage(company: company, title: "Presentations", feed: feeds.presentations)
                }
                Shelf(fraction: 3) {
                    ForEach(presentations.prefix(8)) { presentation in
                        NavigationLink {
                            PresentationDetailView(presentation: presentation)
                        } label: {
                            VideoTile(presentation: presentation, showsCompany: false)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }

        if !feeds.research.items.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Research") {
                    CompanyResearchPage(company: company, feed: feeds.research)
                }
                Shelf(fraction: 2) {
                    ForEach(feeds.research.items.prefix(8)) { report in
                        NavigationLink {
                            ReportDetailView(report: report)
                        } label: {
                            ReportTile(report: report, showsCompany: false)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }

        if !feeds.external.items.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Other research houses") {
                    ExternalResearchPage(company: company, feed: feeds.external)
                }
                DividedRows(items: Array(feeds.external.items.prefix(3))) { report in
                    ExternalReportRow(report: report, showsCompany: false)
                }
                .panel()
            }
        }

        if !feeds.videos.items.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Videos") {
                    CompanyVideosPage(company: company, title: "Videos", feed: feeds.videos)
                }
                Shelf(fraction: 2) {
                    ForEach(feeds.videos.items.prefix(8)) { video in
                        NavigationLink {
                            PresentationDetailView(presentation: video)
                        } label: {
                            VideoTile(presentation: video, showsCompany: false)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

private struct AboutSection: View {
    let profile: CompanyProfile
    let slug: String?
    @Environment(\.locale) private var locale
    @State private var isExpanded = false

    var body: some View {
        let description = profile.description?.htmlPlainText ?? ""
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "About")
            VStack(alignment: .leading, spacing: 14) {
                if !description.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: description)
                            .lineLimit(isExpanded ? nil : 5)
                        if description.count > 260 {
                            Button {
                                withAnimation(.snappy) {
                                    isExpanded.toggle()
                                }
                            } label: {
                                Text(isExpanded ? LocalizedStringKey("Show less") : LocalizedStringKey("Read more"))
                                    .font(.subheadline.weight(.semibold))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.tint)
                        }
                    }
                    Divider()
                }
                VStack(spacing: 12) {
                    if let sector = profile.sector?.sectorname {
                        fact("Sector", value: Text(LocalizedStringKey(sector)))
                    }
                    if let industry = profile.sector?.industry, industry != profile.sector?.sectorname {
                        fact("Industry", value: Text(LocalizedStringKey(industry)))
                    }
                    if let symbol = profile.defaultInstrument?.symbol {
                        fact("Ticker", value: Text(verbatim: symbol))
                    }
                    if let market = profile.defaultInstrument?.marketplace?.name {
                        fact("Market", value: Text(verbatim: market))
                    }
                    if let isin = profile.defaultInstrument?.isin {
                        fact("ISIN", value: Text(verbatim: isin))
                    }
                    if let followers = profile.followersCount {
                        fact("Followers on Inderes", value: followersText(followers))
                    }
                    ForEach(profile.analysts ?? [], id: \.name) { analyst in
                        if let slug = analyst.slug {
                            NavigationLink {
                                AnalystPage(slug: slug)
                            } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text("Analyst")
                                        .foregroundStyle(.secondary)
                                    Spacer(minLength: 8)
                                    Text(verbatim: analyst.name)
                                        .fontWeight(.medium)
                                        .foregroundStyle(.tint)
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                                .font(.subheadline)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        } else {
                            fact("Analyst", value: Text(verbatim: analyst.name))
                        }
                    }
                }
                if let website = profile.website {
                    Divider()
                    Link(destination: website) {
                        HStack {
                            Label("Investor website", systemImage: "globe")
                                .font(.headline)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .panel()
        }
    }

    private func fact(_ label: LocalizedStringKey, value: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            value
                .fontWeight(.medium)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }

    private func followersText(_ count: Int) -> Text {
        let total = count.formatted(.number.locale(locale))
        if let change = FollowerHistory.shared.change(slug, days: 30), change != 0 {
            return Text("\(total), \((change > 0 ? "+" : "") + change.formatted(.number.locale(locale))) in 30 days")
        }
        return Text(verbatim: total)
    }
}
