import SwiftUI

struct RadarView: View {
    @State private var watchlist = Watchlist.shared
    @State private var desk = MarketDesk.shared
    @State private var news = NewsStore.shared
    @State private var radar = RadarStore.shared
    @State private var isAdding = false
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase

    private var language: String {
        locale.language.languageCode?.identifier ?? "da"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                    VStack(spacing: 0) {
                        RadarPane()
                            .containerRelativeFrame(.vertical) { length, _ in
                            length - 24
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 12)
                        LazyVStack(alignment: .leading, spacing: 36) {
                            if !watchlist.companies.isEmpty {
                                WatchlistSection()
                                UniverseSection()
                                RadarFeedSection()
                                RadarUpcomingSection()
                            }
                            RadarAlertsCard()
                        }
                        .padding(.horizontal)
                        .padding(.top, 12)
                        .padding(.bottom, 12)
                }
            }
            .scrollTargetBehavior(PaneSnap())
            .background(Color(.canvas))
            .refreshable {
                await refresh(force: true)
            }
            .pageTitle(Text(verbatim: "Radar"))
            .searchPage {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isAdding = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(Text("Add companies"))
                }
            }
            .task(id: watchlist.slugs) {
                await refresh(force: false)
            }
            .task(id: scenePhase != .background) {
                guard scenePhase != .background else { return }
                if desk.hasLoaded, Date.now.timeIntervalSince(desk.stocksUpdated ?? .distantPast) >= 60 {
                    await desk.refreshLive(language: language)
                }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    if !Task.isCancelled {
                        await desk.refreshLive(language: language)
                    }
                }
            }
            .sheet(isPresented: $isAdding) {
                CompanyPicker()
            }
        }
        .environment(desk)
    }

    private func refresh(force: Bool) async {
        async let deskLoad: Void = loadDesk(force: force)
        async let newsLoad: Void = loadNews(force: force)
        async let radarLoad: Void = loadRadar(force: force)
        async let inderesSync: Void = syncInderes(force: force)
        _ = await (deskLoad, newsLoad, radarLoad, inderesSync)
    }

    private func syncInderes(force: Bool) async {
        if force {
            await InderesAccount.shared.sync()
        } else {
            await InderesAccount.shared.syncIfStale()
        }
    }

    private func loadDesk(force: Bool) async {
        if !desk.hasLoaded {
            await desk.load(language: language)
        } else if force {
            await desk.refreshLive(language: language)
        }
    }

    private func loadNews(force: Bool) async {
        if force {
            await news.refresh(country: .denmark, hiddenSources: UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? "")
        } else {
            await news.refreshIfStale()
        }
    }

    private func loadRadar(force: Bool) async {
        if force {
            await radar.load(watchlist.slugs)
        } else {
            await radar.loadIfStale(watchlist.slugs)
        }
    }
}

struct FollowInvite: View {
    let find: () -> Void
    let logIn: () -> Void
    @Environment(MarketDesk.self) private var desk
    @State private var inderes = InderesAccount.shared

