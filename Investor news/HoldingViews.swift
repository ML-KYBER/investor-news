import SwiftUI

struct HoldingSheet: View {
    let company: Company
    let price: Double?
    let currency: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var holdings = Holdings.shared
    @State private var shares = ""
    @State private var buyPrice = ""
    @FocusState private var focus: Field?

    private enum Field {
        case shares, price
    }

    private var parsedShares: Double? {
        try? Double(shares.trimmingCharacters(in: .whitespaces), format: .number.locale(locale))
    }

    private var parsedPrice: Double? {
        try? Double(buyPrice.trimmingCharacters(in: .whitespaces), format: .number.locale(locale))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Shares") {
                        TextField("0", text: $shares)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .focused($focus, equals: .shares)
                    }
                    LabeledContent("Buy price") {
                        HStack(spacing: 6) {
                            TextField("Optional", text: $buyPrice)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .focused($focus, equals: .price)
                            Text(verbatim: currency)
                                .foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("Kept on this iPhone only. The buy price is optional and gives the return since you bought.")
                }
                if let count = parsedShares, count > 0, let price {
                    Section {
                        LabeledContent("Worth now") {
                            Text(verbatim: CompanyFormat.money(count * price, currency: currency, locale: locale))
                        }
                        if let bought = parsedPrice, bought > 0 {
                            LabeledContent("Since purchase") {
                                Text(verbatim: CompanyFormat.percent((price / bought - 1) * 100, locale: locale, signed: true))
                                    .foregroundStyle(price >= bought ? .green : .red)
                            }
                        }
                    }
                }
                if holdings.holding(company.slug) != nil {
                    Section {
                        Button("Remove holding", role: .destructive) {
                            if let slug = company.slug {
                                holdings.remove(slug)
                            }
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(company.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .disabled((parsedShares ?? 0) <= 0)
                }
            }
            .onAppear {
                if let holding = holdings.holding(company.slug) {
                    shares = holding.shares.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(locale))
                    buyPrice = holding.buyPrice.map { $0.formatted(.number.precision(.fractionLength(0...4)).grouping(.never).locale(locale)) } ?? ""
                }
                focus = .shares
            }
        }
    }

    private func save() {
        guard let slug = company.slug, let count = parsedShares, count > 0 else { return }
        holdings.set(Holding(slug: slug, shares: count, buyPrice: parsedPrice.flatMap { $0 > 0 ? $0 : nil }, currency: currency))
        if !Watchlist.shared.contains(slug) {
            Watchlist.shared.toggle(company)
        }
        dismiss()
    }
}

struct HoldingRow: View {
    let company: Company
    let price: Double
    let change: Double?
    let currency: String
    @State private var holdings = Holdings.shared
    @State private var isEditing = false
    @Environment(\.locale) private var locale

    var body: some View {
        Button {
            isEditing = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "briefcase")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 3) {
                    if let holding = holdings.holding(company.slug) {
                        let position = Holdings.Position(holding: holding, price: price, change: change)
                        Text("Your holding")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(verbatim: CompanyFormat.money(position.value, currency: currency, locale: locale))
                            .font(.system(.title3, design: .rounded).weight(.bold))
                            .monospacedDigit()
                        HStack(spacing: 6) {
                            Text("\(holding.shares.formatted(.number.precision(.fractionLength(0...2)).locale(locale))) shares")
                            if let day = position.dayChange {
                                Text(verbatim: day.formatted(.currency(code: currency).sign(strategy: .always()).precision(.fractionLength(0)).locale(locale)))
                                    .fontWeight(.semibold)
                                    .foregroundStyle(day > 0 ? .green : day < 0 ? .red : .secondary)
                            }
                            if let back = position.returnPercent {
                                Text("since purchase \(CompanyFormat.percent(back, locale: locale, signed: true))")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    } else {
                        Text("Add your holding")
                            .font(.body.weight(.semibold))
                        Text("Shares and buy price, kept on this iPhone. Gives value, today's change and the return.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isEditing) {
            HoldingSheet(company: company, price: price, currency: currency)
        }
    }
}

struct PortfolioTiles: View {
    let summary: Holdings.Summary
    let index: Double?
    @Environment(\.locale) private var locale

    var body: some View {
        LazyVGrid(columns: Browse.columns, spacing: 12) {
            FactTile(title: Text("Your portfolio"), symbol: "briefcase") {
                Text(verbatim: summary.value.formatted(.currency(code: summary.currency).precision(.fractionLength(0)).locale(locale)))
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } detail: {
                HStack(spacing: 4) {
                    Text(verbatim: summary.dayChange.formatted(.currency(code: summary.currency).sign(strategy: .always()).precision(.fractionLength(0)).locale(locale)))
                        .fontWeight(.semibold)
                        .foregroundStyle(tint(summary.dayChange))
                    if let percent = summary.dayPercent {
                        Text("today (\(self.percent(percent)))")
                    }
                }
            }
            if let index, let percent = summary.dayPercent {
                let gap = percent - index
                FactTile(title: Text("Against C25"), symbol: "chart.xyaxis.line") {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: gap.formatted(.number.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale)))
                            .font(.system(.title2, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(tint(gap))
                        Text("pp")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                } detail: {
                    HStack(spacing: 4) {
                        Text(verbatim: "C25")
                        Text(verbatim: self.percent(index))
                            .fontWeight(.semibold)
                            .foregroundStyle(tint(index))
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
}
