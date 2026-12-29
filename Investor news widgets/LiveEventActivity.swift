import ActivityKit
import SwiftUI
import WidgetKit

struct LiveEventActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LiveEventAttributes.self) { context in
            LiveEventBanner(event: context.attributes, isStale: context.isStale)
                .environment(\.locale, Locale(identifier: context.attributes.language))
                .activityBackgroundTint(LiveEventThumbnail.navy)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(context.attributes.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LiveEventThumbnail(event: context.attributes, width: 72)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LiveEventStatus(event: context.attributes, isStale: context.isStale, alignment: .trailing)
                        .padding(.trailing, 4)
                        .environment(\.locale, Locale(identifier: context.attributes.language))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 8) {
                        Text(verbatim: context.attributes.title)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if context.attributes.isSample {
                            SampleBadge()
                                .environment(\.locale, Locale(identifier: context.attributes.language))
                        }
                    }
                        .padding(.horizontal, 4)
                        .padding(.top, 6)
                }
            } compactLeading: {
                if context.isStale {
                    Image("HCALogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 20, height: 20)
                } else {
                    LiveBadge()
                }
            } compactTrailing: {
                if context.isStale {
                    Image(systemName: "play.fill")
                        .foregroundStyle(.white)
                } else {
                    LiveTimer(start: context.attributes.start, alignment: .trailing)
                        .frame(width: 44)
                }
            } minimal: {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .foregroundStyle(context.isStale ? .white : .red)
            }
            .widgetURL(context.attributes.url)
            .keylineTint(.red)
        }
    }
}

private struct LiveEventBanner: View {
    let event: LiveEventAttributes
    let isStale: Bool

    var body: some View {
        HStack(spacing: 14) {
            LiveEventThumbnail(event: event, width: 84)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    LiveEventStatus(event: event, isStale: isStale, alignment: .leading)
                    if event.isSample {
                        SampleBadge()
                    }
                }
                Text(verbatim: event.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "play.fill")
                .font(.body.weight(.bold))
                .foregroundStyle(LiveEventThumbnail.navy)
                .frame(width: 40, height: 40)
                .background(.white, in: .circle)
        }
        .padding(16)
    }
}

private struct LiveEventThumbnail: View {
    static let navy = Color(red: 0.055, green: 0.125, blue: 0.251)

    let event: LiveEventAttributes
    let width: CGFloat

    var body: some View {
        Group {
            if event.isMorgenbors {
                Image("MorgenborsCover")
                    .resizable()
                    .scaledToFill()
            } else if event.isSample {
                Color.white.opacity(0.14)
                    .overlay {
                        Image(systemName: "chart.bar.fill")
                            .font(.system(size: width * 0.26, weight: .semibold))
                            .foregroundStyle(.white)
                    }
            } else {
                Color.white.opacity(0.14)
                    .overlay {
                        Image("HCALogo")
                            .resizable()
                            .scaledToFit()
                            .padding(width * 0.14)
                    }
            }
        }
        .frame(width: width, height: width * 9 / 16)
        .clipShape(.rect(cornerRadius: 8))
    }
}

private struct LiveEventStatus: View {
    let event: LiveEventAttributes
    let isStale: Bool
    let alignment: HorizontalAlignment

    var body: some View {
        if isStale {
            Text("Started \(event.start.formatted(.dateTime.hour().minute().locale(Locale(identifier: event.language))))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
        } else {
            VStack(alignment: alignment, spacing: 4) {
                if alignment == .trailing {
                    LiveBadge()
                    LiveTimer(start: event.start, alignment: .trailing)
                } else {
                    HStack(spacing: 8) {
                        LiveBadge()
                        LiveTimer(start: event.start, alignment: .leading)
                    }
                }
            }
        }
    }
}

private struct LiveTimer: View {
    let start: Date
    let alignment: TextAlignment

    var body: some View {
        Text(timerInterval: start...start.addingTimeInterval(8 * 3600), countsDown: false)
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .multilineTextAlignment(alignment)
            .foregroundStyle(.white.opacity(0.75))
    }
}

private struct SampleBadge: View {
    var body: some View {
        Text("Demo data")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.white.opacity(0.16), in: .capsule)
            .fixedSize()
    }
}

private struct LiveBadge: View {
    var body: some View {
        Text("LIVE")
            .font(.caption2.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.red, in: .capsule)
    }
}
