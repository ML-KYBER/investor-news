import Charts
import SwiftUI

struct KindTag: View {
    let kind: AnnouncementKind

    var body: some View {
        Label {
            Text(kind.title)
        } icon: {
            Image(systemName: kind.symbol)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(color.opacity(0.12), in: .capsule)
    }

    private var color: Color {
        switch kind {
        case .raised: .green
        case .lowered: .red
        default: .accentColor
        }
    }
}

struct AnnouncementRow: View {
    let announcement: Announcement
    var showsDay = true
    @Environment(\.locale) private var locale
    @Environment(MarketDesk.self) private var desk: MarketDesk?

    var body: some View {
        let report = announcement.report
        let company = report.company ?? report.companies?.first
        NavigationLink {
            ReportDetailView(report: report, showsImage: false)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                CompanyAvatar(company: company ?? Company(name: report.title, slug: nil, squareLogoUrl: nil), size: 48)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if let company {
                            Text(verbatim: company.name)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                                .lineLimit(1)
                            if desk?.isClient(company.slug) == true {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.caption)
                                    .foregroundStyle(.tint)
                                    .accessibilityLabel(Text("HCA client"))
                            }
                        }
                        Text(verbatim: showsDay ? MarketFormat.moment(report.createdAt, locale: locale) : report.createdAt.formatted(.dateTime.hour().minute().locale(locale)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                    Text(verbatim: report.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if let kind = announcement.kind {
                        KindTag(kind: kind)
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct AnnouncementsView: View {
    @Environment(\.locale) private var locale
    @State private var kind: AnnouncementKind?
    @State private var feed: Feed<Announcement>?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        Chip(title: Text("All"), isOn: kind == nil) {
                            kind = nil
                        }
                        ForEach(AnnouncementKind.filters) { entry in
                            Chip(title: Text(entry.title), symbol: entry.symbol, isOn: kind == entry) {
                                kind = entry
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()

                if let feed {
                    ForEach(Browse.groups(feed.items, by: .day, date: { $0.report.createdAt }), id: \.start) { group in
                        VStack(alignment: .leading, spacing: 14) {
                            GroupHeading(title: Text(verbatim: Browse.day(group.start, locale: locale)))
                            DividedRows(items: group.items) { announcement in
                                AnnouncementRow(announcement: announcement, showsDay: false)
                            }
                            .panel()
                        }
                    }
                    if feed.canLoadMore {
                        if feed.error != nil {
                            Button("Try again") {
                                Task {
                                    await feed.loadMore()
                                }
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                        } else {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .task(id: feed.items.count) {
                                    await feed.loadMore()
                                }
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if feed?.items.isEmpty ?? true {
                if let error = feed?.error {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error.localizedDescription))
                } else if feed?.hasLoaded == true && feed?.isLoading != true {
                    ContentUnavailableView("No announcements", systemImage: "megaphone")
                } else {
                    ProgressView()
                }
            }
        }
        .pageTitle(Text("Company announcements"))
        .refreshable {
            await feed?.reload()
        }
        .task(id: kind?.id ?? "all") {
            let language = locale.language.languageCode?.identifier ?? "da"
            let kind = kind
            let feed = Feed<Announcement> { cursor in
                try await InderesAPI.announcements(kind, language: language, after: cursor)
            }
            self.feed = feed
            await feed.reload()
        }
    }
}
