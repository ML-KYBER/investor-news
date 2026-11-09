import SwiftUI

struct RadarAlertsCard: View {
    @AppStorage(RadarAlerts.key) private var isOn = false
    @AppStorage(MorningBriefing.key) private var morningOn = false
    @State private var isDenied = false
    @State private var isChoosing = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { isOn }, set: { value in
                Task {
                    await change(to: value)
                }
            })) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Alerts", systemImage: "bell.badge")
                        .font(.body.weight(.semibold))
                    Text("Get a notification when one of your stocks moves 5 % or more, publishes an announcement, reports results, sees insider trades or short interest changes, or when HCA writes about it. They arrive when iOS gives the app time, so they can be a few minutes late.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if isOn {
                Button {
                    isChoosing = true
                } label: {
                    Label("Choose alerts", systemImage: "slider.horizontal.3")
                        .font(.subheadline.weight(.semibold))
                }
            }
            Divider()
            Toggle(isOn: Binding(get: { morningOn }, set: { value in
                Task {
                    await changeMorning(to: value)
                }
            })) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Morning and evening briefing", systemImage: "sunrise")
                        .font(.body.weight(.semibold))
                    Text("The morning briefing before the market opens and the evening briefing after the close, as notifications on weekdays. iOS decides when the app may run, so they can arrive a little later.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if isDenied {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Text("Notifications are off for the app. Turn them on in Settings.")
                        .font(.footnote.weight(.semibold))
                        .multilineTextAlignment(.leading)
                }
            }
        }
        .panel()
        .sheet(isPresented: $isChoosing) {
            AlertKindsSheet()
        }
    }

    private func change(to value: Bool) async {
        if value {
            let granted = await RadarAlerts.enable()
            isOn = granted
            isDenied = !granted
        } else {
            RadarAlerts.disable()
            isOn = false
        }
    }

    private func changeMorning(to value: Bool) async {
        if value {
            let granted = await MorningBriefing.enable()
            morningOn = granted
            isDenied = !granted
        } else {
            MorningBriefing.disable()
            morningOn = false
        }
    }
}

private struct AlertKindsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var kinds = RadarAlerts.kinds

    var body: some View {
        NavigationStack {
            List {
                AlertKindsList(kinds: $kinds)
            }
            .navigationTitle("Choose alerts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct AlertKindsList: View {
    @Binding var kinds: Set<AlertKind>

    var body: some View {
        ForEach(AlertKind.allCases.filter { $0 != .clientMedia || RadarProfile.current == .hca }) { kind in
            Toggle(isOn: Binding(get: { kinds.contains(kind) }, set: { on in
                if on {
                    kinds.insert(kind)
                } else {
                    kinds.remove(kind)
                }
                RadarAlerts.kinds = kinds
            })) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind.title)
                        Text(kind.detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: kind.symbol)
                }
            }
        }
    }
}

struct PaneSnap: ScrollTargetBehavior {
    var peek: CGFloat = 0

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let stop = context.containerSize.height - peek
        let y = target.rect.origin.y
        guard stop > 0, y > 0, y < stop else { return }
        let down = context.velocity.dy > 0 || (context.velocity.dy == 0 && y > stop * 0.4)
        target.rect.origin.y = down ? stop : 0
    }
}

struct WatchlistVerdict: View {
    let stocks: [String: DanishStock]
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared
    @State private var holdings = Holdings.shared
    @Environment(MarketDesk.self) private var desk
    @Environment(\.locale) private var locale