    var body: some View {
        let companies = MediaBarometer.stocks(desk.stocks).values
            .sorted { ($0.priceData?.marketCap ?? 0) > ($1.priceData?.marketCap ?? 0) }
            .compactMap { $0.company?.summary.company }
            .prefix(RadarScope.spots.count)
        VStack(alignment: .leading, spacing: 0) {
            RadarScope(companies: Array(companies))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text("Build your radar")
                    .font(.largeTitle.weight(.bold))
                Text("Follow the companies you care about, and the briefing gathers their moves, announcements, media coverage and HCA's analyses every day.")
                    .font(.title3)
                    .opacity(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 16)
            VStack(spacing: 12) {
                Button(action: find) {
                    Label("Find companies", systemImage: "magnifyingglass")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(Color.accentColor)
                        .background(.white, in: .capsule)
                }
                .buttonStyle(.plain)
                if !inderes.isLoggedIn {
                    Button(action: logIn) {
                        Label("Log in with Inderes", systemImage: "person.crop.circle.badge.checkmark")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(.white.opacity(0.16), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .disabled(true)
                    .opacity(0.5)
                    Text("Coming soon. The companies you follow on Inderes will join your radar.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .opacity(0.7)
                } else if let problem = inderes.problem {
                    Text(problem.message)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .opacity(0.7)
                } else if inderes.isSyncing {
                    ProgressView()
                        .tint(.white)
                } else if inderes.following.isEmpty {
                    Text("You don't follow any companies on Inderes yet.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .opacity(0.7)
                }
            }
            .padding(.top, 24)
        }
    }
}

private struct RadarScope: View {
    static let spots: [(ring: Double, angle: Double)] = [(1, 205), (0.68, 320), (1, 40), (0.36, 120), (0.68, 250), (1, 150), (0.68, 15), (1, 280)]
    let companies: [Company]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        let moving = !reduceMotion
        TimelineView(.animation(paused: !moving)) { timeline in
            let sweep = moving ? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 5) / 5 * 360 : 0
            GeometryReader { proxy in
                let size = proxy.size
                let radius = max(min(size.width, size.height) / 2 - 26, 40)
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let beamEnd = Self.point(center, radius, sweep)
                ZStack {
                    Canvas { context, _ in
                        for ring in [0.36, 0.68, 1] {
                            let r = radius * ring
                            context.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.14)), lineWidth: 1)
                        }
                        if moving {
                            var wedge = Path()
                            wedge.move(to: center)
                            wedge.addArc(center: center, radius: radius, startAngle: .degrees(sweep - 90), endAngle: .degrees(sweep), clockwise: false)
                            wedge.closeSubpath()
                            context.fill(wedge, with: .conicGradient(Gradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.2), location: 0.25)]), center: center, angle: .degrees(sweep - 90)))
                            var beam = Path()
                            beam.move(to: center)
                            beam.addLine(to: beamEnd)
                            context.stroke(beam, with: .color(.white.opacity(0.5)), lineWidth: 1.5)
                        }
                        context.fill(Path(ellipseIn: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10)), with: .color(.white))
                    }
                    ForEach(Array(companies.enumerated()), id: \.element.id) { index, company in
                        let spot = Self.spots[index]
                        let glow = moving ? max(0, 1 - (sweep - spot.angle + 360).truncatingRemainder(dividingBy: 360) / 140) : 1
                        CompanyAvatar(company: company, size: 44)
                            .shadow(color: .white.opacity(0.4 * glow), radius: 12 * glow)
                            .scaleEffect(1 + 0.08 * glow)
                            .opacity(0.55 + 0.45 * glow)
                            .scaleEffect(appeared ? 1 : 0.3)
                            .opacity(appeared ? 1 : 0)
                            .animation(.spring(duration: 0.6, bounce: 0.35).delay(0.1 + Double(index) * 0.07), value: appeared)
                            .position(Self.point(center, radius * spot.ring, spot.angle))
                    }
                }
            }
        }
        .task(id: companies.isEmpty) {
            if !companies.isEmpty {
                appeared = true
            }
        }
    }

    nonisolated private static func point(_ center: CGPoint, _ radius: Double, _ degrees: Double) -> CGPoint {
        let angle = degrees * .pi / 180
        return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }
}

private struct WatchlistSection: View {
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared
    @State private var inderes = InderesAccount.shared
    @Environment(MarketDesk.self) private var desk

    var body: some View {
        let stocks = MediaBarometer.stocks(desk.stocks)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your stocks")
                    .font(.title3.weight(.bold))
                Spacer()
                NavigationLink {
                    WatchlistEditor()
                } label: {
                    Text("Edit")
                        .font(.subheadline.weight(.semibold))
                }
            }
            .padding(.horizontal, 4)
            WatchlistVerdict(stocks: stocks)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(watchlist.companies.enumerated()), id: \.element.id) { index, company in
                    if index > 0 {
                        Divider()
                    }
                    RadarStockRow(company: company, stock: company.slug.flatMap { stocks[$0] }, detail: company.slug.flatMap { radar.details[$0] })
                }
            }
            .panel()
            if inderes.isLoggedIn {
                Text("Companies you follow on Inderes join your radar automatically.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }
}

private struct RadarStockRow: View {
    let company: Company
    let stock: DanishStock?
    let detail: RadarCompany?
    @Environment(\.locale) private var locale
    @Environment(MarketDesk.self) private var desk
    @State private var news = NewsStore.shared

    var body: some View {
        let change = stock?.priceData?.diff1dPercentage ?? detail?.defaultInstrument?.priceData?.diff1dPercentage
        let price = stock?.priceData?.lastPrice ?? detail?.defaultInstrument?.priceData?.lastPrice
        let currency = stock?.currency ?? detail?.defaultInstrument?.priceData?.tradeCurrency ?? "DKK"
        let reason = company.slug.flatMap { slug in
            MoveExplanation.make(slug: slug, change: change, sector: stock?.sector, announcements: detail?.announcements ?? [], desk: desk, news: news, language: locale.language.languageCode?.identifier ?? "da").reason
        }
        NavigationLink {
            CompanyView(company: company)
        } label: {
            HStack(spacing: 12) {
                CompanyAvatar(company: company, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: company.name)
                        .font(.headline)
                        .lineLimit(1)
                    if let reason {
                        MoveHint(reason: reason)
                    } else if let price {
                        Text(price.formatted(.currency(code: currency).locale(locale)))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    if let change {
                        PercentChange(percent: change)
                            .font(.subheadline)
                    }
                    if reason != nil, let price {
                        Text(price.formatted(.currency(code: currency).locale(locale)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
