import SwiftUI

@Observable
final class WelcomeData {
    static let shared = WelcomeData()

    private(set) var report: Report?
    private(set) var presentation: Presentation?
    private(set) var history: [PricePoint] = []
    private var historySlug: String?

    func load(language: String) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await NewsStore.shared.refreshIfStale()
            }
            group.addTask {
                if !(await MarketDesk.shared.hasLoaded) {
                    await MarketDesk.shared.load(language: language)
                }
            }
            group.addTask {
                await PodcastStore.shared.refresh()
            }
            group.addTask {
                await TeamStore.shared.load()
            }
            group.addTask {
                await LiveShows.shared.refresh()
            }
            group.addTask {
                await self.loadHCA()
            }
        }
        await loadHistory()
    }

    private func loadHCA() async {
        if report == nil {
            report = try? await InderesAPI.reports(after: nil).items.first
        }
        if presentation == nil {
            if let upcoming = try? await InderesAPI.presentations(upcoming: true, after: nil).items.first {
                presentation = upcoming
            } else {
                presentation = try? await InderesAPI.presentations(upcoming: false, after: nil).items.first
            }
        }
    }

    private func loadHistory() async {
        guard let slug = featured?.company?.slug, slug != historySlug else { return }
        if let points = try? await InderesAPI.priceHistory(slug), points.count > 1 {
            history = Array(points.suffix(90))
            historySlug = slug
        }
    }

    var comment: Report? {
        NewsStore.shared.comments.items.first { ($0.htmlBody ?? "").count > 200 }
    }

    func stories(stocks: Bool) -> [NewsItem] {
        let hidden = UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? ""
        let visible = NewsItem.visible(NewsStore.shared.items(for: .denmark), hiddenSources: hidden, hiddenTopics: "", stocksOnly: stocks)
        return NewsItem.topStories(visible.filter { !$0.isHCA }, count: 3)
    }

    func storyCount(freeOnly: Bool) -> Int {
        let hidden = UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? ""
        return NewsItem.visible(NewsStore.shared.items(for: .denmark), hiddenSources: hidden, hiddenTopics: "", freeOnly: freeOnly).count
    }

    var c25: MarketIndex? {
        MarketDesk.shared.indexes.first { $0.symbol == "OMXC25" }
    }

    var danish: [DanishStock] {
        Array(MediaBarometer.stocks(MarketDesk.shared.stocks).values).filter { $0.dayChange != nil && $0.company != nil }
    }

    var large: [DanishStock] {
        if let members = MarketDesk.shared.stocks(in: .c25), !members.isEmpty {
            return members.filter { $0.dayChange != nil && $0.company != nil }
        }
        return Array(danish.sorted { ($0.priceData?.marketCap ?? 0) > ($1.priceData?.marketCap ?? 0) }.prefix(25))
    }

    var followed: [DanishStock] {
        let slugs = Set(Watchlist.shared.slugs)
        return danish.filter { slugs.contains($0.company?.slug ?? "") }
    }

    var featured: DanishStock? {
        followed.max { ($0.priceData?.marketCap ?? 0) < ($1.priceData?.marketCap ?? 0) }
            ?? danish.max { ($0.priceData?.marketCap ?? 0) < ($1.priceData?.marketCap ?? 0) }
    }

    var radarCompanies: [Company] {
        let pool = followed.isEmpty ? Array(large.prefix(4)) : Array(followed.prefix(4))
        return pool.compactMap { $0.company?.summary.company }
    }

    var topMover: DanishStock? {
        (followed.isEmpty ? large : followed).max { abs($0.dayChange ?? 0) < abs($1.dayChange ?? 0) }
    }

    func stock(_ slug: String) -> DanishStock? {
        danish.first { $0.company?.slug == slug }
    }

    var mostMentioned: (name: String, count: Int)? {
        let today = NewsStore.shared.danish.filter { Calendar.current.isDateInToday($0.date) }
        var counts: [String: Int] = [:]
        for headline in today {
            for slug in Set(headline.companies) {
                counts[slug, default: 0] += 1
            }
        }
        guard let best = counts.max(by: { $0.value < $1.value }), best.value > 1, let stock = stock(best.key) else { return nil }
        return (stock.title, best.value)
    }
}

struct WelcomeScene: View {
    let page: WelcomePage
    let step: Int

    var body: some View {
        switch page {
        case .welcome: TabsScene(step: step)
        case .news: NewsScene(step: step)
        case .filter: FilterScene(step: step)
        case .play: PlayScene(step: step)
        case .reading: ReadingScene(step: step)
        case .hca: PresentationsScene(step: step)
        case .research: ResearchScene(step: step)
        case .markets: MarketScene(step: step)
        case .live: LiveScene(step: step)
        case .company: CompanyScene(step: step)
        case .radar: RadarScene(step: step)
        case .alerts: AlertsScene(step: step)
        }
    }
}

