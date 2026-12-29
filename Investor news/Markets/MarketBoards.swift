import Charts
import SwiftUI

enum TradingDay {
    private static let closingDays: Set<String> = [
        "2026-01-01", "2026-04-02", "2026-04-03", "2026-04-06", "2026-05-14", "2026-05-15", "2026-05-25", "2026-06-05", "2026-12-24", "2026-12-25", "2026-12-31",
        "2027-01-01", "2027-03-25", "2027-03-26", "2027-03-29", "2027-05-06", "2027-05-07", "2027-05-17", "2027-12-24", "2027-12-31",
    ]

    static func isClosed(_ day: Date, in calendar: Calendar = .current) -> Bool {
        if calendar.isDateInWeekend(day) {
            return true
        }
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        guard let year = parts.year, let month = parts.month, let date = parts.day else { return false }
        return closingDays.contains(String(format: "%04ld-%02ld-%02ld", year, month, date))
    }

    static func moveLabel(_ updatedAt: Date?, locale: Locale) -> String {
        let calendar = Calendar.current
        guard let updatedAt, !calendar.isDateInToday(updatedAt) else {
            return String(localized: LocalizedStringResource("today", locale: locale))
        }
        if calendar.isDateInYesterday(updatedAt) {
            return String(localized: LocalizedStringResource("yesterday", locale: locale))
        }
        return updatedAt.formatted(.dateTime.weekday(.wide).locale(locale))
    }

    static func lastSession(now: Date = .now) -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let opening = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: today) ?? today
        return isClosed(today) || now < opening ? previousWeekday(before: today) : today
    }

    static func previousWeekday(before day: Date) -> Date {
        let calendar = Calendar.current
        var candidate = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: day)) ?? day
        for _ in 0..<10 where isClosed(candidate) {
            candidate = calendar.date(byAdding: .day, value: -1, to: candidate) ?? candidate
        }
        return candidate
    }

    static func close(on day: Date) -> Date {
        Calendar.current.date(bySettingHour: 17, minute: 0, second: 0, of: day) ?? day
    }

    static func reasonStart(now: Date = .now) -> Date {
        close(on: previousWeekday(before: lastSession(now: now)))
    }

    static func earlierReasonStart(now: Date = .now) -> Date {
        close(on: previousWeekday(before: previousWeekday(before: lastSession(now: now))))
    }

    static func lastClose(now: Date = .now) -> Date {
        let session = lastSession(now: now)
        let end = close(on: session)
        return end <= now ? end : close(on: previousWeekday(before: session))
    }

    static func displayDay(now: Date = .now) -> Date {
        let calendar = Calendar.current
        var day = calendar.startOfDay(for: now)
        for _ in 0..<10 where isClosed(day) {
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        }
        return day
    }
}

extension Array where Element == MarketEvent {
    var clientsFirst: [MarketEvent] {
        let order = EventGroup.allCases
        return sorted { first, second in
            let firstIsClient = first.company?.isClient == true
            let secondIsClient = second.company?.isClient == true
            if firstIsClient != secondIsClient {
                return firstIsClient
            }
            let left = order.firstIndex(of: EventGroup(type: first.type)) ?? 0
            let right = order.firstIndex(of: EventGroup(type: second.type)) ?? 0
            if left != right {
                return left < right
            }
            return (first.company?.name ?? "") < (second.company?.name ?? "")
        }
    }
}

extension Array where Element == Presentation {
    func webcast(for event: MarketEvent) -> Presentation? {
        guard let slug = event.company?.slug, let day = event.event.day else { return nil }
        return first { presentation in
            Calendar.current.isDate(presentation.liveTime, inSameDayAs: day) && presentation.companies?.contains { $0.slug == slug } == true
        }
    }
}

struct MarketPulse: View {
    @Environment(MarketDesk.self) private var desk
    @State private var symbol = "OMXC25"

    private static let symbols = ["OMXC25", "OMXCPI", "OMXS30", "OMXH25", "OMXO20PI"]

