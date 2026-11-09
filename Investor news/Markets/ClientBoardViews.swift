import SwiftUI

struct ClientsPage: View {
    @Environment(MarketDesk.self) private var desk
    @State private var board = ClientHealthStore.shared
    @State private var news = NewsStore.shared
    @State private var order = ClientOrder.attention
    @State private var reporting: ClientHealth?
    @Environment(\.locale) private var locale

    var body: some View {
        let clients = board.clients
        let stale = clients.filter(\.isStale)
        let inMedia = clients.filter { ($0.buzz?.week.count ?? 0) > 0 }
        let reporting7 = clients.filter { $0.reportsSoon != nil }
        let shorted = clients.filter { ($0.short ?? 0) >= 0.5 }
        let attention = clients.flatMap { client in client.attention.map { (client: client, item: $0) } }
        let counts = clients.compactMap { $0.stock.company?.followersCount }.sorted()
        let medianFollowers = counts.isEmpty ? 0 : counts.count % 2 == 1 ? counts[counts.count / 2] : (counts[counts.count / 2 - 1] + counts[counts.count / 2]) / 2
        let followerChanges = clients.compactMap { FollowerHistory.shared.change($0.slug, days: 7) }
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                BreadthBar(stocks: desk.clients, title: "Today")
                if !clients.isEmpty {
                    LazyVGrid(columns: Browse.columns, spacing: 12) {
                        FactTile(title: Text("In the media this week"), symbol: "newspaper") {
                            figure("\(inMedia.count)")
                        } detail: {
                            Text("\(inMedia.reduce(0) { $0 + ($1.buzz?.week.count ?? 0) }) articles")
                        }
                        FactTile(title: Text("Without HCA content for 30 days"), symbol: "clock.badge.exclamationmark") {
                            figure("\(stale.count)", tint: stale.isEmpty ? .primary : .orange)
                        } detail: {
                            Text("of \(clients.count) clients")
                        }
                        FactTile(title: Text("Reporting within 7 days"), symbol: "chart.bar.doc.horizontal") {
                            figure("\(reporting7.count)")
                        } detail: {
                            Text(verbatim: reporting7.prefix(2).map(\.stock.title).joined(separator: ", "))
                                .lineLimit(1)
                        }
                        FactTile(title: Text("Shorted clients"), symbol: "chart.line.downtrend.xyaxis") {
                            figure("\(shorted.count)")
                        } detail: {
                            if let top = shorted.max(by: { ($0.short ?? 0) < ($1.short ?? 0) }), let short = top.short {
                                Text(verbatim: top.stock.title + " " + CompanyFormat.percent(short, locale: locale))
                                    .lineLimit(1)
                            } else {
                                Text("Over 0.5 % of the shares")
                            }
                        }
                        FactTile(title: Text("Followers, median"), symbol: "person.2.fill") {
                            figure(medianFollowers.formatted(.number.locale(locale)))
                        } detail: {
                            if !followerChanges.isEmpty {
                                Text("\(followerChanges.filter { $0 > 0 }.count) of \(followerChanges.count) gained in 7 days")
                            } else if let first = FollowerHistory.shared.firstDay {
                                Text("Tracked since \(Browse.dayInline(first, locale: locale))")
                            }
                        }
                    }
                    if !attention.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionTitle(title: "Needs attention")
                            VStack(spacing: 14) {
                                ForEach(Array(attention.enumerated()), id: \.offset) { index, entry in
                                    if index > 0 {
                                        Divider()
                                    }
                                    AttentionRow(client: entry.client, item: entry.item)
                                }
                            }
                            .panel()
                        }
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "All clients")
                        Picker("Order", selection: $order) {
                            Text("Attention").tag(ClientOrder.attention)
                            Text("Today's move").tag(ClientOrder.change)
                            Text("Followers").tag(ClientOrder.followers)
                            Text("Name").tag(ClientOrder.name)
                        }
                        .pickerStyle(.segmented)
                        VStack(spacing: 14) {
                            ForEach(Array(sorted(clients).enumerated()), id: \.element.id) { index, client in
                                if index > 0 {
                                    Divider()
                                }
                                ClientHealthRow(client: client) {
                                    reporting = client
                                }
                            }
                        }
                        .panel()
                    }
                    Text("Media counts come from your Danish news sources. HCA content is HCA's comments and research mentioning the company in the last 60 days.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                } else if board.isLoading || desk.stocks.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("HCA clients"))
        .refreshable {
            await desk.reloadStocks()
            await board.load(stocks: desk.clients, shorts: desk.shorts, headlines: news.danish, force: true)
        }
        .task(id: desk.clients.count) {
            if desk.stocks.isEmpty {
                await desk.reloadStocks()
            }
            guard !desk.clients.isEmpty else { return }
            await board.load(stocks: desk.clients, shorts: desk.shorts, headlines: news.danish)
        }
        .onChange(of: desk.stocksUpdated) {
            board.rebuild(stocks: desk.clients, shorts: desk.shorts, headlines: news.danish)
        }
        .sheet(item: $reporting) { client in
            ClientReportSheet(client: client)
        }
    }

    private func sorted(_ clients: [ClientHealth]) -> [ClientHealth] {
        switch order {
        case .attention:
            clients.sorted { a, b in
                if a.attention.count != b.attention.count { return a.attention.count > b.attention.count }
                return (a.daysSinceHCA ?? 99) > (b.daysSinceHCA ?? 99)
            }
        case .change:
            clients.sorted { ($0.stock.dayChange ?? -.infinity) > ($1.stock.dayChange ?? -.infinity) }
        case .followers:
            clients.sorted { ($0.stock.company?.followersCount ?? 0) > ($1.stock.company?.followersCount ?? 0) }
        case .name:
            clients.sorted { $0.stock.title.localizedCaseInsensitiveCompare($1.stock.title) == .orderedAscending }
        }
    }

    private func figure(_ text: String, tint: Color = .primary) -> some View {
        Text(verbatim: text)
            .font(.system(.title2, design: .rounded).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(tint)
    }
}

