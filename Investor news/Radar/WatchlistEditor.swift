import SwiftUI

private enum WatchlistOrder: String, CaseIterable, Identifiable {
    case own, name, move, sector

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .own: "Own order"
        case .name: "Name"
        case .move: "Biggest move"
        case .sector: "Sector"
        }
    }
}

struct WatchlistEditor: View {
    private struct Group: Identifiable {
        let title: String?
        let companies: [Company]

        var id: String { title ?? "" }
    }

    @State private var watchlist = Watchlist.shared
    @State private var holdings = Holdings.shared
    @State private var desk = MarketDesk.shared
    @State private var radar = RadarStore.shared
    @State private var editing: Company?
    @State private var isAdding = false
    @State private var query = ""
    @AppStorage("radarEditorOrder") private var order = WatchlistOrder.own
    @Environment(\.locale) private var locale

    var body: some View {
        let L = Localizer(locale: locale)
        let stocks = MediaBarometer.stocks(desk.stocks)
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        let companies = watchlist.companies.filter { trimmed.isEmpty || $0.name.localizedCaseInsensitiveContains(trimmed) }
        let canMove = order == .own && trimmed.isEmpty
        List {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: summary(L))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Menu {
                    Picker(selection: $order) {
                        ForEach(WatchlistOrder.allCases) { option in
                            Text(option.title)
                                .tag(option)
                        }
                    } label: {
                        Text("Sort by")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(order.title)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2.weight(.bold))
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 4, trailing: 20))
            ForEach(grouped(companies, stocks: stocks, L: L)) { group in
                Section {
                    ForEach(group.companies) { company in
                        row(company, stock: company.slug.flatMap { stocks[$0] }, detail: company.slug.flatMap { radar.details[$0] }, L: L)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    withAnimation(.snappy) {
                                        watchlist.toggle(company)
                                    }
                                } label: {
                                    Label("Unfollow", systemImage: "minus.circle")
                                }
                                Button {
                                    editing = company
                                } label: {
                                    Label("Holding", systemImage: "briefcase")
                                }
                                .tint(.blue)
                            }
                            .moveDisabled(!canMove)
                    }
                    .onDelete { offsets in
                        for company in offsets.map({ group.companies[$0] }) {
                            watchlist.toggle(company)
                        }
                    }
                    .onMove { source, destination in
                        guard canMove else { return }
                        watchlist.move(fromOffsets: source, toOffset: destination)
                    }
                } header: {
                    if let title = group.title {
                        Text(verbatim: title)
                    }
                }
            }
        }
        .searchable(text: $query, prompt: Text("Search companies"))
        .overlay {
            if watchlist.companies.isEmpty {
                ContentUnavailableView {
                    Label("No companies yet", systemImage: "dot.radiowaves.left.and.right")
                } description: {
                    Text("Follow companies to build your radar.")
                } actions: {
                    Button {
                        isAdding = true
                    } label: {
                        Text("Add companies")
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if companies.isEmpty {
                ContentUnavailableView.search(text: trimmed)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    isAdding = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("Add companies"))
                EditButton()
            }
        }
        .sheet(item: $editing) { company in
            let quote = Holdings.quote(for: company.slug)
            HoldingSheet(company: company, price: quote?.price, currency: quote?.currency ?? "DKK")
        }
        .sheet(isPresented: $isAdding) {
            CompanyPicker()
        }
        .pageTitle(Text("Your stocks"))
    }

    private func summary(_ L: Localizer) -> String {
        var parts = [L("\(watchlist.companies.count) companies")]
        let held = watchlist.companies.filter { holdings.holding($0.slug) != nil }.count
        if held > 0 {
            parts.append(L("\(held) with holdings"))
        }
        if !watchlist.fromInderes.isEmpty {
            parts.append(L("\(watchlist.fromInderes.count) from Inderes"))
        }
        return parts.joined(separator: ", ")
    }

    private func grouped(_ companies: [Company], stocks: [String: DanishStock], L: Localizer) -> [Group] {
        let byName: (Company, Company) -> Bool = { $0.name.compare($1.name, options: .caseInsensitive, locale: locale) == .orderedAscending }
        func change(_ company: Company) -> Double {
            guard let slug = company.slug else { return 0 }
            return stocks[slug]?.priceData?.diff1dPercentage ?? radar.details[slug]?.defaultInstrument?.priceData?.diff1dPercentage ?? 0
        }
        switch order {
        case .own:
            return [Group(title: nil, companies: companies)]
        case .name:
            return [Group(title: nil, companies: companies.sorted(by: byName))]
        case .move:
            return [Group(title: nil, companies: companies.sorted { abs(change($0)) > abs(change($1)) })]
        case .sector:
            var sectors: [String: [Company]] = [:]
            for company in companies {
                let sector = company.slug.flatMap { stocks[$0]?.sector }.map { L(String.LocalizationValue($0)) } ?? L("Other")
                sectors[sector, default: []].append(company)
            }
            return sectors.keys.sorted { $0.compare($1, locale: locale) == .orderedAscending }.map { Group(title: $0, companies: (sectors[$0] ?? []).sorted(by: byName)) }
        }
    }

    private func row(_ company: Company, stock: DanishStock?, detail: RadarCompany?, L: Localizer) -> some View {
        let change = stock?.priceData?.diff1dPercentage ?? detail?.defaultInstrument?.priceData?.diff1dPercentage
        let price = stock?.priceData?.lastPrice ?? detail?.defaultInstrument?.priceData?.lastPrice
        let currency = stock?.currency ?? detail?.defaultInstrument?.priceData?.tradeCurrency ?? "DKK"
        let holding = holdings.holding(company.slug)
        var notes: [String] = []
        if let sector = stock?.sector {
            notes.append(L(String.LocalizationValue(sector)))
        }
        if company.slug.map(watchlist.fromInderes.contains) == true {
            notes.append(L("From Inderes"))
        }
        return NavigationLink {
            CompanyView(company: company)
        } label: {
            HStack(spacing: 12) {
                CompanyAvatar(company: company, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: company.name)
                        .font(.headline)
                        .lineLimit(1)
                    if !notes.isEmpty {
                        Text(verbatim: notes.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    if let change {
                        PercentChange(percent: change)
                            .font(.subheadline)
                    }
                    if let holding {
                        Text("\(holding.shares.formatted(.number.precision(.fractionLength(0...2)).locale(locale))) shares")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if let price {
                        Text(price.formatted(.currency(code: currency).locale(locale)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
        }
    }
}

extension Company: Identifiable {
    var id: String {
        slug ?? name
    }
}
