import Charts
import AuthenticationServices
import SwiftUI

struct StatisticsHeader: View {
    let presentation: Presentation
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(presentation.liveTime.formatted(.dateTime.weekday(.wide).day().month(.wide).year().hour().minute().locale(locale)))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(presentation.title)
                .font(.title2.weight(.semibold))
        }
    }
}

struct AllSourcesSummary: View {
    let report: RegistrationReport?
    let audience: LiveAudience?
    @Environment(\.locale) private var locale

    var body: some View {
        let number = IntegerFormatStyle<Int>(locale: locale)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("All sources")
                    .font(.title3.weight(.bold))
                Text("Social media views via Restream plus Videosync viewers.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                StatTile(value: (Int(audience?.views ?? 0) + (report?.attended ?? 0)).formatted(number), label: "Total views")
                if let audience {
                    StatTile(value: Int(audience.peak).formatted(number), label: "Peak live viewers")
                }
                if let report {
                    StatTile(value: report.registrants.count.formatted(number), label: "Registrations")
                }
                if let audience {
                    StatTile(value: watchTime(audience.watchedTime), label: "Watch time")
                }
            }
        }
    }

    private func watchTime(_ seconds: Double) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .narrow).locale(locale))
    }
}

struct LiveAudienceSection: View {
    let audience: LiveAudience
    var isInteractive = false
    @Environment(\.locale) private var locale
    @State private var selectedTime: Date?

    var body: some View {
        let number = IntegerFormatStyle<Int>(locale: locale)
        let largest = max(audience.sources.map(\.views).max() ?? 0, 1)

        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Live on social media")
                    .font(.title3.weight(.bold))
                if let title = audience.event.title {
                    Text(verbatim: "Restream · " + title)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                StatTile(value: Int(audience.views).formatted(number), label: "Views")
                StatTile(value: Int(audience.peak).formatted(number), label: "Peak viewers")
                StatTile(value: Int(audience.mean).formatted(number), label: "Average viewers")
                StatTile(value: Int(audience.messages).formatted(number), label: "Chat messages")
            }

            if audience.perMinute.count > 1 {
                chart
            }

            if !audience.sources.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text("By platform")
                        .font(.headline)
                    ForEach(audience.sources) { source in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 10) {
                                AsyncImage(url: source.logo) { image in
                                    image.resizable().scaledToFit()
                                } placeholder: {
                                    Color.clear
                                }
                                .frame(width: 24, height: 24)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(verbatim: source.platform)
                                        .font(.subheadline.weight(.semibold))
                                    if let channel = source.channel, channel != source.platform {
                                        Text(verbatim: channel)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text(Int(source.views).formatted(number))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                            }
                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(.quaternary)
                                    Capsule()
                                        .fill(Color.accentColor)
                                        .frame(width: max(6, proxy.size.width * source.views / largest))
                                }
                            }
                            .frame(height: 6)
                            Text("Peak \(Int(source.peak).formatted(number)) · \(Int(source.messages).formatted(number)) chat messages")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var chart: some View {
        let selected = selectedTime.flatMap { time in
            audience.perMinute.min { abs($0.date.timeIntervalSince(time)) < abs($1.date.timeIntervalSince(time)) }
        }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Viewers during the broadcast")
                .font(.headline)
            Chart {
                ForEach(audience.perMinute) { minute in
                    AreaMark(x: .value("Time", minute.date), y: .value("Viewers", minute.viewers))
                        .foregroundStyle(LinearGradient(colors: [Color.accentColor.opacity(0.2), Color.accentColor.opacity(0)], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Time", minute.date), y: .value("Viewers", minute.viewers))
                        .foregroundStyle(Color.accentColor)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                if isInteractive, let selected {
                    RuleMark(x: .value("Time", selected.date))
                        .foregroundStyle(.secondary.opacity(0.3))
                        .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                            VStack(spacing: 2) {
                                Text(Int(selected.viewers).formatted(IntegerFormatStyle<Int>(locale: locale)))
                                    .font(.headline)
                                Text(selected.date.formatted(.dateTime.hour().minute().locale(locale)))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(8)
                            .background(.regularMaterial, in: .rect(cornerRadius: 8))
                        }
                }
            }
            .chartXSelection(value: $selectedTime)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(.secondary.opacity(0.2))
                    AxisValueLabel()
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.hour().minute().locale(locale))
                }
            }
            .frame(height: 180)
        }
    }
}