    var body: some View {
        let available = Self.symbols.compactMap { code in desk.indexes.first { $0.symbol == code } }
        if let index = available.first(where: { $0.symbol == symbol }) ?? available.first {
            VStack(alignment: .leading, spacing: 14) {
                ExchangeStatusView(index: index)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(available) { entry in
                            Chip(title: Text(verbatim: Self.label(entry)), isOn: entry.id == index.id) {
                                withAnimation(.snappy) {
                                    symbol = entry.symbol ?? symbol
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                VStack(alignment: .leading, spacing: 14) {
                    NavigationLink {
                        IndexOverview(index: index)
                    } label: {
                        VStack(alignment: .leading, spacing: 14) {
                            PulseFigure(index: index)
                            PulseChart(index: index)
                                .frame(height: 150)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if index.isDanish {
                        PulseSummary(index: index)
                    }
                }
                .panel()
            }
        }
    }

    private static func label(_ index: MarketIndex) -> String {
        switch index.symbol {
        case "OMXS30": "Stockholm"
        case "OMXH25": "Helsinki"
        case "OMXO20PI": "Oslo"
        default: index.shortName
        }
    }
}

private struct PulseFigure: View {
    let index: MarketIndex
    @Environment(\.locale) private var locale

    var body: some View {
        let change = index.priceData?.diff1dprc ?? 0
        let tint: Color = change >= 0 ? .green : .red
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: index.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let price = index.priceData?.livePrice {
                Text(verbatim: price.formatted(.number.precision(.fractionLength(2)).locale(locale)))
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: price))
                    .animation(.snappy, value: price)
                HStack(spacing: 8) {
                    Text(verbatim: (change / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale)))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(tint, in: .capsule)
                    Text(verbatim: (price - price / (1 + change / 100)).formatted(.number.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale)))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(tint)
                }
            }
        }
    }
}

private struct PulseChart: View {
    let index: MarketIndex

    var body: some View {
        let points = index.session
        let change = index.priceData?.diff1dprc ?? 0
        let color: Color = change >= 0 ? .green : .red
        let previous = index.priceData?.livePrice.map { $0 / (1 + change / 100) }
        let values = points.map(\.value) + [previous].compactMap { $0 }
        if let first = points.first, let low = values.min(), let high = values.max() {
            let pad = max((high - low) * 0.12, 0.01)
            let floor = low - pad
            Chart {
                if points.count > 1 {
                    ForEach(points) { point in
                        AreaMark(x: .value("Time", point.date), yStart: .value("Value", floor), yEnd: .value("Value", point.value))
                            .foregroundStyle(LinearGradient(colors: [color.opacity(0.24), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("Time", point.date), y: .value("Value", point.value))
                            .foregroundStyle(color)
                            .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    }
                } else {
                    PointMark(x: .value("Time", first.date), y: .value("Value", first.value))
                        .foregroundStyle(color)
                        .symbolSize(70)
                }
                if let previous {
                    RuleMark(y: .value("Value", previous))
                        .foregroundStyle(Color.secondary.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                }
            }
            .chartXScale(domain: span(points))
            .chartYScale(domain: floor...(high + pad))
            .chartXAxis {
                AxisMarks(values: .stride(by: .hour, count: 2)) { _ in
                    AxisValueLabel(format: .dateTime.hour())
                }
            }
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .accessibilityHidden(true)
        } else {
            Color.clear
        }
    }

    private func span(_ points: [MarketIndex.Point]) -> ClosedRange<Date> {
        guard let first = points.first?.date, let last = points.last?.date else { return Date.now...Date.now }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        func time(_ string: String?) -> Date? {
            let parts = (string ?? "").split(separator: ":").compactMap { Int($0) }
            guard parts.count >= 2 else { return nil }
            return calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: first)
        }
        return min(time(index.marketOpen) ?? first, first)...max(time(index.marketClose) ?? last, last)
    }
}

private struct PulseSummary: View {
    let index: MarketIndex
    @Environment(MarketDesk.self) private var desk
    @Environment(\.locale) private var locale

    var body: some View {
        let lines = MarketExplainer(desk: desk, index: index, locale: locale).lines
        let isOpen = ExchangeState(index: index, now: .now).isOpen
        VStack(alignment: .leading, spacing: 14) {
            Divider()
            if !isOpen, let updated = index.priceData?.updatedAt {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18)
                    Text("Last update \(Browse.dayInline(updated, locale: locale)) at \(updated.formatted(.dateTime.hour().minute().locale(locale)))")
                        .font(.subheadline.weight(.semibold))
                }
            }
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(lines) { line in
                        ExplainerRow(line: line)
                    }
                }
            }
            if isOpen, let updated = index.priceData?.updatedAt {
                Text("Updated \(CompanyFormat.when(updated, locale: locale))")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.smooth, value: lines)
    }
}

struct ExplainerLine: Identifiable, Equatable {
    let id: String
    let symbol: String
    let tint: Color
    let text: AttributedString
    var target: ExplainerTarget? = nil
}

enum ExplainerTarget: Equatable {
    case movers, sectors, calendar, announcements
    case company(Company)

    @ViewBuilder
    var destination: some View {
        switch self {
        case .movers: MoversView(ranking: .gainers, segment: .all)
        case .sectors: SectorsPage()
        case .calendar: MarketCalendarView(dividends: false)
        case .announcements: AnnouncementsView()
        case .company(let company): CompanyView(company: company)
        }
    }
}

