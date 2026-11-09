import Charts
import SwiftUI

struct StockComparisonView: View {
    @State private var companies: [Company]
    @State private var range = CompareRange.year
    @State private var histories: [String: [PricePoint]] = [:]
    @State private var profiles: [String: CompanyProfile] = [:]
    @State private var daily: [MarketIndex.Point] = []
    @State private var weekly: [MarketIndex.Point] = []
    @State private var isPicking = false
    @State private var didLoad = false
    @Environment(\.locale) private var locale

    private static let storageKey = "comparedCompanies"
    static let colors: [Color] = [.accentColor, .orange, .teal, .purple]

    init(companies initial: [Company] = []) {
        var start = initial
        for company in Self.stored() + Watchlist.shared.companies where start.count < 2 && !start.contains(where: { $0.slug == company.slug }) {
            start.append(company)
        }
        _companies = State(initialValue: Array(start.prefix(4)))
    }

    var body: some View {
        let series = companies.enumerated().map { index, company in
            CompareSeries(name: company.name, color: Self.colors[index % Self.colors.count], points: points(for: company))
        }
        let index = CompareView.normalized((range.isWeekly ? weekly : daily).filter { $0.date >= range.start })
        let failed: [Company] = didLoad ? companies.filter { company in company.slug.map { histories[$0] == nil } ?? false } : []
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                picked
                if companies.isEmpty {
                    Text("Choose up to four companies to compare their returns and key figures.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                } else {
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

                    VStack(alignment: .leading, spacing: 14) {
                        Text(range.summary)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        if series.contains(where: { $0.points.count > 1 }) {
                            Chart {
                                ForEach(series) { entry in
                                    ForEach(entry.points) { point in
                                        LineMark(x: .value("Date", point.date), y: .value("Change", point.value), series: .value("Series", entry.name))
                                            .foregroundStyle(by: .value("Series", entry.name))
                                            .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                                    }
                                }
                                ForEach(index) { point in
                                    LineMark(x: .value("Date", point.date), y: .value("Change", point.value), series: .value("Series", "C25"))
                                        .foregroundStyle(by: .value("Series", "C25"))
                                        .lineStyle(StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round, dash: [4, 3]))
                                }
                                RuleMark(y: .value("Change", 0))
                                    .foregroundStyle(Color.secondary.opacity(0.6))
                                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                            }
                            .chartForegroundStyleScale(domain: series.map(\.name) + ["C25"], range: series.map(\.color) + [Color.gray])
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
                            .frame(height: 260)
                            if !failed.isEmpty {
                                HStack(spacing: 8) {
                                    Text("Couldn't load \(names(failed)).")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                    Spacer(minLength: 0)
                                    Button("Try again", action: retry)
                                        .font(.footnote.weight(.semibold))
                                }
                            }
                        } else if !failed.isEmpty {
                            VStack(spacing: 8) {
                                Text("Couldn't load")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Button("Try again", action: retry)
                                    .font(.subheadline.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity, minHeight: 260)
                        } else if didLoad {
                            Text("No prices right now.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, minHeight: 260)
                        } else {
                            ProgressView()
                                .frame(maxWidth: .infinity, minHeight: 260)
                        }
                    }
                    .panel()

                    figures

                    Text("Price development without dividends, against C25. Key figures from Inderes; P/E and P/S use the latest reported year.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Compare stocks"))
        .sheet(isPresented: $isPicking) {
            ComparePicker(selected: companies.compactMap(\.slug)) { company in
                guard companies.count < 4, !companies.contains(where: { $0.slug == company.slug }) else { return }
                withAnimation(.snappy) {
                    companies.append(company)
                }
            }
        }
        .task(id: companies.compactMap(\.slug).joined(separator: ",")) {
            save()
            didLoad = false
            await load()
            if !Task.isCancelled {
                didLoad = true
            }
            if MarketDesk.shared.stocks.isEmpty {
                await MarketDesk.shared.reloadStocks()
            }
        }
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

    private var picked: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(companies.enumerated()), id: \.element.slug) { index, company in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Self.colors[index % Self.colors.count])
                            .frame(width: 9, height: 9)
                        Text(verbatim: company.name)
                            .lineLimit(1)
                        Button {
                            withAnimation(.snappy) {
                                companies.removeAll { $0.slug == company.slug }
                            }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Remove \(company.name)"))
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.quaternary.opacity(0.6), in: .capsule)
                }
                if companies.count < 4 {
                    Button {
                        isPicking = true
                    } label: {
                        Label("Add", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color(.canvas))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.tint, in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private var figures: some View {
        let rows = CompareMetric.allCases
        return VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Key figures")
            Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 12) {
                GridRow {
                    Color.clear
                        .frame(width: 1, height: 1)
                        .gridColumnAlignment(.leading)
                    ForEach(Array(companies.enumerated()), id: \.element.slug) { index, company in
                        VStack(spacing: 4) {
                            CompanyAvatar(company: withLogo(company), size: 28)
                            Capsule()
                                .fill(Self.colors[index % Self.colors.count])
                                .frame(width: 22, height: 3)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                ForEach(rows) { metric in
                    let values = companies.map { company in company.slug.flatMap { profiles[$0] }.flatMap { metric.value(of: $0, slug: company.slug) } }
                    let best = metric.best(values)
                    Divider()
                        .gridCellUnsizedAxes(.horizontal)
                    GridRow {
                        Text(metric.title)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .gridColumnAlignment(.leading)
                        ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                            Text(verbatim: value.map { metric.format($0, profile: companies[index].slug.flatMap { profiles[$0] }, locale: locale) } ?? "–")
                                .font(.subheadline.weight(index == best ? .bold : .regular))
                                .monospacedDigit()
                                .foregroundStyle(metric.tint(value, isBest: index == best))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                }
            }
            .panel()
        }
    }

    private func withLogo(_ company: Company) -> Company {
        guard company.squareLogoUrl == nil, let url = MarketDesk.shared.stocks.first(where: { $0.company?.slug == company.slug })?.company?.squareLogoUrl else { return company }
        return Company(name: company.name, slug: company.slug, squareLogoUrl: url)
    }

    private func points(for company: Company) -> [MarketIndex.Point] {
        guard let slug = company.slug, let history = histories[slug] else { return [] }
        let start = range.start
        return CompareView.normalized(history.filter { $0.date >= start }.map { MarketIndex.Point(date: $0.date, value: $0.price) })
    }

    private func load() async {
        for slug in companies.compactMap(\.slug) where histories[slug] == nil || profiles[slug] == nil {
            async let history = try? InderesAPI.priceHistory(slug)
            async let profile = try? InderesAPI.companyProfile(slug)
            let (loadedHistory, loadedProfile) = await (history, profile)
            if let loadedHistory {
                histories[slug] = loadedHistory
            }
            if let loadedProfile {
                profiles[slug] = loadedProfile
            }
        }
    }

    private func retry() {
        Task {
            didLoad = false
            await load()
            didLoad = true
        }
    }

    private func names(_ list: [Company]) -> String {
        let formatter = ListFormatter()
        formatter.locale = locale
        return formatter.string(from: list.map(\.name)) ?? list.map(\.name).joined(separator: ", ")
    }

    private func save() {
        if let data = try? JSONEncoder().encode(companies) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    private static func stored() -> [Company] {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return [] }
        return (try? JSONDecoder().decode([Company].self, from: data)) ?? []
    }
}

private struct CompareSeries: Identifiable {
    let name: String
    let color: Color
    let points: [MarketIndex.Point]

    var id: String { name }
}

private enum CompareMetric: String, CaseIterable, Identifiable {
    case price, today, month, ytd, year, threeYears, marketCap, priceToEarnings, priceToSales, dividendYield, ebitMargin, followers

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .price: "Price"
        case .today: "Today"
        case .month: "1 month"
        case .ytd: "This year"
        case .year: "1 year"
        case .threeYears: "3 years"
        case .marketCap: "Market cap"
        case .priceToEarnings: "P/E"
        case .priceToSales: "P/S"
        case .dividendYield: "Dividend yield"
        case .ebitMargin: "EBIT margin"
        case .followers: "Followers"
        }
    }

    var isChange: Bool {
        [.today, .month, .ytd, .year, .threeYears].contains(self)
    }

    func value(of profile: CompanyProfile, slug: String?) -> Double? {
        let instrument = profile.defaultInstrument
        switch self {
        case .price: return profile.price
        case .today: return instrument?.priceData?.diff1dPercentage
        case .month: return instrument?.returns?.month
        case .ytd: return instrument?.returns?.ytd
        case .year: return instrument?.returns?.year
        case .threeYears: return instrument?.returns?.threeYears
        case .marketCap: return profile.marketCap
        case .priceToEarnings: return profile.priceToEarnings
        case .priceToSales:
            guard let cap = profile.marketCap, let sales = instrument?.fundamentalData?.sales, sales > 0 else { return nil }
            return cap / sales
        case .dividendYield:
            guard let yield = profile.dividendYield, yield > 0 else { return nil }
            return yield
        case .ebitMargin:
            guard let ebit = instrument?.fundamentalData?.ebit, let sales = instrument?.fundamentalData?.sales, sales > 0 else { return nil }
            return ebit / sales * 100
        case .followers: return profile.followersCount.map(Double.init)
        }
    }

    func best(_ values: [Double?]) -> Int? {
        let known = values.enumerated().compactMap { index, value in value.map { (index, $0) } }
        guard known.count > 1, self != .price, self != .marketCap else { return nil }
        if self == .priceToEarnings || self == .priceToSales {
            return known.filter { $0.1 > 0 }.min { $0.1 < $1.1 }?.0
        }
        return known.max { $0.1 < $1.1 }?.0
    }

    func format(_ value: Double, profile: CompanyProfile?, locale: Locale) -> String {
        switch self {
        case .price: return CompanyFormat.price(value, locale: locale)
        case .today, .month, .ytd, .year, .threeYears: return CompanyFormat.percent(value, locale: locale, signed: true)
        case .marketCap: return CompanyFormat.compactMoney(value, currency: profile?.currency ?? "DKK", locale: locale)
        case .priceToEarnings, .priceToSales: return CompanyFormat.ratio(value, locale: locale)
        case .dividendYield, .ebitMargin: return CompanyFormat.percent(value, locale: locale)
        case .followers: return Int(value).formatted(.number.locale(locale))
        }
    }

    func tint(_ value: Double?, isBest: Bool) -> Color {
        guard let value else { return .secondary }
        if isChange {
            return value >= 0 ? .green : .red
        }
        return isBest ? .accentColor : .primary
    }
}

struct ComparePicker: View {
    let selected: [String]
    let pick: (Company) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var desk = MarketDesk.shared
    @State private var watchlist = Watchlist.shared
    @State private var query = ""
    @State private var remote: [Company] = []

    var body: some View {
        let danish = Self.danish(desk.stocks).filter { !selected.contains($0.slug ?? "") }
        let followed = watchlist.companies.filter { !selected.contains($0.slug ?? "") }
        let term = query.trimmingCharacters(in: .whitespaces)
        let local = danish.filter { $0.name.localizedCaseInsensitiveContains(term) }
        let matches = local + remote.filter { company in !selected.contains(company.slug ?? "") && !local.contains { $0.slug == company.slug } }
        NavigationStack {
            List {
                if term.isEmpty {
                    if !followed.isEmpty {
                        Section("Following") {
                            ForEach(followed, id: \.self) { row($0) }
                        }
                    }
                    Section("Danish companies") {
                        ForEach(danish, id: \.self) { row($0) }
                    }
                } else {
                    Section("Matches") {
                        ForEach(matches, id: \.self) { row($0) }
                    }
                }
            }
            .searchable(text: $query, prompt: Text("Search companies"))
            .navigationTitle(Text("Add company"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            .task(id: term) {
                guard term.count >= 2 else {
                    remote = []
                    return
                }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                remote = ((try? await InderesAPI.searchCompanies(term))?.all ?? []).map(\.company)
            }
            .task {
                if desk.stocks.isEmpty {
                    await desk.reloadStocks()
                }
            }
        }
    }

    private func row(_ company: Company) -> some View {
        Button {
            pick(company)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                CompanyAvatar(company: company, size: 32)
                Text(verbatim: company.name)
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(.tint)
            }
        }
    }

    private static func danish(_ stocks: [DanishStock]) -> [Company] {
        var seen = Set<String>()
        return stocks.compactMap { stock -> Company? in
            guard let company = stock.company, let slug = company.slug, seen.insert(slug).inserted else { return nil }
            return company.summary.company
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
