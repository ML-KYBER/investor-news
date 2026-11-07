import Charts
import SwiftUI

struct CompanyToolsView: View {
    let company: Company
    let profile: CompanyProfile?
    let history: [PricePoint]
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CompanyContextHeader(company: company)
                if let profile {
                    LazyVGrid(columns: Browse.columns, spacing: 12) {
                        tool {
                            InsiderTradesView(company: company, trades: profile.insiderTrades)
                        } label: {
                            CompanyToolTile(title: "Insider trades", symbol: "person.badge.key.fill", detail: insiderDetail(profile))
                        }
                        tool {
                            OwnersView(company: company, owners: profile.owners, source: profile.topOwners?.source)
                        } label: {
                            CompanyToolTile(title: "Shareholders", symbol: "person.3.fill", detail: ownerDetail(profile))
                        }
                        tool {
                            ShortDetailView(stock: profile.shortStock)
                        } label: {
                            CompanyToolTile(title: "Short positions", symbol: "chart.line.downtrend.xyaxis", detail: shortDetail(profile))
                        }
                        tool {
                            DividendsView(company: company, profile: profile)
                        } label: {
                            CompanyToolTile(title: "Dividends", symbol: "banknote.fill", detail: dividendDetail(profile))
                        }
                        tool {
                            CompanyCalendarView(company: company, profile: profile)
                        } label: {
                            CompanyToolTile(title: "Calendar", symbol: "calendar", detail: calendarDetail(profile))
                        }
                        if history.count > 1 {
                            tool {
                                CompareView(company: company, history: history)
                            } label: {
                                CompanyToolTile(title: "Compare with C25", symbol: "chart.xyaxis.line", detail: Text("Against the market"))
                            }
                        }
                        if let sector = profile.sector?.sectorname {
                            tool {
                                PeersView(company: company, sector: sector)
                            } label: {
                                CompanyToolTile(title: "Sector peers", symbol: "square.grid.2x2.fill", detail: Text(LocalizedStringKey(sector)))
                            }
                        }
                        if history.count > 1 {
                            tool {
                                ReturnCalculatorView(company: company, history: history, currency: profile.currency)
                            } label: {
                                CompanyToolTile(title: "Return calculator", symbol: "plus.forwardslash.minus", detail: Text("If you had invested"))
                            }
                        }
                    }
                    SectionTitle(title: "Analysis")
                        .padding(.top, 8)
                    LazyVGrid(columns: Browse.columns, spacing: 12) {
                        tool {
                            StatementsView(company: company)
                        } label: {
                            CompanyToolTile(title: "Financial statements", symbol: "list.bullet.rectangle.portrait", detail: Text("Years, quarters, TTM, CSV"))
                        }
                        tool {
                            ValuationView(company: company, profile: profile)
                        } label: {
                            CompanyToolTile(title: "Valuation", symbol: "function", detail: Text("DCF, sensitivity, what the price assumes"), isAI: true)
                        }
                        tool {
                            EstimatesView(company: company, profile: profile)
                        } label: {
                            CompanyToolTile(title: "Estimates", symbol: "pencil.and.list.clipboard", detail: Text("Your own, scored against results"))
                        }
                        tool {
                            TranscriptsTool(company: company)
                        } label: {
                            CompanyToolTile(title: "Transcripts", symbol: "text.quote", detail: Text("Summary, quotes, Q&A, tone"), isAI: true)
                        }
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Tools"))
    }

    private func tool<Destination: View, Label: View>(@ViewBuilder destination: @escaping () -> Destination, @ViewBuilder label: () -> Label) -> some View {
        NavigationLink(destination: destination, label: label)
            .buttonStyle(.plain)
    }

    private func insiderDetail(_ profile: CompanyProfile) -> Text {
        guard let latest = profile.insiderTrades.first, let day = latest.day else { return Text("No trades reported") }
        return Text(verbatim: localized(latest.kind) + " " + day.formatted(.dateTime.day().month(.abbreviated).locale(locale)))
    }

    private func ownerDetail(_ profile: CompanyProfile) -> Text {
        guard let top = profile.owners.first, let share = top.capitalPercent else { return Text("Not reported") }
        return Text(verbatim: top.name + " " + CompanyFormat.percent(share, locale: locale))
    }

    private func shortDetail(_ profile: CompanyProfile) -> Text {
        guard let short = profile.defaultInstrument?.shortInterest, short > 0 else { return Text("No disclosed positions") }
        return Text("\(CompanyFormat.percent(short, locale: locale, digits: 2)) shorted")
    }

    private func dividendDetail(_ profile: CompanyProfile) -> Text {
        guard let yield = profile.dividendYield, yield > 0 else { return Text("No dividend") }
        return Text("Yield \(CompanyFormat.percent(yield, locale: locale))")
    }

    private func calendarDetail(_ profile: CompanyProfile) -> Text {
        guard let next = AgendaItem.items(for: profile, locale: locale).first else { return Text("Nothing scheduled") }
        return Text(verbatim: next.day.formatted(.dateTime.day().month(.abbreviated).locale(locale)) + " " + next.title)
    }

    private func localized(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}

struct InsiderTradesView: View {
    let company: Company
    let trades: [InsiderTrade]
    @Environment(\.locale) private var locale

    var body: some View {
        let bought = trades.filter(\.isBuy).compactMap(\.value).reduce(0, +)
        let sold = trades.filter(\.isSell).compactMap(\.value).reduce(0, +)
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                CompanyContextHeader(company: company)
                if trades.isEmpty {
                    ContentUnavailableView("No insider trades", systemImage: "person.badge.key", description: Text("No trades reported by managers or their related parties."))
                } else {
                    LazyVGrid(columns: Browse.columns, spacing: 12) {
                        FactTile(title: Text("Bought"), symbol: "plus.circle") {
                            figure(CompanyFormat.compactMoney(bought, currency: "DKK", locale: locale), color: bought > 0 ? .green : .primary)
                        } detail: {
                            Text("\(trades.filter(\.isBuy).count) trades")
                        }
                        FactTile(title: Text("Sold"), symbol: "minus.circle") {
                            figure(CompanyFormat.compactMoney(sold, currency: "DKK", locale: locale), color: sold > 0 ? .red : .primary)
                        } detail: {
                            Text("\(trades.filter(\.isSell).count) trades")
                        }
                    }
                    ForEach(Browse.groups(trades, by: .month, date: { $0.day ?? .distantPast }), id: \.start) { group in
                        VStack(alignment: .leading, spacing: 14) {
                            GroupHeading(title: Text(verbatim: Browse.month(group.start, locale: locale)))
                            DividedRows(items: group.items) { trade in
                                InsiderRow(trade: trade)
                            }
                            .panel()
                        }
                    }
                    Text("The latest reported trades by managers and their related parties. Amounts in DKK. Source: Inderes.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Insider trades"))
    }

    private func figure(_ text: String, color: Color) -> some View {
        Text(verbatim: text)
            .font(.system(.title2, design: .rounded).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

private struct InsiderRow: View {
    let trade: InsiderTrade
    @Environment(\.locale) private var locale

    var body: some View {
        let color: Color = trade.isBuy ? .green : trade.isSell ? .red : .secondary
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: trade.isBuy ? "plus" : trade.isSell ? "minus" : "arrow.left.arrow.right")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.14), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: (trade.insider ?? "").capitalized(with: locale))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                if let role = trade.role {
                    Text(role)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let volume = trade.volume {
                    let shares = volume.formatted(.number.precision(.fractionLength(0)).locale(locale))
                    if let price = trade.price, price > 0 {
                        Text("\(shares) shares at \(CompanyFormat.price(price, locale: locale))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(shares) shares")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(trade.kind)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(color)
                if let value = trade.value {
                    Text(verbatim: CompanyFormat.compactMoney(value, currency: "DKK", locale: locale))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                if let day = trade.day {
                    Text(verbatim: day.formatted(.dateTime.day().month(.abbreviated).locale(locale)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct OwnersView: View {
    let company: Company
    let owners: [CompanyProfile.Owner]
    var source: String?
    @Environment(\.locale) private var locale

    var body: some View {
        let total = owners.compactMap(\.capitalPercent).reduce(0, +)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CompanyContextHeader(company: company)
                if owners.isEmpty {
                    ContentUnavailableView("No shareholder list", systemImage: "person.3", description: Text("The company has not reported its largest shareholders."))
                } else {
                    if owners.count > 1 {
                        Text("The \(owners.count) largest shareholders own \(CompanyFormat.percent(total, locale: locale)) of the capital.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }
                    OwnerBars(owners: owners)
                    Text("Source: \(source.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Inderes")")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Shareholders"))
    }
}

struct DividendsView: View {
    let company: Company
    let profile: CompanyProfile
    @Environment(\.locale) private var locale
    @State private var years: [FinancialYear] = []
    @State private var hasLoaded = false

    var body: some View {
        let payouts = profile.upcomingEvents.filter(\.isDividend)
        let paying = years.filter { $0.dividend != nil }
        let latest = paying.last { ($0.dividend ?? 0) > 0 }
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                CompanyContextHeader(company: company)
                LazyVGrid(columns: Browse.columns, spacing: 12) {
                    FactTile(title: Text("Dividend yield"), symbol: "percent") {
                        figure(profile.dividendYield.map { CompanyFormat.percent($0, locale: locale) } ?? "–")
                    } detail: {
                        Text("At today's price")
                    }
                    FactTile(title: Text("Latest dividend"), symbol: "banknote") {
                        figure(latest?.dividend.map { CompanyFormat.money($0, currency: profile.currency, locale: locale) } ?? "–")
                    } detail: {
                        if let year = latest?.year {
                            Text("For \(String(year))")
                        } else if hasLoaded {
                            Text("No dividend paid")
                        }
                    }
                }

                if !payouts.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Upcoming payouts")
                        AgendaList(items: AgendaItem.items(for: profile, locale: locale).filter { item in payouts.contains { $0.id == item.id } }, companyName: company.name)
                    }
                }

                if paying.contains(where: { ($0.dividend ?? 0) > 0 }) {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Dividend per share")
                        Chart(paying) { year in
                            BarMark(x: .value("Year", String(year.year ?? 0)), y: .value("Dividend", year.dividend ?? 0))
                                .foregroundStyle(Color.accentColor.opacity(year.year == latest?.year ? 1 : 0.4))
                                .cornerRadius(6)
                                .annotation(position: .top, spacing: 4) {
                                    if let dividend = year.dividend, dividend > 0 {
                                        Text(verbatim: dividend.formatted(.number.precision(.fractionLength(2)).locale(locale)))
                                            .font(.caption2.weight(.semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                    }
                                }
                        }
                        .chartYAxis(.hidden)
                        .frame(height: 170)
                        .panel()
                    }
                    FigureTable(title: "History", years: Array(paying.suffix(4)), rows: [
                        FigureRow(id: "dps", label: "Per share") { year in year.dividend.map { FigureValue(text: $0.formatted(.number.precision(.fractionLength(2)).locale(locale)), isNegative: false) } },
                        FigureRow(id: "yield", label: "Yield") { year in year.dividendYield.map { FigureValue(text: CompanyFormat.percent($0 * 100, locale: locale), isNegative: false) } },
                        FigureRow(id: "payout", label: "Payout ratio") { year in year.payoutRatio.map { FigureValue(text: CompanyFormat.percent($0 * 100, locale: locale, digits: 0), isNegative: false) } },
                    ])
                } else if hasLoaded {
                    Text("No dividends in the reported years.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }

                Text("Dividend per share for the financial year, yield at the year-end price. Source: Inderes.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Dividends"))
        .task {
            guard !hasLoaded, let slug = company.slug else { return }
            years = (try? await InderesAPI.companyFinancials(slug)) ?? []
            hasLoaded = true
        }
    }

    private func figure(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(.title2, design: .rounded).weight(.bold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

struct CompanyCalendarView: View {
    let company: Company
    let profile: CompanyProfile
    @Environment(\.locale) private var locale

    var body: some View {
        let agenda = AgendaItem.items(for: profile, locale: locale)
        let meetings = (profile.agmInvitations ?? []).filter { $0.agmDate != nil }.sorted { ($0.agmDate ?? .distantPast) > ($1.agmDate ?? .distantPast) }
        let recent = profile.defaultInstrument?.recentEarningsEvent
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                CompanyContextHeader(company: company)
                if !agenda.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Upcoming")
                        AgendaList(items: agenda, companyName: company.name)
                    }
                }
                if let recent, let day = recent.day {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Latest report")
                        HStack(spacing: 14) {
                            DateTile(date: day, showsMonth: true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(verbatim: recent.title(locale: locale))
                                    .font(.subheadline.weight(.semibold))
                                Text(verbatim: Browse.day(day, locale: locale))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            if let reaction = recent.marketReaction {
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(verbatim: CompanyFormat.percent(reaction * 100, locale: locale, signed: true))
                                        .font(.system(.headline, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(reaction >= 0 ? .green : .red)
                                    Text("Share on the day")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .panel()
                    }
                }
                if !meetings.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "General meetings")
                        DividedRows(items: meetings) { meeting in
                            MeetingLine(meeting: meeting)
                        }
                        .panel()
                    }
                }
                if agenda.isEmpty && recent?.day == nil && meetings.isEmpty {
                    ContentUnavailableView("Nothing scheduled", systemImage: "calendar")
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Calendar"))
    }
}

private struct MeetingLine: View {
    let meeting: CompanyProfile.Meeting
    @Environment(\.locale) private var locale

    var body: some View {
        if let date = meeting.agmDate {
            HStack(alignment: .top, spacing: 14) {
                DateTile(date: date, showsMonth: true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(meeting.isExtra == true ? LocalizedStringKey("Extraordinary general meeting") : LocalizedStringKey("Annual general meeting"))
                        .font(.subheadline.weight(.semibold))
                    Text(verbatim: Browse.sentence(date.formatted(.dateTime.weekday(.wide).day().month(.wide).year().hour().minute().locale(locale)), locale: locale))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let city = meeting.locationCity {
                        Text(verbatim: [meeting.locationVenue, city].compactMap { $0 }.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let deadline = meeting.registrationDeadline, deadline >= Calendar.current.startOfDay(for: .now) {
                        Text("Register by \(deadline.formatted(.dateTime.day().month(.abbreviated).locale(locale)))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                    if let link = meeting.link {
                        Link(destination: link) {
                            Label("Invitation", systemImage: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

private enum CompareRange: String, CaseIterable, Identifiable {
    case month, quarter, ytd, year, threeYears, fiveYears

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .month: "1M"
        case .quarter: "3M"
        case .ytd: "YTD"
        case .year: "1Y"
        case .threeYears: "3Y"
        case .fiveYears: "5Y"
        }
    }

    var summary: LocalizedStringKey {
        switch self {
        case .month: "Past month"
        case .quarter: "Past 3 months"
        case .ytd: "This year"
        case .year: "Past year"
        case .threeYears: "Past 3 years"
        case .fiveYears: "Past 5 years"
        }
    }

    var isWeekly: Bool {
        self == .threeYears || self == .fiveYears
    }

    var start: Date {
        let calendar = Calendar.current
        switch self {
        case .month: return calendar.date(byAdding: .month, value: -1, to: .now) ?? .now
        case .quarter: return calendar.date(byAdding: .month, value: -3, to: .now) ?? .now
        case .ytd: return calendar.dateInterval(of: .year, for: .now)?.start ?? .now
        case .year: return calendar.date(byAdding: .year, value: -1, to: .now) ?? .now
        case .threeYears: return calendar.date(byAdding: .year, value: -3, to: .now) ?? .now
        case .fiveYears: return calendar.date(byAdding: .year, value: -5, to: .now) ?? .now
        }
    }
}

struct CompareView: View {
    let company: Company
    let history: [PricePoint]
    @Environment(\.locale) private var locale
    @State private var range = CompareRange.year
    @State private var daily: [MarketIndex.Point] = []
    @State private var weekly: [MarketIndex.Point] = []

    var body: some View {
        let start = range.start
        let stock = Self.normalized(history.filter { $0.date >= start }.map { MarketIndex.Point(date: $0.date, value: $0.price) })
        let index = Self.normalized((range.isWeekly ? weekly : daily).filter { $0.date >= start })
        let stockChange = stock.last?.value
        let indexChange = index.last?.value
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CompanyContextHeader(company: company)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(CompareRange.allCases) { entry in
                            Chip(title: Text(entry.title), isOn: range == entry) {
                                withAnimation(.snappy) {
                                    range = entry
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()

                LazyVGrid(columns: Browse.columns, spacing: 12) {
                    FactTile(title: Text(verbatim: company.name), symbol: "building.2") {
                        figure(stockChange)
                    } detail: {
                        Text(range.summary)
                    }
                    FactTile(title: Text(verbatim: "C25"), symbol: "chart.xyaxis.line") {
                        figure(indexChange)
                    } detail: {
                        Text(range.summary)
                    }
                }

                VStack(alignment: .leading, spacing: 14) {
                    if let stockChange, let indexChange {
                        let gap = CompanyFormat.ratio(abs(stockChange - indexChange), locale: locale)
                        let sentence: LocalizedStringKey = stockChange >= indexChange ? "\(company.name) did \(gap) percentage points better than C25" : "\(company.name) did \(gap) percentage points worse than C25"
                        Text(sentence)
                            .font(.subheadline.weight(.semibold))
                    }
                    if stock.count > 1 || index.count > 1 {
                        Chart {
                            ForEach(stock) { point in
                                LineMark(x: .value("Date", point.date), y: .value("Change", point.value), series: .value("Series", company.name))
                                    .foregroundStyle(by: .value("Series", company.name))
                                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                            }
                            ForEach(index) { point in
                                LineMark(x: .value("Date", point.date), y: .value("Change", point.value), series: .value("Series", "C25"))
                                    .foregroundStyle(by: .value("Series", "C25"))
                                    .lineStyle(StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                            }
                            RuleMark(y: .value("Change", 0))
                                .foregroundStyle(Color.secondary.opacity(0.6))
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                        }
                        .chartForegroundStyleScale([company.name: Color.accentColor, "C25": Color.gray])
                        .chartLegend(position: .bottom, alignment: .leading)
                        .chartYAxis {
                            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                                AxisGridLine()
                                    .foregroundStyle(.secondary.opacity(0.2))
                                AxisValueLabel {
                                    if let number = value.as(Double.self) {
                                        Text(verbatim: CompanyFormat.percent(number, locale: locale, digits: 0, signed: true))
                                    }
                                }
                            }
                        }
                        .frame(height: 240)
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 240)
                    }
                }
                .panel()

                Text("Price development without dividends. C25 holds the 25 most traded shares in Copenhagen.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Compare with C25"))
        .task(id: range.isWeekly) {
            if range.isWeekly, weekly.isEmpty {
                let start = Calendar.current.date(byAdding: .year, value: -5, to: .now) ?? .now
                weekly = (try? await InderesAPI.indexHistory("OMXC25", weekly: true, from: start)) ?? []
            } else if !range.isWeekly, daily.isEmpty {
                let start = Calendar.current.date(byAdding: .month, value: -13, to: .now) ?? .now
                daily = (try? await InderesAPI.indexHistory("OMXC25", weekly: false, from: start)) ?? []
            }
        }
    }

    private func figure(_ change: Double?) -> some View {
        Text(verbatim: change.map { CompanyFormat.percent($0, locale: locale, signed: true) } ?? "–")
            .font(.system(.title2, design: .rounded).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(change.map { $0 >= 0 ? Color.green : Color.red } ?? .primary)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private static func normalized(_ points: [MarketIndex.Point]) -> [MarketIndex.Point] {
        guard let base = points.first?.value, base > 0 else { return [] }
        let step = max(1, points.count / 260)
        var sampled = stride(from: 0, to: points.count, by: step).map { points[$0] }
        if let last = points.last, sampled.last?.date != last.date {
            sampled.append(last)
        }
        return sampled.map { MarketIndex.Point(date: $0.date, value: ($0.value / base - 1) * 100) }
    }
}

struct PeersView: View {
    let company: Company
    let sector: String
    @Environment(MarketDesk.self) private var desk: MarketDesk?
    @Environment(\.locale) private var locale
    @State private var loaded: [DanishStock] = []
    @State private var metric = ScreenerMetric.year
    @State private var hasLoaded = false

    private static let metrics: [ScreenerMetric] = [.today, .month, .year, .priceToEarnings, .dividendYield, .marketCap]

    var body: some View {
        let source = (desk?.stocks.isEmpty == false ? desk?.stocks : nil) ?? loaded
        let members = Self.unique(source.filter { $0.sector == sector })
        let ranked = members.filter { metric.value($0) != nil }.sorted { first, second in
            let a = metric.value(first) ?? 0
            let b = metric.value(second) ?? 0
            return metric.startsDescending ? a > b : a < b
        }
        let scale = ranked.compactMap { metric.value($0).map(abs) }.max() ?? 1
        let rank = ranked.firstIndex { $0.company?.slug == company.slug }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    CompanyAvatar(company: company, size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(LocalizedStringKey(sector))
                            .font(.headline)
                        Text("\(members.count) stocks")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 4)

                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Self.metrics) { entry in
                            Chip(title: entry.title, isOn: metric == entry) {
                                withAnimation(.snappy) {
                                    metric = entry
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()

                if let rank {
                    Text("\(company.name) ranks \(rank + 1) of \(ranked.count)")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 4)
                }

                if !ranked.isEmpty {
                    BarRows(items: ranked) { stock in
                        let value = metric.value(stock) ?? 0
                        let isSelf = stock.company?.slug == company.slug
                        StockRow(stock: stock, value: .metric(metric))
                            .modifier(DataBar(ratio: scale > 0 ? abs(value) / scale : 0, color: metric.isReturn ? (value >= 0 ? .green : .red) : .accentColor))
                            .overlay {
                                if isSelf {
                                    RoundedRectangle(cornerRadius: 14)
                                        .strokeBorder(.tint, lineWidth: 2)
                                }
                            }
                    }
                } else if hasLoaded || desk?.stocks.isEmpty == false {
                    ContentUnavailableView("No peers found", systemImage: "square.grid.2x2")
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Sector peers"))
        .task {
            guard desk?.stocks.isEmpty != false, loaded.isEmpty else { return }
            loaded = (try? await InderesAPI.danishStocks()) ?? []
            hasLoaded = true
        }
    }

    private static func unique(_ stocks: [DanishStock]) -> [DanishStock] {
        var best: [String: DanishStock] = [:]
        for stock in stocks {
            let key = stock.company?.id ?? stock.id
            if let current = best[key], (current.priceData?.dailyTurnover ?? 0) >= (stock.priceData?.dailyTurnover ?? 0) {
                continue
            }
            best[key] = stock
        }
        return Array(best.values)
    }
}

struct ReturnCalculatorView: View {
    let company: Company
    let history: [PricePoint]
    let currency: String
    @Environment(\.locale) private var locale
    @State private var amount: Double = 10_000
    @State private var years = 5

    private var options: [Int] {
        guard let first = history.first?.date else { return [] }
        let span = Date.now.timeIntervalSince(first) / (365.25 * 86_400)
        return [1, 3, 5, 10, 20].filter { Double($0) <= span + 0.05 }
    }

    var body: some View {
        let start = Calendar.current.date(byAdding: .year, value: -years, to: .now) ?? .now
        let bought = history.first { $0.date >= start }
        let last = history.last
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CompanyContextHeader(company: company)
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Invested")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            TextField("Amount", value: $amount, format: .number.precision(.fractionLength(0)).locale(locale))
                                .font(.system(.title, design: .rounded).weight(.bold))
                                .monospacedDigit()
                                .keyboardType(.numberPad)
                            Text(verbatim: currency)
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Years ago")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(options, id: \.self) { option in
                                    Chip(title: Text(verbatim: "\(option)"), isOn: years == option) {
                                        withAnimation(.snappy) {
                                            years = option
                                        }
                                    }
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                        .scrollClipDisabled()
                    }
                }
                .panel()

                if let bought, let last, bought.price > 0, amount > 0 {
                    let worth = amount * last.price / bought.price
                    let change = (last.price / bought.price - 1) * 100
                    let span = max(last.date.timeIntervalSince(bought.date) / (365.25 * 86_400), 0.01)
                    let annual = (pow(last.price / bought.price, 1 / span) - 1) * 100
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Worth today")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(verbatim: worth.formatted(.number.precision(.fractionLength(0)).locale(locale)))
                                .font(.system(size: 44, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                                .contentTransition(.numericText(value: worth))
                            Text(verbatim: currency)
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 8) {
                            ChangePill(percent: change)
                            Text(verbatim: (worth - amount).formatted(.number.sign(strategy: .always()).precision(.fractionLength(0)).locale(locale)))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(change >= 0 ? .green : .red)
                        }
                        Divider()
                            .padding(.vertical, 4)
                        Text("\(CompanyFormat.percent(annual, locale: locale, signed: true)) a year on average")
                            .font(.subheadline.weight(.semibold))
                        Text("Bought at \(CompanyFormat.price(bought.price, locale: locale)) on \(bought.date.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))), now \(CompanyFormat.price(last.price, locale: locale)).")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .panel()
                }

                Text("Price development only, without dividends, fees and taxes.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(.canvas))
        .pageTitle(Text("Return calculator"))
        .onAppear {
            if !options.contains(years), let longest = options.last {
                years = longest
            }
        }
    }
}