struct ExplainerRow: View {
    let line: ExplainerLine

    var body: some View {
        if let target = line.target {
            NavigationLink {
                target.destination
            } label: {
                row(isLink: true)
            }
            .buttonStyle(.plain)
        } else {
            row(isLink: false)
        }
    }

    private func row(isLink: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: line.symbol)
                .font(.footnote.weight(.bold))
                .foregroundStyle(line.tint)
                .frame(width: 18)
            Text(line.text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .frame(maxWidth: .infinity, alignment: .leading)
            if isLink {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(.rect)
    }
}

struct MarketExplainer {
    let desk: MarketDesk
    let index: MarketIndex
    let locale: Locale

    var lines: [ExplainerLine] {
        let state = ExchangeState(index: index, now: .now)
        let isLive = state.isOpen
        var lines: [ExplainerLine] = []

        let stocks = desk.stocks
        let changes = stocks.compactMap { $0.priceData?.diff1dPercentage }
        if !changes.isEmpty {
            let up = changes.filter { $0 > 0 }.count
            let down = changes.filter { $0 < 0 }.count
            let total = changes.count
            let counts: [(text: String, value: Double)] = up == down ? [] : [("\(up)", 1), ("\(down)", -1)]
            if Double(up) >= Double(total) * 0.6 {
                lines.append(ExplainerLine(id: "breadth", symbol: "arrow.up.circle.fill", tint: .green, text: styled(text("Broad rally: \(up) of \(total) stocks up."), moves: Array(counts.prefix(1))), target: .movers))
            } else if Double(down) >= Double(total) * 0.6 {
                lines.append(ExplainerLine(id: "breadth", symbol: "arrow.down.circle.fill", tint: .red, text: styled(text("Broad sell-off: \(down) of \(total) stocks down."), moves: Array(counts.suffix(1))), target: .movers))
            } else {
                lines.append(ExplainerLine(id: "breadth", symbol: "circle.lefthalf.filled", tint: .secondary, text: styled(text("Mixed: \(up) up and \(down) down."), moves: counts), target: .movers))
            }
        }

        let lead = stocks.filter { $0.segment == "LARGE_CAP" }.max { weight($0) < weight($1) }
        if let lead, dayChange(lead) != 0 {
            let change = dayChange(lead)
            let sentence: String
            if let reason = reason(for: lead) {
                sentence = isLive ? text("\(lead.title) weighs most at \(signed(change)) after \(reason).") : text("\(lead.title) weighed most at \(signed(change)) after \(reason).")
            } else {
                sentence = isLive ? text("\(lead.title) weighs most at \(signed(change)).") : text("\(lead.title) weighed most at \(signed(change)).")
            }
            lines.append(ExplainerLine(id: "lead", symbol: "scalemass.fill", tint: change >= 0 ? .green : .red, text: styled(sentence, names: [lead.title], moves: [(signed(change), change)]), target: lead.company.map { ExplainerTarget.company($0.summary.company) }))
        }

        let liquid = stocks.filter { ($0.priceData?.dailyTurnover ?? 0) >= 1_000_000 && $0.id != lead?.id }
        if let gainer = liquid.filter({ dayChange($0) > 0 }).max(by: { dayChange($0) < dayChange($1) }) {
            let change = dayChange(gainer)
            let sentence: String
            if let reason = reason(for: gainer) {
                sentence = isLive ? text("Top gainer is \(gainer.title) at \(signed(change)) after \(reason).") : text("The top gainer was \(gainer.title) at \(signed(change)) after \(reason).")
            } else {
                sentence = isLive ? text("Top gainer is \(gainer.title) at \(signed(change)).") : text("The top gainer was \(gainer.title) at \(signed(change)).")
            }
            lines.append(ExplainerLine(id: "gainer", symbol: "arrow.up.right", tint: .green, text: styled(sentence, names: [gainer.title], moves: [(signed(change), change)]), target: gainer.company.map { ExplainerTarget.company($0.summary.company) }))
        }
        if let loser = liquid.filter({ dayChange($0) < 0 }).min(by: { dayChange($0) < dayChange($1) }) {
            let change = dayChange(loser)
            let sentence: String
            if let reason = reason(for: loser) {
                sentence = isLive ? text("Top loser is \(loser.title) at \(signed(change)) after \(reason).") : text("The top loser was \(loser.title) at \(signed(change)) after \(reason).")
            } else {
                sentence = isLive ? text("Top loser is \(loser.title) at \(signed(change)).") : text("The top loser was \(loser.title) at \(signed(change)).")
            }
            lines.append(ExplainerLine(id: "loser", symbol: "arrow.down.right", tint: .red, text: styled(sentence, names: [loser.title], moves: [(signed(change), change)]), target: loser.company.map { ExplainerTarget.company($0.summary.company) }))
        }

        let sectors = SectorSummary.make(from: stocks).filter { $0.count >= 3 }
        if let strongest = sectors.max(by: { $0.change < $1.change }), let weakest = sectors.min(by: { $0.change < $1.change }), strongest.name != weakest.name {
            let strong = sector(strongest.name)
            let weak = sector(weakest.name)
            let sentence = isLive ? text("Strongest sector is \(strong) at \(signed(strongest.change)), weakest \(weak) at \(signed(weakest.change)).") : text("Strongest sector was \(strong) at \(signed(strongest.change)), weakest \(weak) at \(signed(weakest.change)).")
            lines.append(ExplainerLine(id: "sectors", symbol: "square.grid.2x2.fill", tint: .secondary, text: styled(sentence, names: [strong, weak], moves: [(signed(strongest.change), strongest.change), (signed(weakest.change), weakest.change)]), target: .sectors))
        }

        if !state.isOpen {
            if let opens = state.opens, Calendar.current.isDateInToday(opens) {
                let reports = desk.dayEvents.filter { event in
                    (event.type == "INTERIM_REPORT" || event.type == "ANNUAL_REPORT") && event.event.day.map(Calendar.current.isDateInToday) == true
                }
                .clientsFirst
                .compactMap { $0.company?.name }
                if !reports.isEmpty {
                    lines.append(ExplainerLine(id: "reports", symbol: "doc.text.magnifyingglass", tint: .secondary, text: styled(text("Results today from \(list(reports))."), names: Array(reports.prefix(3))), target: .calendar))
                }
            }
            let overnight = desk.announcements.filter { $0.report.createdAt > TradingDay.lastClose() }.count
            if overnight > 0 {
                lines.append(ExplainerLine(id: "overnight", symbol: "megaphone.fill", tint: .secondary, text: AttributedString(text("\(overnight) announcements since the close.")), target: .announcements))
            }
        }
        return lines
    }