private struct AttentionRow: View {
    let client: ClientHealth
    let item: ClientHealth.Attention
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            CompanyView(company: client.company)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: client.stock.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(text)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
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

    private var symbol: String {
        switch item {
        case .stale: "clock.badge.exclamationmark"
        case .media: "flame"
        case .results: "chart.bar.doc.horizontal"
        }
    }

    private var tint: Color {
        switch item {
        case .stale: .orange
        case .media: .red
        case .results: .accentColor
        }
    }

    private var text: LocalizedStringKey {
        switch item {
        case .stale(let days):
            if let days {
                return "No HCA content for \(days) days"
            }
            return "No HCA content in 60 days"
        case .media(let count):
            return "Unusual media coverage: \(count) articles today"
        case .results(let day):
            if client.isStale {
                return "Reports \(Browse.dayInline(day, locale: locale)), and no recent HCA content"
            }
            return "Reports \(Browse.dayInline(day, locale: locale))"
        }
    }
}

private struct ClientHealthRow: View {
    let client: ClientHealth
    let share: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            NavigationLink {
                CompanyView(company: client.company)
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    CompanyAvatar(company: client.company, size: 40)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: client.stock.title)
                                .font(.headline)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            if let change = client.stock.dayChange {
                                PercentChange(percent: change)
                                    .font(.subheadline)
                            }
                        }
                        HStack(spacing: 10) {
                            if let month = client.stock.priceData?.diff1mPercentage {
                                fact("1M", CompanyFormat.percent(month, locale: locale, signed: true), tint: month >= 0 ? .green : .red)
                            }
                            if let turnover = client.stock.priceData?.dailyTurnover {
                                fact("Oms.", CompanyFormat.compactMoney(turnover, currency: client.stock.currency, locale: locale))
                            }
                            if let short = client.short, short > 0 {
                                fact("Short", CompanyFormat.percent(short, locale: locale))
                            }
                            if let count = client.stock.company?.followersCount {
                                followers(count, change: FollowerHistory.shared.change(client.slug, days: 7))
                            }
                        }
                        HStack(spacing: 10) {
                            if let count = client.buzz?.week.count, count > 0 {
                                Label("\(count) articles this week", systemImage: "newspaper")
                            }
                            if let event = client.nextEvent, let day = event.event.day {
                                Label("\(event.event.title(locale: locale)) \(Browse.dayInline(day, locale: locale))", systemImage: "calendar")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        Group {
                            if let days = client.daysSinceHCA {
                                Label("HCA \(days) days ago", systemImage: "text.bubble")
                            } else {
                                Label("No HCA in 60 days", systemImage: "text.bubble")
                            }
                        }
                        .font(.caption.weight(client.isStale ? .semibold : .regular))
                        .foregroundStyle(client.isStale ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button(action: share) {
                Image(systemName: "square.and.arrow.up")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .background(.tint.opacity(0.12), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Weekly report"))
        }
    }

    private func followers(_ count: Int, change: Int?) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "person.2.fill")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(verbatim: count.formatted(.number.locale(locale)))
                .fontWeight(.semibold)
                .monospacedDigit()
            if let change, change != 0 {
                Text(verbatim: (change > 0 ? "+" : "") + change.formatted(.number.locale(locale)))
                    .monospacedDigit()
                    .foregroundStyle(change > 0 ? .green : .red)
            }
        }
        .font(.caption)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(count) followers on Inderes"))
    }

    private func fact(_ label: String, _ value: String, tint: Color = .primary) -> some View {
        HStack(spacing: 3) {
            Text(verbatim: label)
                .foregroundStyle(.secondary)
            Text(verbatim: value)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(tint)
        }
        .font(.caption)
        .lineLimit(1)
    }
}