private func percentText(_ value: Double, locale: Locale, signed: Bool = true) -> String {
    CompanyFormat.percent(value, locale: locale, digits: 1, signed: signed)
}

private func moveText(_ stock: DanishStock, locale: Locale) -> Text {
    let change = stock.dayChange ?? 0
    let amount = percentText(abs(change), locale: locale, signed: false)
    return change >= 0 ? Text("\(stock.title) rose \(amount)") : Text("\(stock.title) fell \(amount)")
}

private func breadthText(_ stocks: [DanishStock]) -> Text? {
    guard !stocks.isEmpty else { return nil }
    let up = stocks.filter { ($0.dayChange ?? 0) > 0 }.count
    let down = stocks.filter { ($0.dayChange ?? 0) < 0 }.count
    let total = stocks.count
    if Double(up) / Double(total) >= 0.6 {
        return Text("Broad rally: \(up) of \(total) stocks up.")
    }
    if Double(down) / Double(total) >= 0.6 {
        return Text("Broad sell-off: \(down) of \(total) stocks down.")
    }
    return Text("Mixed market: \(up) stocks up and \(down) down")
}

private struct Stage<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: 330, maxHeight: 400, alignment: .topLeading)
        .background(Color(.canvas), in: .rect(cornerRadius: 32))
        .clipShape(.rect(cornerRadius: 32))
        .overlay {
            RoundedRectangle(cornerRadius: 32)
                .strokeBorder(.quaternary, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.12), radius: 24, y: 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct Bar: View {
    var width: CGFloat?
    var height: CGFloat = 8
    var style: AnyShapeStyle = AnyShapeStyle(.quaternary)

    var body: some View {
        Capsule()
            .fill(style)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

private struct MockPanel<Content: View>: View {
    var padding: CGFloat = 12
    var spacing: CGFloat = 8
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
    }
}

private struct MockSwitch: View {
    let left: LocalizedStringKey
    let right: LocalizedStringKey
    let rightOn: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(left)
                .foregroundStyle(rightOn ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
            Text(right)
                .foregroundStyle(rightOn ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
        }
        .font(.title3.weight(.bold))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

private struct Outlet: View {
    let name: String
    var width: CGFloat = 34
    var height: CGFloat = 22

    var body: some View {
        let source = name == NewsSource.hca.name ? NewsSource.hca : NewsSource.all.first { $0.name == name }
        LogoTile(logo: source?.logo ?? "", color: source?.color ?? .gray)
            .frame(width: width, height: height)
            .clipShape(.rect(cornerRadius: 6))
    }
}

private struct OutletStrip: View {
    let item: NewsItem

    var body: some View {
        let outlets = item.outlets.isEmpty ? [item.source] : item.outlets
        HStack(spacing: 6) {
            HStack(spacing: -8) {
                ForEach(Array(outlets.prefix(3).enumerated()), id: \.offset) { _, outlet in
                    Outlet(name: outlet)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 1.5)
                        }
                }
            }
            Text(verbatim: outlets.count > 1 ? outlets.prefix(2).joined(separator: ", ") + (outlets.count > 2 ? " +\(outlets.count - 2)" : "") : item.source)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

private struct StoryRow: View {
    let item: NewsItem
    var change: Double?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Outlet(name: item.source)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
                Text(verbatim: item.source)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let change {
                SmallPill(percent: change)
            }
        }
    }
}

private struct SmallPill: View {
    let percent: Double
    @Environment(\.locale) private var locale

    var body: some View {
        Text(verbatim: percentText(percent, locale: locale))
            .font(.caption2.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(percent >= 0 ? Color.green : Color.red, in: .capsule)
    }
}

private struct PlaceholderRow: View {
    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 6)
                .fill(.quaternary)
                .frame(width: 34, height: 22)
            VStack(alignment: .leading, spacing: 6) {
                Bar()
                Bar(width: 90, height: 6)
            }
        }
    }
}

private struct MockTabBar: View {
    var selected: Int?

    private static let tabs: [(String, LocalizedStringKey)] = [
        ("newspaper", "News"),
        ("play.rectangle.on.rectangle", "HCA"),
        ("chart.line.uptrend.xyaxis", "The market"),
        ("dot.radiowaves.left.and.right", "Radar"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(Self.tabs.enumerated()), id: \.offset) { index, tab in
                VStack(spacing: 3) {
                    Image(systemName: tab.0)
                        .font(.system(size: 16, weight: .semibold))
                    Text(tab.1)
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(index == selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background {
                    if index == selected {
                        Capsule()
                            .fill(.quaternary.opacity(0.8))
                    }
                }
            }
        }
        .padding(4)
        .glassEffect(.regular, in: .capsule)
    }
}

private struct MiniLine: View {
    let values: [Double]
    var color: Color = .green
    var baseline = true

    var body: some View {
        GeometryReader { proxy in
            let low = values.min() ?? 0
            let high = values.max() ?? 1
            let span = max(high - low, 0.0001)
            let point = { (index: Int, value: Double) -> CGPoint in
                CGPoint(x: proxy.size.width * CGFloat(index) / CGFloat(max(values.count - 1, 1)), y: proxy.size.height * (1 - CGFloat((value - low) / span)) * 0.9 + proxy.size.height * 0.05)
            }
            ZStack {
                if baseline, let first = values.first {
                    Path { path in
                        let y = point(0, first).y
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                    }
                    .stroke(.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                Path { path in
                    for (index, value) in values.enumerated() {
                        if index == 0 {
                            path.move(to: point(index, value))
                        } else {
                            path.addLine(to: point(index, value))
                        }
                    }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
        }
    }

    static let sample: [Double] = [0.45, 0.38, 0.5, 0.42, 0.56, 0.52, 0.64, 0.6, 0.7, 0.66, 0.78, 0.72, 0.82]
}

private struct TabsScene: View {
    let step: Int

    var body: some View {
        VStack(spacing: 36) {
            RoundedRectangle(cornerRadius: 30)
                .fill(Color(.launchNavy))
                .frame(width: 112, height: 112)
                .overlay {
                    Image(.launchMark)
                        .resizable()
                        .scaledToFit()
                        .padding(28)
                }
                .shadow(color: .black.opacity(0.2), radius: 20, y: 10)
                .scaleEffect(step == 0 ? 0.92 : 1)
            MockTabBar(selected: step % 4)
                .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct NewsScene: View {
    let step: Int
    @State private var data = WelcomeData.shared

    var body: some View {
        let stocks = step % 2 == 1
        let stories = data.stories(stocks: stocks)
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                MockSwitch(left: "News", right: "Stocks", rightOn: stocks)
                if let lead = stories.first {
                    MockPanel {
                        ContentImage(url: lead.imageURL)
                            .frame(maxWidth: .infinity)
                            .frame(height: 92)
                            .clipShape(.rect(cornerRadius: 12))
                        OutletStrip(item: lead)
                        Text(verbatim: lead.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .id(lead.id)
                    .transition(.opacity)
                    MockPanel {
                        ForEach(Array(stories.dropFirst().prefix(2).enumerated()), id: \.offset) { index, item in
                            if index > 0 {
                                Divider()
                            }
                            StoryRow(item: item, change: stocks ? change(for: item) : nil)
                        }
                    }
                    .id(stocks)
                    .transition(.opacity)
                } else {
                    MockPanel {
                        Color.secondary.opacity(0.15)
                            .aspectRatio(16 / 8, contentMode: .fit)
                            .clipShape(.rect(cornerRadius: 12))
                        Bar()
                        Bar(width: 150)
                    }
                    MockPanel {
                        PlaceholderRow()
                        Divider()
                        PlaceholderRow()
                    }
                }
            }
        }
    }

    private func change(for item: NewsItem) -> Double? {
        guard case .external(let headline) = item else { return nil }
        return headline.companies.lazy.compactMap { data.stock($0)?.dayChange }.first
    }
}

private struct FilterScene: View {
    let step: Int
    @State private var data = WelcomeData.shared

    var body: some View {
        let free = step % 2 == 1
        let count = data.storyCount(freeOnly: free)
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                Capsule()
                    .fill(.quaternary)
                    .frame(width: 36, height: 5)
                    .frame(maxWidth: .infinity)
                Text("Filter")
                    .font(.headline)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(Array([NewsTopic.economy, .business, .health, .energy].enumerated()), id: \.offset) { index, topic in
                        let isOn = index < 2
                        HStack(spacing: 6) {
                            Image(systemName: topic.symbol)
                                .font(.footnote.weight(.semibold))
                            Text(topic.title)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                        .padding(10)
                        .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)), in: .rect(cornerRadius: 14))
                    }
                }
                MockPanel {
                    Toggle(isOn: .constant(free)) {
                        Label("Free articles only", systemImage: "lock.open")
                            .font(.subheadline.weight(.semibold))
                    }
                    Divider()
                    HStack(spacing: 8) {
                        Image(systemName: "checklist")
                            .foregroundStyle(.tint)
                        Text("Sources")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                Group {
                    if count > 0 {
                        Text("Show \(count) stories")
                    } else {
                        Text("Show stories")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(.tint, in: .capsule)
            }
        }
    }
}

private struct PlayScene: View {
    let step: Int
    @State private var data = WelcomeData.shared

    var body: some View {
        let phase = step % 3
        let stories = data.stories(stocks: false)
        Stage(padding: 12) {
            ZStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 12) {
                    MockSwitch(left: "News", right: "Stocks", rightOn: false)
                    MockPanel {
                        if stories.isEmpty {
                            PlaceholderRow()
                            Divider()
                            PlaceholderRow()
                        } else {
                            ForEach(Array(stories.prefix(3).enumerated()), id: \.offset) { index, item in
                                if index > 0 {
                                    Divider()
                                }
                                StoryRow(item: item)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(4)
                .opacity(phase == 0 ? 1 : 0.35)
                VStack(spacing: 10) {
                    HStack(alignment: .bottom, spacing: 0) {
                        VStack(spacing: 14) {
                            Image(systemName: "play.fill")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 48, height: 48)
                                .background(.tint, in: .circle)
                            Image(systemName: "chevron.up")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.secondary)
                            Image(systemName: "newspaper")
                                .font(.headline)
                        }
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity)
                        .glassEffect(.regular, in: .capsule)
                        .opacity(phase == 1 ? 1 : 0)
                        .scaleEffect(phase == 1 ? 1 : 0.5, anchor: .bottom)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "hand.point.up.left.fill")
                                .font(.system(size: 30))
                                .foregroundStyle(.primary)
                                .shadow(color: .black.opacity(0.2), radius: 4)
                                .offset(x: 22, y: phase == 1 ? -40 : 20)
                                .opacity(phase == 1 ? 1 : 0)
                        }
                        Color.clear
                            .frame(maxWidth: .infinity)
                        Color.clear
                            .frame(maxWidth: .infinity)
                        Color.clear
                            .frame(maxWidth: .infinity)
                    }
                    .frame(height: 150, alignment: .bottom)
                    MockTabBar(selected: 0)
                }
                if phase == 2 {
                    StoryCard(item: stories.first)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }
}

private struct StoryCard: View {
    let item: NewsItem?
    @Environment(\.locale) private var locale

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let url = item?.imageURL {
                ContentImage(url: url)
            } else {
                LinearGradient(colors: [.indigo, Color(.launchNavy)], startPoint: .top, endPoint: .bottom)
            }
            LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(0..<5) { index in
                        Capsule()
                            .fill(.white.opacity(index == 0 ? 0.9 : 0.3))
                            .frame(height: 3)
                    }
                }
                Spacer()
                if let item {
                    Outlet(name: item.source, width: 44, height: 28)
                    Text(verbatim: item.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(4)
                    Text(verbatim: item.source + ", " + item.date.formatted(.dateTime.hour().minute().locale(locale)))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                } else {
                    Bar(height: 12, style: AnyShapeStyle(.white.opacity(0.9)))
                    Bar(width: 170, height: 12, style: AnyShapeStyle(.white.opacity(0.9)))
                }
            }
            .padding(16)
        }
        .clipShape(.rect(cornerRadius: 22))
    }
}

private struct ReadingScene: View {
    let step: Int
    @State private var data = WelcomeData.shared

    var body: some View {
        let phase = step % 3
        let comment = data.comment
        Stage {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 16) {
                    Image(systemName: "chevron.left")
                    Spacer()
                    Image(systemName: phase >= 1 ? "bookmark.fill" : "bookmark")
                        .foregroundStyle(phase >= 1 ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        .contentTransition(.symbolEffect(.replace))
                        .scaleEffect(phase == 1 ? 1.25 : 1)
                    Image(systemName: "square.and.arrow.up")
                }
                .font(.headline)
                .padding(.horizontal, 4)
                if let comment {
                    HStack(spacing: 6) {
                        Outlet(name: NewsSource.hca.name, width: 30, height: 20)
                        Text(verbatim: (comment.authors ?? []).prefix(2).map(\.name).joined(separator: ", "))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Text(verbatim: comment.title)
                        .font(.headline)
                        .lineLimit(3)
                    Text(bodyText(comment, highlighted: phase == 2))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                        .lineLimit(7)
                } else {
                    Bar(height: 14, style: AnyShapeStyle(.primary.opacity(0.75)))
                    Bar(width: 180, height: 14, style: AnyShapeStyle(.primary.opacity(0.75)))
                    ForEach(0..<5) { index in
                        Bar(width: index == 4 ? 140 : nil, height: 7, style: phase == 2 && (index == 1 || index == 2) ? AnyShapeStyle(Color.yellow.opacity(0.85)) : AnyShapeStyle(.quaternary))
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Image(systemName: "bookmark.fill")
                        .foregroundStyle(.tint)
                    Text("Reading list")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(.green)
                        .opacity(phase >= 1 ? 1 : 0)
                    Text(verbatim: phase >= 1 ? "3" : "2")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                        .frame(minWidth: 22, minHeight: 22)
                        .background(.tint, in: .circle)
                }
                .padding(12)
                .background(Color(.secondarySystemGroupedBackground), in: .capsule)
            }
        }
    }

    private func bodyText(_ report: Report, highlighted: Bool) -> AttributedString {
        let text = String((report.htmlBody ?? "").prefix(1200)).htmlPlainText
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var result = AttributedString(String(text.prefix(420)))
        if highlighted, let end = text.firstIndex(where: { ".!?".contains($0) }) {
            let sentence = String(text[...end])
            if let range = result.range(of: sentence) {
                result[range].backgroundColor = .yellow.opacity(0.55)
                result[range].foregroundColor = .primary
            }
        }
        return result
    }
}

private struct PresentationsScene: View {
    let step: Int
    @State private var data = WelcomeData.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let signedUp = step % 2 == 1
        let presentation = data.presentation
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                MockSwitch(left: "Presentations", right: "Research", rightOn: false)
                ContentImage(url: presentation?.imgUrl)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 16))
                    .overlay(alignment: .topLeading) {
                        Group {
                            if presentation?.isLive == true {
                                LiveBadge()
                            } else if let presentation, Calendar.current.isDateInToday(presentation.liveTime) {
                                TodayBadge()
                            }
                        }
                        .padding(8)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        PlayBadge()
                            .padding(8)
                    }
                if let presentation {
                    HStack(alignment: .top, spacing: 10) {
                        if let company = presentation.company {
                            CompanyAvatar(company: company, size: 34)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: presentation.title)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(2)
                            Text(verbatim: CompanyFormat.when(presentation.liveTime, locale: locale))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Bar(width: 200)
                    Bar(width: 120, height: 6)
                }
                HStack(spacing: 10) {
                    Label(signedUp ? "Signed up" : "Sign up", systemImage: signedUp ? "checkmark" : "person.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(signedUp ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white))
                        .contentTransition(.symbolEffect(.replace))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(signedUp ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.tint), in: .capsule)
                    Label("Remind me", systemImage: signedUp ? "bell.fill" : "bell")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(signedUp ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        .contentTransition(.symbolEffect(.replace))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .glassEffect(.regular, in: .capsule)
                    Spacer(minLength: 0)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
        }
    }
}

private struct ResearchScene: View {
    let step: Int
    @State private var data = WelcomeData.shared
    @State private var team = TeamStore.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let houses = ["HCA", "ABG", "Nordea", "Analyst Group"]
        let analysts = team.people.filter { !$0.coverage.isEmpty }.sorted { $0.coverage.count > $1.coverage.count }.prefix(3)
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                MockSwitch(left: "Presentations", right: "Research", rightOn: true)
                MockPanel {
                    HStack(alignment: .top, spacing: 12) {
                        ContentImage(url: data.report?.imgUrl)
                            .frame(width: 64, height: 86)
                            .clipShape(.rect(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 4) {
                            if let report = data.report {
                                if let company = report.company {
                                    Text(verbatim: company.name)
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.tint)
                                        .lineLimit(1)
                                }
                                Text(verbatim: report.title)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(3)
                            } else {
                                Bar(height: 9, style: AnyShapeStyle(.primary.opacity(0.7)))
                                Bar(width: 110, height: 9, style: AnyShapeStyle(.primary.opacity(0.7)))
                            }
                            HStack(spacing: 4) {
                                Image(systemName: "doc.text")
                                Text("Read report")
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.tint, in: .capsule)
                            .padding(.top, 4)
                        }
                    }
                }
                MockPanel {
                    if analysts.isEmpty {
                        ForEach(0..<3) { index in
                            if index > 0 {
                                Divider()
                            }
                            HStack(spacing: 10) {
                                Image(systemName: "person.crop.circle.fill")
                                    .font(.system(size: 30))
                                    .foregroundStyle(.tint.opacity(0.35))
                                Bar(width: 100, height: 7)
                            }
                        }
                    } else {
                        ForEach(Array(analysts.enumerated()), id: \.offset) { index, person in
                            if index > 0 {
                                Divider()
                            }
                            HStack(spacing: 10) {
                                PersonPhoto(url: person.imgUrl, name: person.name, size: 32)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: person.name)
                                        .font(.caption.weight(.semibold))
                                    Text("Covers \(person.coverage.count) companies")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(index == step % 3 ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                            }
                        }
                    }
                }
                HStack(spacing: 6) {
                    ForEach(Array(houses.enumerated()), id: \.offset) { index, house in
                        Text(verbatim: house)
                            .font(.caption2.weight(.bold))
                            .textCase(.uppercase)
                            .lineLimit(1)
                            .foregroundStyle(index == step % 4 ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.secondary))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(index == step % 4 ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary.opacity(0.7)), in: .capsule)
                    }
                }
            }
        }
    }
}