    private func styled(_ sentence: String, names: [String] = [], moves: [(text: String, value: Double)] = [], emphasizes: Bool = true) -> AttributedString {
        var result = AttributedString(sentence)
        for name in names where !name.isEmpty {
            if let range = result.range(of: name) {
                result[range].foregroundColor = .primary
                if emphasizes {
                    result[range].inlinePresentationIntent = .stronglyEmphasized
                }
            }
        }
        for move in moves where !move.text.isEmpty {
            var start = result.startIndex
            while start < result.endIndex, let range = result[start...].range(of: move.text) {
                result[range].foregroundColor = move.value >= 0 ? .green : .red
                if emphasizes {
                    result[range].inlinePresentationIntent = .stronglyEmphasized
                }
                start = range.upperBound
            }
        }
        return result
    }

    private func text(_ value: String.LocalizationValue) -> String {
        String(localized: LocalizedStringResource(value, locale: locale))
    }

    private func signed(_ value: Double) -> String {
        (value / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(1)).locale(locale))
    }

    private func dayChange(_ stock: DanishStock) -> Double {
        stock.priceData?.diff1dPercentage ?? 0
    }

    private func weight(_ stock: DanishStock) -> Double {
        abs((stock.priceData?.marketCap ?? 0) * dayChange(stock))
    }

    private func reason(for stock: DanishStock) -> String? {
        switch desk.reason(for: stock)?.kind {
        case .results: text("results")
        case .raised: text("raised guidance")
        case .lowered: text("lowered guidance")
        case .guidance: text("new guidance")
        default: nil
        }
    }

    private func sector(_ name: String) -> String {
        text(String.LocalizationValue(name))
    }

    private func list(_ names: [String]) -> String {
        var shown = Array(names.prefix(3))
        if names.count > 3 {
            shown.append(text("\(names.count - 3) more"))
        }
        let formatter = ListFormatter()
        formatter.locale = locale
        return formatter.string(from: shown) ?? shown.joined(separator: ", ")
    }
}

nonisolated enum CompanyGroup: String, CaseIterable, Identifiable {
    case clients, c25, watchlist, stockholm, helsinki

    var id: String { rawValue }

    var title: Text {
        switch self {
        case .clients: Text("HCA clients")
        case .c25: Text(verbatim: "C25")
        case .watchlist: Text("Your stocks")
        case .stockholm: Text(verbatim: "Stockholm")
        case .helsinki: Text(verbatim: "Helsinki")
        }
    }

    var size: Int? {
        switch self {
        case .stockholm: 30
        case .helsinki: 25
        case .clients, .c25, .watchlist: nil
        }
    }

    var region: String? {
        switch self {
        case .stockholm: "SWEDEN"
        case .helsinki: "FINLAND"
        case .clients, .c25, .watchlist: nil
        }
    }

    var segment: String? {
        self == .stockholm ? "LARGE_CAP" : nil
    }
}

