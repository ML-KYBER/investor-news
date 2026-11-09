import SwiftUI
import WidgetKit

struct NextPresentationEntry: TimelineEntry {
    struct Presentation {
        let id: String
        let title: String
        let company: String?
        let start: Date
        let isLive: Bool
        let logo: UIImage?
        let cover: UIImage?

        var url: URL? {
            URL(string: "hca://content/" + id)
        }
    }

    let date: Date
    let presentation: Presentation?

    var isLive: Bool {
        guard let presentation else { return false }
        return presentation.isLive || (presentation.start <= date && date.timeIntervalSince(presentation.start) < 3600)
    }
}

struct NextPresentationProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextPresentationEntry {
        NextPresentationEntry(
            date: .now,
            presentation: .init(id: "", title: "Company – Presentation of the interim report", company: "Company", start: .now.addingTimeInterval(7200), isLive: false, logo: nil, cover: nil)
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (NextPresentationEntry) -> Void) {
        Task {
            completion(await entry()?.entry ?? placeholder(in: context))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextPresentationEntry>) -> Void) {
        Task {
            let now = Date.now
            guard let result = await self.entry() else {
                completion(Timeline(entries: [NextPresentationEntry(date: now, presentation: nil)], policy: .after(now.addingTimeInterval(300))))
                return
            }
            let entry = result.entry
            var entries = [entry]
            var reload = now.addingTimeInterval(!result.isFresh ? 300 : entry.presentation.map { $0.start.timeIntervalSince(now) > 86_400 } == true ? 3600 : 1800)
            if let presentation = entry.presentation, presentation.start > now {
                entries.append(NextPresentationEntry(date: presentation.start, presentation: presentation))
                reload = min(reload, presentation.start.addingTimeInterval(600))
            }
            completion(Timeline(entries: entries, policy: .after(reload)))
        }
    }

    private func entry() async -> (entry: NextPresentationEntry, isFresh: Bool)? {
        guard let lists = try? await WidgetAPI.presentations() else { return nil }
        let live = lists.isFresh ? (lists.recent.first(where: { $0.isLive == true }) ?? lists.upcoming.first(where: { $0.isLive == true })) : nil
        guard let item = live ?? lists.upcoming.first(where: { ($0.liveTime ?? .distantPast) > .now.addingTimeInterval(-3600) }),
              let start = item.liveTime
        else { return (NextPresentationEntry(date: .now, presentation: nil), lists.isFresh) }

        async let logo = WidgetAPI.image(item.company?.squareLogoUrl, pixels: 120)
        async let cover = WidgetAPI.image(item.imgUrl, pixels: 700)
        let presentation = NextPresentationEntry.Presentation(
            id: item.id,
            title: item.title,
            company: item.company?.name,
            start: start,
            isLive: lists.isFresh && item.isLive == true,
            logo: await logo,
            cover: await cover
        )
        return (NextPresentationEntry(date: .now, presentation: presentation), lists.isFresh)
    }
}

struct NextPresentationView: View {
    let entry: NextPresentationEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryInline:
            inline
        case .accessoryRectangular:
            rectangular
        default:
            card
        }
    }

    private var inline: some View {
        Group {
            if let presentation = entry.presentation {
                if entry.isLive {
                    Text("LIVE: \(presentation.company ?? presentation.title)")
                } else {
                    Text("\(presentation.company ?? "HCA") \(presentation.start.formatted(.dateTime.hour().minute()))")
                }
            } else {
                Text("No upcoming presentations")
            }
        }
        .containerBackground(.clear, for: .widget)
        .widgetURL(entry.presentation?.url)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let presentation = entry.presentation {
                status(for: presentation)
                    .font(.caption.weight(.semibold))
                    .widgetAccentable()
                Text(presentation.title)
                    .font(.headline)
                    .lineLimit(2)
            } else {
                Text(verbatim: "HCA")
                    .font(.caption.weight(.semibold))
                    .widgetAccentable()
                Text("No upcoming presentations")
                    .font(.headline)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.clear, for: .widget)
        .widgetURL(entry.presentation?.url)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let presentation = entry.presentation {
                HStack(alignment: .top) {
                    if let logo = presentation.logo {
                        Image(uiImage: logo)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 30, height: 30)
                            .background(.white)
                            .clipShape(.rect(cornerRadius: 7))
                    }
                    Spacer()
                    if entry.isLive {
                        Text("LIVE")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(.red, in: .capsule)
                    }
                }
                Spacer(minLength: 0)
                status(for: presentation)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                Text(presentation.title)
                    .font(family == .systemSmall ? .subheadline.weight(.bold) : .headline)
                    .foregroundStyle(.white)
                    .lineLimit(3)
            } else {
                Text(verbatim: "HC Andersen Capital")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer(minLength: 0)
                Text("No upcoming presentations")
                    .font(.headline)
                    .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(for: .widget) {
            ZStack {
                Color(red: 0.055, green: 0.125, blue: 0.251)
                if let cover = entry.presentation?.cover {
                    Image(uiImage: cover)
                        .resizable()
                        .scaledToFill()
                    LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                }
            }
        }
        .widgetURL(entry.presentation?.url)
    }

    @ViewBuilder
    private func status(for presentation: NextPresentationEntry.Presentation) -> some View {
        if entry.isLive {
            Text("Live now")
        } else if presentation.start.timeIntervalSince(entry.date) < 86_400 {
            Text("Starts in \(Text(presentation.start, style: .relative))")
        } else {
            Text(presentation.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))
        }
    }
}

struct NextPresentationWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextPresentation", provider: NextPresentationProvider()) { entry in
            NextPresentationView(entry: entry)
        }
        .configurationDisplayName("Next presentation")
        .description("The next HC Andersen Capital presentation, with a countdown and live status.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}