private struct MarketScene: View {
    let step: Int
    @State private var data = WelcomeData.shared
    @State private var desk = MarketDesk.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let focus = step % 3
        let index = data.c25
        let change = index?.priceData?.diff1dprc ?? 0
        let session = (index?.priceHistory?.data ?? []).map(\.value)
        let large = data.large
        let gainer = large.max { ($0.dayChange ?? 0) < ($1.dayChange ?? 0) }
        let loser = large.min { ($0.dayChange ?? 0) < ($1.dayChange ?? 0) }
        let lines: [(String, Color, Text?)] = [
            ("chart.bar.xaxis", .secondary, breadthText(data.danish)),
            ("arrow.up.right", .green, gainer.map { moveText($0, locale: locale) }),
            ("arrow.down.right", .red, loser.map { moveText($0, locale: locale) }),
        ]
        let groups: [(LocalizedStringKey, [DanishStock])] = [("HCA clients", desk.clients), ("C25", large), ("Your stocks", data.followed)]
        let shown = groups[focus].1.isEmpty ? desk.clients : groups[focus].1
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                MockPanel {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: "C25")
                            .font(.headline)
                        if let value = index?.priceData?.livePrice {
                            Text(verbatim: value.formatted(.number.precision(.fractionLength(2)).locale(locale)))
                                .font(.title2.weight(.bold))
                                .monospacedDigit()
                        }
                        Spacer(minLength: 0)
                        ChangePill(percent: index == nil ? 0.84 : change)
                    }
                    MiniLine(values: session.count > 2 ? session : MiniLine.sample, color: change >= 0 ? .green : .red)
                        .frame(height: 56)
                }
                MockPanel(spacing: 9) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { offset, line in
                        if offset > 0 {
                            Divider()
                        }
                        HStack(spacing: 8) {
                            Image(systemName: line.0)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(line.1)
                                .frame(width: 16)
                            Group {
                                if let text = line.2 {
                                    text
                                        .font(.caption.weight(offset == focus ? .semibold : .regular))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                } else {
                                    Bar(height: 7)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(offset == focus ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                        }
                        .background {
                            if offset == focus {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(.tint.opacity(0.1))
                                    .padding(-5)
                            }
                        }
                    }
                }
                HStack(spacing: 6) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { offset, group in
                        Text(group.0)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .foregroundStyle(offset == focus ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.primary))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(offset == focus ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary.opacity(0.6)), in: .capsule)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(Array(shown.prefix(4).enumerated()), id: \.offset) { _, stock in
                        let move = stock.dayChange ?? 0
                        VStack(spacing: 3) {
                            if let company = stock.company?.summary.company {
                                CompanyAvatar(company: company, size: 22)
                            }
                            Text(verbatim: percentText(move, locale: locale))
                                .font(.caption2.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(move >= 0 ? Color.green : Color.red)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background((move >= 0 ? Color.green : Color.red).opacity(min(0.08 + abs(move) * 0.04, 0.3)), in: .rect(cornerRadius: 10))
                    }
                }
                .id(focus)
                .transition(.opacity)
            }
        }
    }
}