struct CompanyBoard: View {
    @Environment(MarketDesk.self) private var desk
    @AppStorage("companyBoardGroup") private var group = CompanyGroup.clients

    var body: some View {
        if desk.hasLoaded || !desk.stocks.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Companies today") {
                    CompaniesPage()
                }
                CompanyGroupChips(group: $group)
                CompanyGroupBoard(group: group)
                    .panel()
            }
        }
    }
}

struct CompanyGroupChips: View {
    @Binding var group: CompanyGroup

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(CompanyGroup.allCases) { entry in
                    Chip(title: entry.title, isOn: group == entry) {
                        withAnimation(.snappy) {
                            group = entry
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

struct CompanyGroupBoard: View {
    let group: CompanyGroup
    @Environment(MarketDesk.self) private var desk
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @State private var watchlist = Watchlist.shared
    @State private var isPicking = false

    var body: some View {
        let stocks = desk.stocks(in: group)?.byChange
        VStack(alignment: .leading, spacing: 16) {
            if let stocks, !stocks.isEmpty {
                let news = desk.newsSlugs
                ClientSummary(stocks: stocks)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(stocks) { stock in
                        ClientTile(stock: stock, hasNews: stock.company?.slug.map { news.contains($0) } ?? false)
                    }
                }
                if group == .c25, let day = CalendarEvent.day(from: IndexMembers.c25Day) {
                    Text("Members of the index as of \(day.formatted(.dateTime.day().month(.wide).year().locale(locale)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if group == .watchlist, watchlist.companies.isEmpty {
                Text("Follow companies to see them here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button {
                    isPicking = true
                } label: {
                    Label("Add companies", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
            } else if desk.failedGroups.contains(group) {
                Text("Couldn't load the list.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Try again") {
                    Task {
                        await desk.loadGroup(group, force: true)
                    }
                }
                .font(.subheadline.weight(.semibold))
            } else if stocks != nil, desk.isReady(group) {
                Text("No prices right now.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: "\(group.rawValue)\(group == .watchlist ? watchlist.slugs.joined(separator: ",") : "")\(scenePhase == .active)") {
            await desk.loadGroup(group)
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                if !Task.isCancelled {
                    await desk.loadGroup(group)
                }
            }
        }
        .sheet(isPresented: $isPicking) {
            CompanyPicker()
        }
    }
}

struct CompaniesPage: View {
    @Environment(MarketDesk.self) private var desk
    @AppStorage("companyBoardGroup") private var group = CompanyGroup.clients

    var body: some View {
        let stocks = desk.stocks(in: group)?.byChange ?? []
        let scale = stocks.map { abs($0.dayChange ?? 0) }.max() ?? 0
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CompanyGroupChips(group: $group)
                if group == .clients {
                    NavigationLink {
                        ClientsPage()
                    } label: {
                        ClientHealthLink()
                    }
                    .buttonStyle(.plain)
                }
                CompanyGroupBoard(group: group)
                    .panel()
                if !stocks.isEmpty {
                    GroupHeading(title: Text("Stocks"))
                        .padding(.top, 12)
                    BarRows(items: stocks) { stock in
                        let change = stock.dayChange ?? 0
                        StockRow(stock: stock)
                            .modifier(DataBar(ratio: scale > 0 ? abs(change) / scale : 0, color: change >= 0 ? .green : .red))
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Companies"))
        .refreshable {
            await desk.reloadStocks()
            await desk.loadGroup(group, force: true)
        }
        .task {
            if desk.stocks.isEmpty {
                await desk.reloadStocks()
            }
        }
    }
}

private struct ClientHealthLink: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "heart.text.square.fill")
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("Client health")
                    .font(.subheadline.weight(.semibold))
                Text("Needs attention and all clients")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(.rect)
        .panel()
    }
}

extension Array where Element == DanishStock {
    var byChange: [DanishStock] {
        sorted { ($0.dayChange ?? -.infinity) > ($1.dayChange ?? -.infinity) }
    }
}

private struct ClientSummary: View {
    let stocks: [DanishStock]
    @Environment(\.locale) private var locale

    var body: some View {
        let changes = stocks.compactMap(\.dayChange)
        let up = changes.filter { $0 > 0 }.count
        let down = changes.filter { $0 < 0 }.count
        let average = changes.isEmpty ? 0 : changes.reduce(0, +) / Double(changes.count)
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Label {
                Text("\(up) rising")
            } icon: {
                Image(systemName: "arrow.up")
            }
            .foregroundStyle(.green)
            Label {
                Text("\(down) falling")
            } icon: {
                Image(systemName: "arrow.down")
            }
            .foregroundStyle(.red)
            Spacer(minLength: 8)
            Text("Average \((average / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(1)).locale(locale)))")
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .layoutPriority(1)
        }
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

private struct ClientTile: View {
    let stock: DanishStock
    let hasNews: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let change = stock.dayChange
        let tint: Color = (change ?? 0) > 0 ? .green : (change ?? 0) < 0 ? .red : .secondary
        let strength = min(abs(change ?? 0) / 4, 1)
        let percent = change.map { ($0 / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(1)).locale(locale)) }
        NavigationLink {
            if let company = stock.company {
                CompanyView(company: company.summary.company)
            }
        } label: {
            VStack(spacing: 6) {
                CompanyAvatar(company: Company(name: stock.title, slug: stock.company?.slug, squareLogoUrl: stock.company?.squareLogoUrl), size: 32)
                Text(verbatim: percent ?? " ")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(tint.opacity((change ?? 0) == 0 ? 0.07 : 0.08 + 0.24 * strength), in: .rect(cornerRadius: 14))
            .overlay(alignment: .topTrailing) {
                if hasNews {
                    Circle()
                        .fill(.tint)
                        .frame(width: 7, height: 7)
                        .padding(5)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(stock.company?.slug == nil)
        .accessibilityLabel(Text(verbatim: stock.title + " " + (percent ?? "")))
    }
}

struct MoverEntry: View {
    let stock: DanishStock
    var value: StockValue = .change
    let reason: Announcement?
    var ratio: Double = 0
    var color: Color = .accentColor
    @State private var desk = MarketDesk.shared
    @State private var news = NewsStore.shared
    @Environment(\.locale) private var locale

    var body: some View {
        StockRow(stock: stock, value: value, note: note)
            .modifier(DataBar(ratio: ratio, color: color))
    }

    private var note: RowNote? {
        if let reason {
            return RowNote(symbol: reason.kind?.symbol ?? "megaphone.fill", text: Text(verbatim: Self.cleaned(reason.report.title, company: stock.title)))
        }
        guard abs(stock.priceData?.diff1dPercentage ?? 0) >= 1, let hint = MoveExplanation.reason(for: stock, desk: desk, news: news, language: locale.language.languageCode?.identifier ?? "da"), !hint.isQuiet else { return nil }
        return RowNote(symbol: hint.symbol, text: Text(hint.text))
    }

    private static func cleaned(_ title: String, company: String) -> String {
        guard let range = title.range(of: ": "), title.distance(from: title.startIndex, to: range.lowerBound) <= 40 else { return title }
        let first = company.lowercased().split(separator: " ").first.map(String.init) ?? company.lowercased()
        guard title[..<range.lowerBound].lowercased().contains(first) else { return title }
        let rest = title[range.upperBound...]
        return rest.prefix(1).uppercased() + rest.dropFirst()
    }
}

struct RowNote {
    let symbol: String
    let text: Text
}

struct SectorBars: View {
    let sectors: [SectorSummary]
    @Environment(\.locale) private var locale

    var body: some View {
        let scale = Swift.max(sectors.map { abs($0.change) }.max() ?? 0, 0.5)
        VStack(spacing: 2) {
            ForEach(sectors) { sector in
                NavigationLink {
                    SectorView(sector: sector.name)
                } label: {
                    HStack(spacing: 12) {
                        Text(LocalizedStringKey(sector.name))
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        DivergingBar(value: sector.change, scale: scale)
                            .frame(width: 96, height: 10)
                        Text(verbatim: (sector.change / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale)))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(sector.change >= 0 ? .green : .red)
                            .frame(width: 66, alignment: .trailing)
                    }
                    .padding(.vertical, 9)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .panel()
    }
}

struct DivergingBar: View {
    let value: Double
    let scale: Double

    var body: some View {
        GeometryReader { proxy in
            let half = proxy.size.width / 2
            let length = Swift.max(3, half * Swift.min(abs(value) / scale, 1))
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(.quaternary)
                    .frame(width: 1)
                    .offset(x: half)
                Capsule()
                    .fill(value >= 0 ? Color.green : Color.red)
                    .frame(width: length)
                    .offset(x: value >= 0 ? half : half - length)
            }
        }
    }
}

struct ExchangeDay: View {
    @Environment(MarketDesk.self) private var desk
    @Environment(\.locale) private var locale

    var body: some View {
        let day = TradingDay.displayDay()
        let listed = desk.dayEvents.filter { event in
            event.company != nil && event.event.day.map { Calendar.current.isDate($0, inSameDayAs: day) } == true
        }.clientsFirst
        if desk.hasLoaded || !listed.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(Browse.weekday(day, locale: locale)) on the exchange")
                        .font(.title3.weight(.bold))
                    Spacer()
                    if !listed.isEmpty {
                        NavigationLink {
                            DayCalendarPage(events: listed)
                        } label: {
                            Text("Show all")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                }
                .padding(.horizontal, 4)
                DanishFacts()
                Group {
                    if listed.isEmpty, desk.failedParts.contains(.dayEvents) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Couldn't load")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Button("Try again") {
                                Task {
                                    await desk.reloadFailed()
                                }
                            }
                            .font(.subheadline.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else if listed.isEmpty {
                        Text(Calendar.current.isDateInToday(day) ? LocalizedStringKey("No company events today") : LocalizedStringKey("No company events this day"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        DividedRows(items: Array(listed.prefix(6))) { event in
                            if EventGroup(type: event.type) == .dividends {
                                DividendRow(event: event)
                            } else {
                                CalendarDayRow(event: event, webcast: desk.presentations.webcast(for: event))
                            }
                        }
                    }
                }
                .panel()
                NavigationLink {
                    ResultsSeasonView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "chart.bar.doc.horizontal.fill")
                            .font(.title3)
                            .foregroundStyle(.tint)
                            .frame(width: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Results season")
                                .font(.subheadline.weight(.semibold))
                            Text("Every report, the reaction and HCA's comments")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                    .panel()
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct DanishFacts: View {
    @Environment(MarketDesk.self) private var desk
    @Environment(\.locale) private var locale

    var body: some View {
        let kroner = desk.stocks.filter { $0.priceData?.tradeCurrency == "DKK" }
        let turnover = kroner.compactMap { $0.priceData?.dailyTurnover }.reduce(0, +)
        let mostTraded = kroner.max { ($0.priceData?.dailyTurnover ?? 0) < ($1.priceData?.dailyTurnover ?? 0) }
        let small = Self.average(desk.stocks.filter { $0.segment == "SMALL_CAP" })
        let firstNorth = Self.average(desk.stocks.filter(\.isFirstNorth))
        let shorted = desk.shorts.max { ($0.shortInterest ?? 0) < ($1.shortInterest ?? 0) }
        LazyVGrid(columns: Browse.columns, spacing: 12) {
            if let main = desk.indexes.first(where: { $0.symbol == "OMXC25" }), let price = main.priceData?.livePrice {
                NavigationLink {
                    IndexOverview(index: main)
                } label: {
                    FactTile(title: Text(verbatim: "C25"), symbol: "chart.xyaxis.line") {
                        figure(price.formatted(.number.precision(.fractionLength(2)).locale(locale)))
                    } detail: {
                        PercentChange(percent: main.priceData?.diff1dprc ?? 0)
                            .font(.footnote)
                    }
                }
                .buttonStyle(.plain)
            }
            if turnover > 0 {
                NavigationLink {
                    MoversView(ranking: .mostTraded, segment: .all)
                } label: {
                    FactTile(title: Text("Turnover"), symbol: "arrow.left.arrow.right") {
                        figure(MarketFormat.compact(turnover, locale: locale))
                    } detail: {
                        if let mostTraded {
                            Text("Most traded: \(mostTraded.title)")
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            if let small {
                NavigationLink {
                    MoversView(ranking: .gainers, segment: .small)
                } label: {
                    FactTile(title: Text("Small cap"), symbol: "square.grid.3x3.fill") {
                        figure(percent(small), color: small >= 0 ? .green : .red)
                    } detail: {
                        if let firstNorth {
                            Text(verbatim: "First North " + percent(firstNorth))
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            if let shorted, let share = shorted.shortInterest {
                NavigationLink {
                    ShortsView()
                } label: {
                    FactTile(title: Text("Most shorted"), symbol: "chart.line.downtrend.xyaxis") {
                        figure((share / 100).formatted(.percent.precision(.fractionLength(1)).locale(locale)))
                    } detail: {
                        Text(verbatim: shorted.title)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func figure(_ text: String, color: Color = .primary) -> some View {
        Text(verbatim: text)
            .font(.system(.title2, design: .rounded).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private func percent(_ value: Double) -> String {
        (value / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale))
    }

    private static func average(_ stocks: [DanishStock]) -> Double? {
        let changes = stocks.compactMap { $0.priceData?.diff1dPercentage }
        return changes.isEmpty ? nil : changes.reduce(0, +) / Double(changes.count)
    }
}

struct FactTile<Value: View, Detail: View>: View {
    let title: Text
    let symbol: String
    @ViewBuilder let value: () -> Value
    @ViewBuilder let detail: () -> Detail

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                title
            } icon: {
                Image(systemName: symbol)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            value()
            detail()
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
        .card()
        .contentShape(.rect)
    }
}

struct CalendarDayRow: View {
    let event: MarketEvent
    var webcast: Presentation?
    @Environment(\.locale) private var locale

    var body: some View {
        if let company = event.company {
            CompanyLine(summary: company) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        EventTag(event: event.event)
                        if let period = event.event.periodLabel {
                            Text(verbatim: period)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    if let webcast {
                        Label {
                            Text("HCA webcast at \(webcast.liveTime.formatted(.dateTime.hour().minute().locale(locale)))")
                        } icon: {
                            Image(systemName: "video.fill")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                    }
                }
            } trailing: {
                EmptyView()
            }
        }
    }
}

enum CapitalEvent {
    case listing, issue, takeover, delisting

    init?(title: String) {
        let text = title.lowercased()
        let listing = ["initial public offering", "børsnotering", "optagelse til handel", "første handelsdag", "first day of trading", "admission to trading", "offentligt udbud"]
        let takeover = ["købstilbud", "overtagelsestilbud", "tender offer", "takeover"]
        let delisting = ["afnotering", "delisting"]
        let issue = ["rettet emission", "fortegningsemission", "aktieemission", "emissionen", "kapitalrejsning", "share issue", "rights issue", "directed issue", "private placement", "capital raise"]
        if listing.contains(where: { text.contains($0) }) {
            self = .listing
        } else if takeover.contains(where: { text.contains($0) }) {
            self = .takeover
        } else if delisting.contains(where: { text.contains($0) }) {
            self = .delisting
        } else if issue.contains(where: { text.contains($0) }) {
            self = .issue
        } else {
            return nil
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .listing: "Listing"
        case .issue: "Share issue"
        case .takeover: "Takeover offer"
        case .delisting: "Delisting"
        }
    }

    var color: Color {
        switch self {
        case .listing: .purple
        case .issue: .accentColor
        case .takeover: .orange
        case .delisting: .red
        }
    }
}

private struct CapitalDeal: Identifiable {
    let kind: CapitalEvent
    let announcement: Announcement

    var id: String { announcement.id }
}

struct CapitalMarketsSection: View {
    @Environment(MarketDesk.self) private var desk

    var body: some View {
        let start = TradingDay.reasonStart()
        let deals = desk.announcements.compactMap { announcement -> CapitalDeal? in
            guard announcement.report.createdAt > start, let kind = CapitalEvent(title: announcement.report.title) else { return nil }
            return CapitalDeal(kind: kind, announcement: announcement)
        }
        let today = Calendar.current.startOfDay(for: .now)
        let listings = desk.listings.filter { listing in
            guard let day = listing.tradingStartDate.flatMap({ CalendarEvent.day(from: $0) }), listing.company != nil else { return false }
            let distance = Calendar.current.dateComponents([.day], from: today, to: day).day ?? 0
            return distance >= -7 && distance <= 30
        }
        if !deals.isEmpty || !listings.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Capital markets") {
                    ListingsView()
                }
                VStack(alignment: .leading, spacing: 14) {
                    if !deals.isEmpty {
                        DividedRows(items: Array(deals.prefix(5))) { deal in
                            CapitalDealRow(deal: deal)
                        }
                    }
                    if !deals.isEmpty && !listings.isEmpty {
                        Divider()
                    }
                    if !listings.isEmpty {
                        DividedRows(items: Array(listings.prefix(3))) { listing in
                            ListingLine(listing: listing)
                        }
                    }
                }
                .panel()
            }
        }
    }
}

private struct CapitalDealRow: View {
    let deal: CapitalDeal
    @Environment(\.locale) private var locale

    var body: some View {
        let report = deal.announcement.report
        let company = report.company ?? report.companies?.first
        NavigationLink {
            ReportDetailView(report: report, showsImage: false)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                CompanyAvatar(company: company ?? Company(name: report.title, slug: nil, squareLogoUrl: nil), size: 40)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        EventTag(title: Text(deal.kind.title), color: deal.kind.color)
                        Text(verbatim: MarketFormat.moment(report.createdAt, locale: locale))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let company {
                        Text(verbatim: company.name)
                            .font(.headline)
                            .lineLimit(1)
                    }
                    Text(verbatim: report.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct ListingLine: View {
    let listing: StockListing
    @Environment(\.locale) private var locale

    var body: some View {
        if let company = listing.company {
            CompanyLine(summary: company) {
                HStack(spacing: 6) {
                    EventTag(title: Text(CapitalEvent.listing.title), color: CapitalEvent.listing.color)
                    if let day = listing.tradingStartDate.flatMap({ CalendarEvent.day(from: $0) }) {
                        Text("First trading day \(day.formatted(.dateTime.day().month(.abbreviated).locale(locale)))")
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
