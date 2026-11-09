import SwiftUI

@Observable
final class WelcomeData {
    static let shared = WelcomeData()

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
        }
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
        case .radar: RadarScene(step: step)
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