private struct LiveScene: View {
    let step: Int
    @State private var shows = LiveShows.shared
    @State private var podcasts = PodcastStore.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let playing = step % 2 == 1
        let latest = podcasts.latest.prefix(3)
        Stage {
            ZStack(alignment: .bottomTrailing) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Live finance")
                        .font(.headline)
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            LogoTile(logo: "NewsLogoBloomberg", color: Color(red: 0.169, green: 0, blue: 0.843))
                                .aspectRatio(16 / 9, contentMode: .fit)
                                .clipShape(.rect(cornerRadius: 12))
                                .overlay(alignment: .topLeading) {
                                    LiveBadge()
                                        .padding(6)
                                }
                                .overlay {
                                    if playing {
                                        RoundedRectangle(cornerRadius: 12)
                                            .strokeBorder(.tint, lineWidth: 2.5)
                                    }
                                }
                            Text(verbatim: "Bloomberg TV")
                                .font(.caption.weight(.semibold))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Group {
                                if let episode = shows.morgenbors.first, episode.imgUrl != nil {
                                    ContentImage(url: episode.imgUrl)
                                } else {
                                    Color.clear
                                        .overlay {
                                            Image("MorgenborsCover")
                                                .resizable()
                                                .scaledToFill()
                                        }
                                }
                            }
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .clipShape(.rect(cornerRadius: 12))
                            .overlay(alignment: .bottomTrailing) {
                                PlayBadge(size: 22)
                                    .padding(5)
                            }
                            Text(verbatim: "Morgenbørs")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    Text("Podcasts")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    HStack(alignment: .top, spacing: 10) {
                        if latest.isEmpty {
                            ForEach(0..<3) { _ in
                                Color.secondary.opacity(0.15)
                                    .aspectRatio(1, contentMode: .fit)
                                    .clipShape(.rect(cornerRadius: 12))
                            }
                        } else {
                            ForEach(Array(latest), id: \.id) { item in
                                VStack(alignment: .leading, spacing: 4) {
                                    ContentImage(url: podcasts.artwork[item.show.id] ?? item.episode.poster)
                                        .aspectRatio(1, contentMode: .fit)
                                        .clipShape(.rect(cornerRadius: 12))
                                        .overlay(alignment: .bottomTrailing) {
                                            PlayBadge(size: 20)
                                                .padding(4)
                                        }
                                    Text(verbatim: item.show.name)
                                        .font(.caption2.weight(.semibold))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }
                            }
                        }
                    }
                    HStack(spacing: 10) {
                        ToolMock(symbol: "chart.line.text.clipboard", title: "Compare stocks")
                        ToolMock(symbol: "calendar.badge.clock", title: "Results season")
                    }
                }
                if playing {
                    LogoTile(logo: "NewsLogoBloomberg", color: Color(red: 0.169, green: 0, blue: 0.843))
                        .frame(width: 128, height: 72)
                        .clipShape(.rect(cornerRadius: 12))
                        .overlay(alignment: .topLeading) {
                            LiveBadge()
                                .scaleEffect(0.8)
                                .padding(4)
                        }
                        .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
                        .offset(y: -54)
                        .transition(.scale(scale: 0.6, anchor: .bottomTrailing).combined(with: .opacity))
                }
            }
        }
    }
}

