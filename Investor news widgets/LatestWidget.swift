import SwiftUI
import WidgetKit

struct LatestEntry: TimelineEntry {
    struct Item: Identifiable {
        enum Kind {
            case comment
            case report
            case morgenbors
            case video
        }

        let id: String
        let kind: Kind
        let title: String
        let date: Date
        let logo: UIImage?

        var url: URL? {
            URL(string: "hca://content/" + id)
        }
    }

    let date: Date
    let items: [Item]
}

struct LatestProvider: TimelineProvider {
    func placeholder(in context: Context) -> LatestEntry {
        LatestEntry(date: .now, items: (0..<6).map { index in
            .init(id: "\(index)", kind: .comment, title: "Company: Headline for the latest analyst comment", date: .now, logo: nil)
        })
    }

    func getSnapshot(in context: Context, completion: @escaping (LatestEntry) -> Void) {
        Task {
            completion(await entry()?.entry ?? placeholder(in: context))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LatestEntry>) -> Void) {
        Task {
            let result = await self.entry()
            let entry = result?.entry ?? LatestEntry(date: .now, items: [])
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(result?.isFresh == true ? 900 : 300))))
        }
    }

    private func entry() async -> (entry: LatestEntry, isFresh: Bool)? {
        guard let latest = try? await WidgetAPI.latest() else { return nil }
        let recent = Array(latest.items.prefix(6))
        let logos = await withTaskGroup(of: (Int, UIImage?).self) { group in
            for (index, item) in recent.enumerated() where item.typename != "Video" {
                group.addTask { (index, await WidgetAPI.image(item.company?.squareLogoUrl, pixels: 96)) }
            }
            var logos: [Int: UIImage] = [:]
            for await (index, image) in group {
                logos[index] = image
            }
            return logos
        }
        let entry = LatestEntry(date: .now, items: recent.enumerated().map { index, item in
            let kind: LatestEntry.Item.Kind = switch item.typename {
            case "AnalystComment": .comment
            case "Video": item.title.localizedCaseInsensitiveContains("Morgenbørs") ? .morgenbors : .video
            default: .report
            }
            return .init(id: item.id, kind: kind, title: item.title, date: item.createdAt ?? .now, logo: logos[index])
        })
        return (entry, latest.isFresh)
    }
}

struct LatestView: View {
    let entry: LatestEntry
    @Environment(\.widgetFamily) private var family

    private var count: Int {
        family == .systemLarge ? 6 : 3
    }

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemLarge ? 12 : 8) {
            Text("Latest from HCA")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tint)
            if entry.items.isEmpty {
                Spacer()
                Text("Nothing published yet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ForEach(entry.items.prefix(count)) { item in
                    Link(destination: item.url ?? URL(string: "hca://today")!) {
                        row(item)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(Color("Canvas"), for: .widget)
    }

    private func row(_ item: LatestEntry.Item) -> some View {
        HStack(spacing: 10) {
            Group {
                if let logo = item.logo {
                    Image(uiImage: logo)
                        .resizable()
                        .scaledToFit()
                        .background(.white)
                } else if item.kind == .morgenbors {
                    Image("MorgenborsCover")
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: item.kind == .video ? "mic.fill" : "doc.text.fill")
                        .font(.caption)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.accentColor)
                }
            }
            .frame(width: 30, height: 30)
            .clipShape(.rect(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(.black.opacity(0.08))
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "\(kindTitle(item.kind)), \(time(item.date))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(item.title)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(family == .systemLarge ? 2 : 1)
            }
        }
    }

    private func kindTitle(_ kind: LatestEntry.Item.Kind) -> String {
        switch kind {
        case .comment: String(localized: "News")
        case .report: String(localized: "Research")
        case .morgenbors: String(localized: "Morgenbørs")
        case .video: String(localized: "Video")
        }
    }

    private func time(_ date: Date) -> String {
        Calendar.current.isDateInToday(date)
            ? date.formatted(.dateTime.hour().minute())
            : date.formatted(.dateTime.day().month(.abbreviated))
    }
}

struct LatestWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Latest", provider: LatestProvider()) { entry in
            LatestView(entry: entry)
        }
        .configurationDisplayName("Latest from HCA")
        .description("The newest news, research and Morgenbørs from HC Andersen Capital.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
