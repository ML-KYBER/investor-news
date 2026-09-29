import SwiftUI

struct MarketsView: View {
    @State private var search = GlobalSearch()
    @State private var indexes: [MarketIndex] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    let danish = indexes.filter(\.isDanish).prefix(2)
                    if !danish.isEmpty {
                        NavigationLink {
                            IndexesView()
                        } label: {
                            HStack(spacing: 12) {
                                ForEach(danish) { index in
                                    IndexTile(index: index)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    ToolGroup(title: "Stock markets") {
                        ToolRow(title: "Markets", subtitle: "Indices across the Nordic exchanges", systemImage: "chart.bar.fill") {
                            IndexesView()
                        }
                        Divider()
                        ToolRow(title: "Stock calendar", subtitle: "Upcoming reports and company events", systemImage: "calendar") {
                            MarketCalendarView(dividends: false)
                        }
                        Divider()
                        ToolRow(title: "Dividend calendar", subtitle: "Upcoming dividends and payment dates", systemImage: "banknote.fill") {
                            MarketCalendarView(dividends: true)
                        }
                    }

                    ToolGroup(title: "Listed companies") {
                        ToolRow(title: "Listings", subtitle: "New and upcoming listings", systemImage: "storefront.fill") {
                            ListingsView()
                        }
                        Divider()
                        ToolRow(title: "General meetings", subtitle: "Dates, venues and invitations", systemImage: "person.3.fill") {
                            GeneralMeetingsView()
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(Color(.canvas))
            .refreshable {
                await loadIndexes()
            }
            .searchResults(search)
            .pageTitle(Text("Markets"))
            .expandingSearch(text: $search.query, prompt: "Search companies and content")
            .task(id: search.query) {
                await search.update()
            }
            .task {
                if indexes.isEmpty {
                    await loadIndexes()
                }
            }
        }
    }

    private func loadIndexes() async {
        if let indexes = try? await InderesAPI.marketIndexes() {
            self.indexes = indexes
        }
    }
}

private struct ToolGroup<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            VStack(alignment: .leading, spacing: 14) {
                content()
            }
            .panel()
        }
    }
}

private struct ToolRow<Destination: View>: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let systemImage: String
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 44, height: 44)
                    .background(.tint.opacity(0.12), in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct IndexTile: View {
    let index: MarketIndex
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(index.symbol == "OMXC25" ? "C25" : index.name)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let price = index.priceData?.livePrice {
                Text(price.formatted(.number.precision(.fractionLength(2)).locale(locale)))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
            }
            if let change = index.priceData?.diff1dprc {
                PercentChange(percent: change)
                    .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel()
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