private struct ToolMock: View {
    let symbol: String
    let title: LocalizedStringKey

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(.tint, in: .rect(cornerRadius: 7))
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
    }
}

private struct CompanyScene: View {
    let step: Int
    @State private var data = WelcomeData.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let phase = step % 3
        let stock = data.featured
        let values = data.history.map(\.price)
        let points = values.count > 2 ? values : MiniLine.sample
        let from = Int(Double(points.count - 1) * 0.27)
        let to = Int(Double(points.count - 1) * 0.82)
        let measured = points[from] == 0 ? 0 : (points[to] / points[from] - 1) * 100
        let rangeChange = (points.last ?? 0) >= (points.first ?? 0)
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    if let company = stock?.company?.summary.company {
                        CompanyAvatar(company: company, size: 34)
                        Text(verbatim: company.name)
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    } else {
                        Circle()
                            .fill(.quaternary)
                            .frame(width: 34, height: 34)
                        Bar(width: 90, height: 10)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 12) {
                        Image(systemName: "chart.bar.doc.horizontal")
                        Image(systemName: "wrench.and.screwdriver")
                        Image(systemName: "bell.badge")
                            .foregroundStyle(phase == 2 ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                            .symbolEffect(.bounce, value: phase == 2)
                    }
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .glassEffect(.regular, in: .capsule)
                }
                MockPanel {
                    HStack(alignment: .center, spacing: 8) {
                        if let price = stock?.priceData?.lastPrice {
                            Text(verbatim: CompanyFormat.price(price, locale: locale))
                                .font(.title2.weight(.bold))
                                .monospacedDigit()
                            Text(verbatim: stock?.priceData?.tradeCurrency ?? "DKK")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        } else {
                            Bar(width: 100, height: 22, style: AnyShapeStyle(.primary.opacity(0.75)))
                        }
                        ChangePill(percent: stock?.dayChange ?? 2.4)
                            .scaleEffect(0.85)
                        Spacer(minLength: 0)
                        Image(systemName: "wrench.and.screwdriver.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(phase >= 1 ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                            .frame(width: 32, height: 32)
                            .glassEffect(phase >= 1 ? .regular.tint(.accentColor) : .regular, in: .circle)
                    }
                    GeometryReader { proxy in
                        let width = proxy.size.width
                        ZStack(alignment: .topLeading) {
                            MiniLine(values: points, color: rangeChange ? .green : .red, baseline: false)
                            if phase == 2 {
                                ForEach([from, to], id: \.self) { index in
                                    Rectangle()
                                        .fill(.tint)
                                        .frame(width: 1.5)
                                        .offset(x: width * CGFloat(index) / CGFloat(points.count - 1))
                                }
                                Text(verbatim: percentText(measured, locale: locale))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(.tint, in: .capsule)
                                    .offset(x: width * 0.42, y: -4)
                                    .transition(.opacity)
                            }
                        }
                    }
                    .frame(height: 92)
                }
                HStack(spacing: 6) {
                    ForEach(["RSI", "MACD", "MA 50"], id: \.self) { name in
                        Text(verbatim: name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(phase >= 1 ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.secondary))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(phase >= 1 ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary.opacity(0.6)), in: .capsule)
                    }
                }
                .opacity(phase >= 1 ? 1 : 0.4)
                HStack(spacing: 8) {
                    ReturnMock(title: "Today", value: stock?.priceData?.diff1dPercentage)
                    ReturnMock(title: "1 month", value: stock?.priceData?.diff1mPercentage)
                    ReturnMock(title: "1 year", value: stock?.priceData?.diff1yPercentage)
                }
            }
        }
    }
}