    var body: some View {
        let changes = watchlist.companies.compactMap { company -> Double? in
            guard let slug = company.slug else { return nil }
            return stocks[slug]?.priceData?.diff1dPercentage ?? radar.details[slug]?.defaultInstrument?.priceData?.diff1dPercentage
        }
        let positions = holdings.positions(stocks: stocks, details: radar.details)
        if let summary = Holdings.summary(positions) {
            PortfolioCard(positions: positions, summary: summary, index: desk.indexes.first { $0.symbol == "OMXC25" }?.priceData?.diff1dprc, names: Dictionary(watchlist.companies.compactMap { company in company.slug.map { ($0, company.name) } }, uniquingKeysWith: { first, _ in first }))
        } else if changes.count >= 2 {
            let up = changes.filter { $0 > 0 }.count
            let down = changes.filter { $0 < 0 }.count
            let average = changes.reduce(0, +) / Double(changes.count)
            let index = desk.indexes.first { $0.symbol == "OMXC25" }?.priceData?.diff1dprc
            LazyVGrid(columns: Browse.columns, spacing: 12) {
                FactTile(title: Text("Your stocks on average"), symbol: "square.stack.3d.up") {
                    figure(percent(average), value: average)
                } detail: {
                    HStack(spacing: 6) {
                        MiniBreadth(up: up, flat: changes.count - up - down, down: down)
                        Text("\(up) up, \(down) down")
                    }
                }
                if let index {
                    let gap = average - index
                    FactTile(title: Text("Against C25"), symbol: "chart.xyaxis.line") {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            figure(gap.formatted(.number.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale)), value: gap)
                            Text("pp")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    } detail: {
                        HStack(spacing: 4) {
                            Text(verbatim: "C25")
                            Text(verbatim: percent(index))
                                .fontWeight(.semibold)
                                .foregroundStyle(tint(index))
                        }
                    }
                }
            }
        }
    }

    private func percent(_ value: Double) -> String {
        (value / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale))
    }

    private func tint(_ value: Double) -> Color {
        value > 0 ? .green : value < 0 ? .red : .primary
    }

    private func figure(_ text: String, value: Double) -> some View {
        Text(verbatim: text)
            .font(.system(.title2, design: .rounded).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(tint(value))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

private struct MiniBreadth: View {
    let up: Int
    let flat: Int
    let down: Int

    var body: some View {
        let total = CGFloat(max(up + flat + down, 1))
        let segments = [(count: up, style: AnyShapeStyle(.green)), (count: flat, style: AnyShapeStyle(.quaternary)), (count: down, style: AnyShapeStyle(.red))].filter { $0.count > 0 }
        HStack(spacing: 2) {
            ForEach(segments.indices, id: \.self) { index in
                Capsule()
                    .fill(segments[index].style)
                    .frame(width: max(4, 40 * CGFloat(segments[index].count) / total))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

struct UniverseSection: View {
    @State private var watchlist = Watchlist.shared
    @Environment(MarketDesk.self) private var desk

    private struct Group: Identifiable {
        let sector: String
        let companies: [Company]
        let change: Double?

        var id: String { sector }
    }

    var body: some View {
        let groups = groups()
        if !groups.isEmpty {
            let total = groups.reduce(0) { $0 + $1.companies.count }
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Your stocks by sector")
                BarRows(items: groups) { group in
                    NavigationLink {
                        SectorView(sector: group.sector)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(LocalizedStringKey(group.sector))
                                    .font(.headline)
                                    .lineLimit(1)
                                HStack(spacing: -6) {
                                    ForEach(group.companies.prefix(5)) { company in
                                        CompanyAvatar(company: company, size: 22)
                                            .overlay(Circle().strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 1.5))
                                    }
                                }
                            }
                            Spacer(minLength: 8)
                            if let change = group.change {
                                PercentChange(percent: change)
                                    .font(.subheadline)
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .modifier(DataBar(ratio: Double(group.companies.count) / Double(max(total, 1)), color: .accentColor))
                }
                Text("Your \(total) companies across \(groups.count) sectors. The sector move covers all Danish stocks in the sector.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func groups() -> [Group] {
        let stocks = MediaBarometer.stocks(desk.stocks)
        let sectors = Dictionary(SectorSummary.make(from: desk.stocks).map { ($0.name, $0.change) }, uniquingKeysWith: { first, _ in first })
        var grouped: [String: [Company]] = [:]
        for company in watchlist.companies {
            guard let slug = company.slug, let sector = stocks[slug]?.sector else { continue }
            grouped[sector, default: []].append(company)
        }
        return grouped.map { Group(sector: $0.key, companies: $0.value, change: sectors[$0.key]) }
            .sorted { ($0.companies.count, $1.sector) > ($1.companies.count, $0.sector) }
    }
}
