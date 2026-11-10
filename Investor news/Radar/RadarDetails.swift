import SwiftUI

struct InsiderTradePage: View {
    let company: Company
    let trade: InsiderTrade
    @State private var radar = RadarStore.shared
    @State private var loaded: [Announcement] = []
    @State private var hasLoaded = false
    @Environment(\.locale) private var locale

    private var detail: RadarCompany? {
        company.slug.flatMap { radar.details[$0] }
    }

    private var filings: [Announcement] {
        guard let day = trade.day else { return [] }
        let end = day.addingTimeInterval(8 * 86_400)
        let language = locale.language.languageCode?.identifier ?? "da"
        return ((detail?.announcements ?? []) + loaded)
            .preferring(language)
            .filter { $0.kind == .managers && $0.report.createdAt >= day && $0.report.createdAt < end }
            .sorted { $0.report.createdAt < $1.report.createdAt }
    }

    private func names(_ announcement: Announcement) -> Bool {
        let words = (trade.insider ?? "").lowercased().split(separator: " ").filter { $0.count > 2 }
        guard !words.isEmpty, let body = announcement.report.htmlBody?.lowercased() else { return false }
        return words.allSatisfy { body.contains($0) }
    }

    var body: some View {
        let L = Localizer(locale: locale)
        let color: Color = trade.isBuy ? .green : trade.isSell ? .red : .secondary
        let currency = detail?.defaultInstrument?.priceData?.tradeCurrency ?? "DKK"
        let filings = filings
        let matches = filings.filter { names($0) }
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                CompanyContextHeader(company: company)
                VStack(alignment: .leading, spacing: 6) {
                    Text(trade.kind)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(color)
                    Text(verbatim: (trade.insider ?? "").capitalized(with: locale))
                        .font(.title2.weight(.bold))
                    if let role = trade.role {
                        Text(role)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .panel()
                LazyVGrid(columns: Browse.columns, spacing: 12) {
                    if let volume = trade.volume {
                        FactTile(title: Text("Shares"), symbol: "number") {
                            figure(L.number(volume), color: .primary)
                        } detail: {
                            Text(trade.kind)
                        }
                    }
                    if let price = trade.price, price > 0 {
                        FactTile(title: Text("Price"), symbol: "tag") {
                            figure(CompanyFormat.price(price, locale: locale), color: .primary)
                        } detail: {
                            Text(verbatim: currency + " " + L.lowered(L("Per share")))
                        }
                    }
                    if let value = trade.value {
                        FactTile(title: Text("Value"), symbol: "banknote") {
                            figure(L.money(value, currency: currency), color: color == .secondary ? .primary : color)
                        } detail: {
                            EmptyView()
                        }
                    }
                    if let day = trade.day {
                        FactTile(title: Text("Trade date"), symbol: "calendar") {
                            figure(L.shortDate(day), color: .primary)
                        } detail: {
                            Text(verbatim: Browse.sentence(day.formatted(.dateTime.weekday(.wide).locale(locale)) + " " + day.formatted(.dateTime.year().locale(locale)), locale: locale))
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "Company announcement")
                    if !filings.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            DividedRows(items: matches.isEmpty ? Array(filings.prefix(3)) : matches) { announcement in
                                PeriodAnnouncementLine(announcement: announcement)
                            }
                            if matches.isEmpty {
                                Text("Reported in the days after the trade.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .panel()
                    } else if hasLoaded {
                        Text("No announcement about this trade was found among the company's latest announcements.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .panel()
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 60)
                            .panel()
                    }
                }
                VStack(spacing: 14) {
                    link(Text("All insider trades"), symbol: "person.badge.key") {
                        InsiderTradesView(company: company, trades: detail?.insiderTrades ?? [trade])
                    }
                    Divider()
                    link(Text("Company page"), symbol: "building.2") {
                        CompanyView(company: company)
                    }
                }
                .panel()
                Text("Source: Inderes. The date is the trade date, not the reporting date.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Insider trade"))
        .onAppear {
            RadarInbox.shared.markRead([RadarEvent.insiderKey(trade.id)])
        }
        .task {
            guard !hasLoaded, let slug = company.slug else { return }
            let language = locale.language.languageCode?.identifier ?? "da"
            if let page = try? await InderesAPI.companyAnnouncements(slug, language: language, after: nil) {
                loaded = page.items
            }
            hasLoaded = true
        }
    }

    private func figure(_ text: String, color: Color) -> some View {
        Text(verbatim: text)
            .font(.system(.title2, design: .rounded).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private func link<Destination: View>(_ title: Text, symbol: String, @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 28)
                title
                    .font(.subheadline.weight(.semibold))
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