private struct ReturnMock: View {
    let title: LocalizedStringKey
    let value: Double?
    @Environment(\.locale) private var locale

    var body: some View {
        let move = value ?? 0
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let value {
                Text(verbatim: percentText(value, locale: locale))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(value >= 0 ? Color.green : Color.red)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else {
                Bar(width: 44, height: 10)
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((move >= 0 ? Color.green : Color.red).opacity(value == nil ? 0.05 : min(0.06 + abs(move) * 0.01, 0.22)), in: .rect(cornerRadius: 12))
    }
}

private struct RadarScene: View {
    let step: Int
    @State private var data = WelcomeData.shared
    @State private var briefings = BriefingStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    var body: some View {
        let companies = data.radarCompanies
        let followed = data.followed.isEmpty ? data.large : data.followed
        let average = followed.isEmpty ? nil : followed.compactMap(\.dayChange).reduce(0, +) / Double(max(followed.count, 1))
        let spots: [(Double, Double)] = [(-56, -34), (40, -54), (62, 22), (-22, 46)]
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                ZStack(alignment: .bottomLeading) {
                    Color(.launchNavy)
                    TimelineView(.animation(paused: reduceMotion)) { context in
                        let angle = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 5) / 5 * 360
                        ZStack {
                            ForEach(1..<4) { ring in
                                Circle()
                                    .stroke(.white.opacity(0.14), lineWidth: 1)
                                    .frame(width: CGFloat(ring) * 64, height: CGFloat(ring) * 64)
                            }
                            Circle()
                                .fill(AngularGradient(colors: [.white.opacity(0.28), .clear, .clear], center: .center, startAngle: .degrees(0), endAngle: .degrees(120)))
                                .frame(width: 192, height: 192)
                                .rotationEffect(.degrees(-angle))
                            ForEach(Array(spots.enumerated()), id: \.offset) { index, spot in
                                Group {
                                    if index < companies.count {
                                        CompanyAvatar(company: companies[index], size: 26)
                                            .padding(2)
                                            .background(.white, in: .rect(cornerRadius: 9))
                                    } else {
                                        Circle()
                                            .fill(.white)
                                            .frame(width: 12, height: 12)
                                    }
                                }
                                .offset(x: spot.0, y: spot.1)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .offset(x: 50, y: -24)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Morning briefing")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.7))
                        Group {
                            if let headline = briefings.briefing?.headline {
                                Text(verbatim: headline)
                            } else if let mover = data.topMover {
                                moveText(mover, locale: locale)
                            } else {
                                Text("Morning briefing")
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(3)
                    }
                    .padding(14)
                }
                .frame(height: 210)
                .clipShape(.rect(cornerRadius: 22))
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Your stocks", systemImage: "star")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if let average {
                            ChangePill(percent: average)
                                .scaleEffect(0.85, anchor: .leading)
                        } else {
                            Bar(width: 60, height: 14)
                        }
                        Text("Today")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: "flame.fill")
                            .font(.headline)
                            .foregroundStyle(.orange)
                            .symbolEffect(.bounce, value: step)
                        if let mentioned = data.mostMentioned {
                            Text(verbatim: mentioned.name)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text("Mentioned in \(mentioned.count) articles today")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        } else {
                            Bar(width: 80, height: 8)
                            Bar(width: 56, height: 6)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
                }
            }
        }
    }
}

private struct AlertsScene: View {
    let step: Int
    @State private var data = WelcomeData.shared
    @State private var shows = LiveShows.shared
    @State private var briefings = BriefingStore.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let shown = step % 4
        let mover = data.topMover
        Stage(padding: 14) {
            ZStack(alignment: .top) {
                LinearGradient(colors: [Color(.launchNavy), .indigo.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                    .clipShape(.rect(cornerRadius: 22))
                VStack(spacing: 10) {
                    Text(verbatim: "07:00")
                        .font(.system(size: 54, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.top, 18)
                        .padding(.bottom, 6)
                    if shown >= 3 {
                        Banner(symbol: "dot.radiowaves.left.and.right", title: Text(verbatim: "Morgenbørs"), message: shows.morgenbors.first.map { Text(verbatim: $0.title) }, isLive: true)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if shown >= 2 {
                        Banner(symbol: "bell.badge.fill", title: Text("Radar"), message: mover.map { moveText($0, locale: locale) })
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if shown >= 1 {
                        Banner(symbol: "sunrise.fill", title: Text("Morning briefing"), message: briefings.briefing.map { Text(verbatim: $0.headline) } ?? breadthText(data.danish))
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
            }
        }
    }
}

private struct Banner: View {
    let symbol: String
    let title: Text
    var message: Text?
    var isLive = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(.launchNavy))
                .frame(width: 34, height: 34)
                .overlay {
                    Image(.launchMark)
                        .resizable()
                        .scaledToFit()
                        .padding(8)
                }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: symbol)
                        .font(.caption.weight(.semibold))
                    title
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if isLive {
                        LiveBadge()
                    }
                }
                if let message {
                    message
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                } else {
                    Bar(height: 6, style: AnyShapeStyle(.primary.opacity(0.3)))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(.regularMaterial, in: .rect(cornerRadius: 18))
    }
}
