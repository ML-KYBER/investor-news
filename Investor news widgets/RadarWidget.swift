import SwiftUI
import WidgetKit

struct RadarShared: Decodable {
    struct Point: Decodable {
        let label: String
        let text: String
    }

    struct Company: Decodable {
        let name: String
        let slug: String
        let logo: String?
    }

    let title: String
    let headline: String?
    let points: [Point]
    let watch: String?
    let createdAt: Date?
    let companies: [Company]
    let unread: Int?

    static var isLinked: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.io.github.ml-kyber.investornews") != nil
    }

    static func load() -> RadarShared? {
        guard let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.io.github.ml-kyber.investornews"),
              let data = try? Data(contentsOf: folder.appending(path: "radar.json"))
        else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(RadarShared.self, from: data)
    }
}

struct RadarEntry: TimelineEntry {
    struct Mover: Identifiable {
        let slug: String
        let name: String
        let change: Double?
        let logo: UIImage?

        var id: String { slug }
    }

    let date: Date
    let title: String
    let headline: String?
    let points: [RadarShared.Point]
    let movers: [Mover]
    let hasCompanies: Bool
    let up: Int
    let down: Int
    var isLinked = true
    var hasMoves = true
    var unread = 0
}

struct RadarProvider: TimelineProvider {
    func placeholder(in context: Context) -> RadarEntry {
        RadarEntry(
            date: .now,
            title: String(localized: "Morning briefing"),
            headline: "Company rose 2.1 % after results. C25 fell 0.3 %",
            points: [.init(label: "Company", text: "Revenue grew 8 % in the quarter.")],
            movers: (0..<4).map { .init(slug: "\($0)", name: "Company", change: Double($0) - 1.5, logo: nil) },
            hasCompanies: true,
            up: 3,
            down: 1
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (RadarEntry) -> Void) {
        Task {
            completion(await entry().entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RadarEntry>) -> Void) {
        Task {
            let result = await entry()
            completion(Timeline(entries: [result.entry], policy: .after(result.isFresh ? nextRefresh() : .now.addingTimeInterval(300))))
        }
    }

    private func entry() async -> (entry: RadarEntry, isFresh: Bool) {
        guard let shared = RadarShared.load() else {
            return (RadarEntry(date: .now, title: String(localized: "Radar"), headline: nil, points: [], movers: [], hasCompanies: false, up: 0, down: 0, isLinked: RadarShared.isLinked), true)
        }
        let fetched = try? await WidgetAPI.moves(slugs: shared.companies.map(\.slug))
        let moves = fetched?.moves ?? [:]
        let ranked = Array(shared.companies.sorted { abs(moves[$0.slug] ?? 0) > abs(moves[$1.slug] ?? 0) }.prefix(6))
        let logos = await withTaskGroup(of: (String, UIImage?).self) { group in
            for company in ranked {
                group.addTask { (company.slug, await WidgetAPI.image(company.logo, pixels: 66)) }
            }
            var logos: [String: UIImage] = [:]
            for await (slug, image) in group {
                logos[slug] = image
            }
            return logos
        }
        let changes = moves.values
        let entry = RadarEntry(
            date: .now,
            title: shared.title,
            headline: shared.headline,
            points: shared.points,
            movers: ranked.map { .init(slug: $0.slug, name: $0.name, change: moves[$0.slug], logo: logos[$0.slug]) },
            hasCompanies: !shared.companies.isEmpty,
            up: changes.filter { $0 > 0 }.count,
            down: changes.filter { $0 < 0 }.count,
            hasMoves: fetched != nil,
            unread: shared.unread ?? 0
        )
        return (entry, fetched?.isFresh ?? false)
    }

    private func nextRefresh() -> Date {
        let now = Date.now
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: now)
        let trading = !calendar.isDateInWeekend(now) && hour >= 9 && hour < 17
        return now.addingTimeInterval(trading ? 900 : 3600)
    }
}

struct RadarWidgetView: View {
    let entry: RadarEntry
    @Environment(\.widgetFamily) private var family

    private let navy = Color(red: 14 / 255, green: 32 / 255, blue: 64 / 255)

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                small
            case .systemLarge:
                large
            default:
                medium
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(navy, for: .widget)
        .widgetURL(URL(string: "hca://radar"))
    }

    private var header: some View {
        HStack(spacing: 4) {
            Image(systemName: "dot.radiowaves.left.and.right")
            Text(entry.title)
            if entry.unread > 0 {
                Spacer(minLength: 4)
                Text(verbatim: "\(entry.unread)")
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(.white.opacity(0.22), in: .capsule)
                    .accessibilityLabel(Text("\(entry.unread) unread"))
            }
        }
        .font(.caption.weight(.semibold))
        .opacity(0.75)
        .lineLimit(1)
    }

    private var headlineText: String {
        if let headline = entry.headline {
            return headline
        }
        if !entry.isLinked {
            return String(localized: "Open Radar in the app")
        }
        return entry.hasCompanies ? String(localized: "Open the app for today's briefing") : String(localized: "Follow companies in Radar, and the briefing shows up here")
    }

    private var breadth: some View {
        Text("\(entry.up) up, \(entry.down) down")
            .font(.caption2.weight(.semibold))
            .opacity(0.75)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            Text(headlineText)
                .font(.footnote.weight(.semibold))
                .lineLimit(5)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            if entry.hasCompanies && entry.hasMoves {
                breadth
            }
        }
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                header
                Text(headlineText)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(6)
                Spacer(minLength: 0)
            }
            if !entry.movers.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(entry.movers.prefix(4)) { mover in
                        row(mover)
                    }
                    Spacer(minLength: 0)
                }
                .frame(width: 128)
            }
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Text(headlineText)
                .font(.subheadline.weight(.semibold))
                .lineLimit(4)
            ForEach(Array(entry.points.prefix(2).enumerated()), id: \.offset) { _, point in
                Text(verbatim: point.label + ": " + point.text)
                    .font(.caption)
                    .opacity(0.85)
                    .lineLimit(2)
            }
            if !entry.movers.isEmpty {
                Divider()
                    .overlay(.white.opacity(0.25))
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(entry.movers.prefix(6)) { mover in
                        row(mover)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func row(_ mover: RadarEntry.Mover) -> some View {
        HStack(spacing: 8) {
            Group {
                if let logo = mover.logo {
                    Image(uiImage: logo)
                        .resizable()
                        .scaledToFit()
                        .background(.white)
                } else {
                    Text(verbatim: String(mover.name.prefix(1)))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(navy)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.white)
                }
            }
            .frame(width: 22, height: 22)
            .clipShape(.rect(cornerRadius: 5))
            Text(verbatim: mover.name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Spacer(minLength: 4)
            if let change = mover.change {
                Text(verbatim: (change / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(1))))
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(change > 0 ? Color.green.mix(with: .white, by: 0.3) : change < 0 ? Color.red.mix(with: .white, by: 0.35) : .white.opacity(0.7))
            }
        }
    }
}

struct RadarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Radar", provider: RadarProvider()) { entry in
            RadarWidgetView(entry: entry)
        }
        .configurationDisplayName("Radar")
        .description("Your briefing and the companies you follow in Investor news.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