struct ClientReportSheet: View {
    let client: ClientHealth
    @State private var week: ClientWeek?
    @State private var image: UIImage?
    @State private var board = ClientHealthStore.shared
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let week {
                        ClientReportCard(client: client, week: week)
                            .environment(\.locale, locale)
                            .clipShape(.rect(cornerRadius: 16))
                            .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
                    } else {
                        ProgressView("Building the report")
                            .padding(.vertical, 60)
                    }
                }
                .padding()
            }
            .background(Color(.canvas))
            .navigationTitle("Weekly report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let image {
                        ShareLink(item: Image(uiImage: image), preview: SharePreview(client.stock.title, image: Image(uiImage: image))) {
                            Label("Share the report", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.glassProminent)
                    }
                }
            }
        }
        .task {
            let language = locale.language.languageCode?.identifier ?? "da"
            let loaded = await ClientWeek.load(client: client, board: board, language: language)
            week = loaded
            let renderer = ImageRenderer(content: ClientReportCard(client: client, week: loaded).environment(\.locale, locale).frame(width: 390))
            renderer.scale = 3
            image = renderer.uiImage
        }
    }
}

struct ClientReportCard: View {
    let client: ClientHealth
    let week: ClientWeek
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Weekly report")
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.white.opacity(0.75))
                    Text(verbatim: client.stock.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                    Text("Week \(Calendar.current.component(.weekOfYear, from: week.to)), \(range)")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer(minLength: 8)
                CompanyAvatar(company: client.company, size: 48)
            }
            .padding(20)
            .background(Color.accentColor)
            VStack(alignment: .leading, spacing: 18) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    tile("Price, this week", week.weekChange.map { CompanyFormat.percent($0, locale: locale, signed: true) }, tint: tint(week.weekChange))
                    tile("Against C25", zip(week.weekChange, week.indexChange).map { ($0 - $1).formatted(.number.sign(strategy: .always()).precision(.fractionLength(1)).locale(locale)) + " pp" }, tint: tint(zip(week.weekChange, week.indexChange).map { $0 - $1 }))
                    tile("Turnover per day", client.stock.priceData?.dailyTurnover.map { CompanyFormat.compactMoney($0, currency: client.stock.currency, locale: locale) })
                    tile("Short interest", client.short.map { CompanyFormat.percent($0, locale: locale) })
                }
                section("Announcements", symbol: "megaphone.fill", empty: week.announcements.isEmpty) {
                    ForEach(week.announcements.prefix(3)) { report in
                        line(report.createdAt.formatted(.dateTime.day().month(.abbreviated).locale(locale)), report.title)
                    }
                }
                section("Media", symbol: "newspaper", empty: week.headlines.isEmpty) {
                    Text("\(week.headlines.count) articles in \(Set(week.headlines.map(\.source)).count) outlets")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(week.headlines.prefix(3)) { headline in
                        line(headline.source, headline.title)
                    }
                }
                section("From HCA", symbol: "text.bubble", empty: week.posts.isEmpty) {
                    ForEach(week.posts.prefix(3)) { post in
                        line(post.createdAt.formatted(.dateTime.day().month(.abbreviated).locale(locale)), post.title)
                    }
                }
                section("Upcoming", symbol: "calendar", empty: week.events.isEmpty) {
                    ForEach(week.events) { event in
                        if let day = event.event.day {
                            line(day.formatted(.dateTime.day().month(.abbreviated).locale(locale)), event.event.title(locale: locale))
                        }
                    }
                }
                HStack {
                    Text(verbatim: "HC Andersen Capital")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text(verbatim: "hcandersencapital.dk")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 4)
            }
            .padding(20)
        }
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }

    private var range: String {
        week.from.formatted(.dateTime.day().month(.wide).locale(locale)) + " " + String(localized: "to", locale: locale) + " " + week.to.formatted(.dateTime.day().month(.wide).year().locale(locale))
    }

    private func zip(_ a: Double?, _ b: Double?) -> (Double, Double)? {
        guard let a, let b else { return nil }
        return (a, b)
    }

    private func tint(_ value: Double?) -> Color {
        guard let value else { return .primary }
        return value > 0 ? .green : value < 0 ? .red : .primary
    }

    private func tile(_ title: LocalizedStringKey, _ value: String?, tint: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(verbatim: value ?? "-")
                .font(.system(.title3, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(value == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(tint))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(white: 0.96), in: .rect(cornerRadius: 12))
    }

    private func section<Content: View>(_ title: LocalizedStringKey, symbol: String, empty: Bool, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.accentColor)
            if empty {
                Text("Nothing this week")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                content()
            }
        }
    }

    private func line(_ caption: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(verbatim: caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .leading)
            Text(verbatim: text)
                .font(.caption)
                .lineLimit(2)
        }
    }
}
