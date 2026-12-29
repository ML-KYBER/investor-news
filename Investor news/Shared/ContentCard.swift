import SwiftUI

struct ContentCard: View {
    let imageURL: URL?
    let title: String
    let caption: String
    var isLive = false
    var isSignedUp = false
    var isToday = false
    var company: Company?
    var startsAt: Date?
    var hasTranscript = false
    var unread: UnreadDot?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if imageURL != nil {
                ContentImage(url: imageURL)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 16))
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 6) {
                            if isLive {
                                LiveBadge()
                            } else {
                                if isToday {
                                    TodayBadge()
                                }
                                if isSignedUp {
                                    SignedUpBadge()
                                }
                                if hasTranscript {
                                    TranscriptBadge()
                                }
                            }
                        }
                        .padding(10)
                    }
                    .overlay(alignment: .bottomLeading) {
                        if let startsAt, !isLive {
                            CountdownChip(date: startsAt)
                                .padding(10)
                        }
                    }
            }

            if imageURL == nil, let company, company.squareLogoUrl != nil {
                HStack(alignment: .center, spacing: 14) {
                    CompanyLogoLink(company: company, size: 56)
                    text(company: nil)
                }
            } else {
                text(company: company)
            }
        }
    }

    private func text(company: Company?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if let company {
                    CompanyLogoLink(company: company, size: 20)
                }
                Text(caption)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                unread
            }
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 4)
    }
}

struct CountdownChip: View {
    let date: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let total = Int(date.timeIntervalSince(context.date))
            if total > 0 {
                HStack(spacing: 5) {
                    Image(systemName: "timer")
                    Text("Starts in \(Self.format(total))")
                        .monospacedDigit()
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .glassEffect(.regular, in: .capsule)
                .environment(\.colorScheme, .dark)
            }
        }
    }

    private static func format(_ total: Int) -> String {
        let clock = String(format: "%02d:%02d:%02d", total % 86_400 / 3_600, total % 3_600 / 60, total % 60)
        return total >= 86_400 ? "\(total / 86_400)d \(clock)" : clock
    }
}

struct CompanyLogo: View {
    let url: URL
    let size: CGFloat

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFit()
        } placeholder: {
            Color.clear
        }
        .frame(width: size, height: size)
        .background(.white)
        .clipShape(.rect(cornerRadius: size * 0.24))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.24)
                .strokeBorder(.black.opacity(0.08))
        }
    }
}

struct ContentImage: View {
    let url: URL?

    var body: some View {
        Color.secondary.opacity(0.15)
            .overlay {
                if let sample = SampleImage.name(in: url) {
                    Image(sample)
                        .resizable()
                        .scaledToFill()
                } else {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        EmptyView()
                    }
                }
            }
            .clipped()
    }
}

struct LiveBadge: View {
    var body: some View {
        Text("LIVE")
            .font(.caption2.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(.red, in: .capsule)
    }
}

struct SignedUpBadge: View {
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "checkmark")
            Text("Signed up")
        }
            .font(.caption2.bold())
            .textCase(.uppercase)
            .foregroundStyle(Color(.canvas))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.tint, in: .capsule)
    }
}

struct TodayBadge: View {
    var body: some View {
        Text("Today")
            .textCase(.uppercase)
            .font(.caption2.bold())
            .foregroundStyle(Color(red: 0.055, green: 0.125, blue: 0.251))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.white, in: .capsule)
    }
}

struct TranscriptBadge: View {
    var isOnImage = true

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "text.quote")
            Text("Transcript")
        }
        .font(.caption2.bold())
        .textCase(.uppercase)
        .foregroundStyle(isOnImage ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(isOnImage ? AnyShapeStyle(.black.opacity(0.55)) : AnyShapeStyle(.tint.opacity(0.12)), in: .capsule)
    }
}
