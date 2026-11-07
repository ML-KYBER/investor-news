import SwiftUI

struct CompanyNewsPage: View {
    let company: Company
    let feed: Feed<Report>
    @Environment(\.locale) private var locale

    var body: some View {
        FeedList(feed: feed, emptyTitle: "No news yet", symbol: "newspaper") { items in
            CompanyContextHeader(company: company)
            if let lead = items.first {
                NavigationLink {
                    ReportDetailView(report: lead, showsImage: false)
                } label: {
                    LeadStory(report: lead)
                }
                .buttonStyle(.plain)
            }
            ForEach(Browse.groups(Array(items.dropFirst()), by: .month, date: \.createdAt), id: \.start) { group in
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text(verbatim: Browse.month(group.start, locale: locale)))
                    DividedRows(items: group.items) { report in
                        NewsLine(report: report)
                    }
                    .panel()
                }
            }
        }
        .pageTitle(Text("News"))
    }
}

private struct LeadStory: View {
    let report: Report
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: Browse.sentence(report.createdAt.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(locale)), locale: locale))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(verbatim: report.title)
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.leading)
            if let excerpt = NewsLine.excerpt(report), !excerpt.isEmpty {
                Text(verbatim: excerpt)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
            }
            HStack(spacing: 4) {
                Text("Read")
                Image(systemName: "arrow.right")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.tint)
            .padding(.top, 2)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(cornerRadius: 24)
        .contentShape(.rect)
    }
}

struct CompanyAnnouncementsPage: View {
    let company: Company
    let feed: Feed<Announcement>
    @Environment(\.locale) private var locale
    @State private var kind: AnnouncementKind?

    var body: some View {
        FeedList(feed: feed, emptyTitle: "No announcements", symbol: "megaphone") { items in
            let present = Set(items.compactMap { $0.kind.map(Self.filter) })
            let kinds = AnnouncementKind.allCases.filter { present.contains($0) }
            let shown = kind.map { selected in items.filter { $0.kind.map(Self.filter) == selected } } ?? items
            CompanyContextHeader(company: company)
            if kinds.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        Chip(title: Text("All"), isOn: kind == nil) {
                            withAnimation(.snappy) {
                                kind = nil
                            }
                        }
                        ForEach(kinds) { entry in
                            Chip(title: Text(entry.title), symbol: entry.symbol, isOn: kind == entry) {
                                withAnimation(.snappy) {
                                    kind = kind == entry ? nil : entry
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
            ForEach(Browse.groups(shown, by: .month, date: { $0.report.createdAt }), id: \.start) { group in
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text(verbatim: Browse.month(group.start, locale: locale)))
                    DividedRows(items: group.items) { announcement in
                        CompanyAnnouncementLine(announcement: announcement)
                    }
                    .panel()
                }
            }
        }
        .pageTitle(Text("Announcements"))
    }

    nonisolated private static func filter(_ kind: AnnouncementKind) -> AnnouncementKind {
        switch kind {
        case .raised, .lowered: .guidance
        default: kind
        }
    }
}

struct CompanyVideosPage: View {
    let company: Company
    let title: LocalizedStringKey
    let feed: Feed<Presentation>
    @Environment(\.locale) private var locale

    var body: some View {
        FeedList(feed: feed, emptyTitle: "No videos yet", symbol: "play.rectangle") { items in
            let upcoming = items.filter(\.isLiveOrUpcoming).sorted { $0.liveTime < $1.liveTime }
            let earlier = items.filter { !$0.isLiveOrUpcoming }
            CompanyContextHeader(company: company)
            if !upcoming.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text("Upcoming"))
                    ForEach(upcoming) { presentation in
                        NavigationLink {
                            PresentationDetailView(presentation: presentation)
                        } label: {
                            ContentCard(
                                imageURL: presentation.imgUrl,
                                title: presentation.title,
                                caption: presentation.liveTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(locale)),
                                isLive: presentation.isLive == true,
                                isSignedUp: SignUps.shared.isUpcoming(presentation),
                                isToday: Calendar.current.isDateInToday(presentation.liveTime),
                                startsAt: presentation.liveTime
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if let lead = earlier.first {
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text("Latest"))
                    NavigationLink {
                        PresentationDetailView(presentation: lead)
                    } label: {
                        ContentCard(
                            imageURL: lead.imgUrl,
                            title: lead.title,
                            caption: lead.liveTime.formatted(.dateTime.day().month(.wide).year().locale(locale)),
                            hasTranscript: lead.hasTranscript
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            ForEach(Browse.groups(Array(earlier.dropFirst()), by: .year, date: \.liveTime), id: \.start) { group in
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text(verbatim: group.start.formatted(.dateTime.year().locale(locale))))
                    VideoGrid(items: group.items, showsCompany: false)
                }
            }
        }
        .pageTitle(Text(title))
    }
}

struct CompanyResearchPage: View {
    let company: Company
    let feed: Feed<Report>
    @Environment(\.locale) private var locale

    var body: some View {
        FeedList(feed: feed, emptyTitle: "No research yet", symbol: "doc.text") { items in
            CompanyContextHeader(company: company)
            if let lead = items.first {
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text("Latest"))
                    NavigationLink {
                        ReportDetailView(report: lead)
                    } label: {
                        ContentCard(
                            imageURL: lead.imgUrl,
                            title: lead.title,
                            caption: lead.createdAt.formatted(.dateTime.day().month(.wide).year().locale(locale))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            ForEach(Browse.groups(Array(items.dropFirst()), by: .year, date: \.createdAt), id: \.start) { group in
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text(verbatim: group.start.formatted(.dateTime.year().locale(locale))))
                    ReportGrid(items: group.items, showsCompany: false)
                }
            }
        }
        .pageTitle(Text("Research"))
    }
}
