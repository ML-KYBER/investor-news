import SwiftUI

struct HCAView: View {
    @Environment(\.locale) private var locale
    @State private var upcoming = Feed(fetch: { cursor in try await InderesAPI.presentations(upcoming: true, after: cursor) })
    @State private var past = Feed(fetch: { cursor in try await InderesAPI.presentations(upcoming: false, after: cursor) })
    @State private var morgenbors = Feed(fetch: { cursor in try await InderesAPI.morgenborsEpisodes(after: cursor) })
    @State private var reports = Feed(fetch: { cursor in try await InderesAPI.reports(after: cursor) })
    @AppStorage("hcaMode") private var mode = HCAMode.presentations
    @AppStorage(Demo.key) private var isDemo = true

    private var next: [Presentation] {
        var seen = Set<String>()
        return (past.items.filter { $0.isLive == true } + upcoming.items).filter { seen.insert($0.id).inserted }
    }

    private var earlier: [Presentation] {
        past.items.filter { $0.isLive != true }
    }

    private var hasContent: Bool {
        !upcoming.items.isEmpty || !past.items.isEmpty || !reports.items.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if hasContent {
                    VStack(alignment: .leading, spacing: 14) {
                        ModeSwitch(mode: $mode)
                        ZStack(alignment: .topLeading) {
                            presentationsPage
                                .modePage(isActive: mode == .presentations, from: .leading)
                            researchPage
                                .modePage(isActive: mode == .research, from: .trailing)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 12)
                }
            }
            .background(Color(.canvas))
            .overlay {
                if !hasContent {
                    if let error = past.error ?? reports.error ?? upcoming.error {
                        ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error.localizedDescription))
                    } else if past.hasLoaded && upcoming.hasLoaded && reports.hasLoaded && !past.isLoading && !upcoming.isLoading && !reports.isLoading {
                        ContentUnavailableView {
                            Label("Nothing here yet", systemImage: "tray")
                        } actions: {
                            Button("Try again") {
                                Task {
                                    await load()
                                }
                            }
                        }
                    } else {
                        ProgressView()
                    }
                }
            }
            .refreshable {
                await load()
            }
            .task {
                if !past.hasLoaded {
                    await load()
                }
            }
            .pageTitle(Text(verbatim: "HCA"))
            .searchPage()
        }
    }

    private var presentationsPage: some View {
        let next = next
        let earlier = earlier
        return VStack(alignment: .leading, spacing: 36) {
            if let lead = next.first {
                PresentationLink(presentation: lead) {
                    card(lead)
                }
            } else {
                Text("No upcoming presentations")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
            if next.count > 1 {
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "Upcoming") {
                        upcomingArchive
                    }
                    Shelf(fraction: 3) {
                        ForEach(next.dropFirst()) { presentation in
                            PresentationLink(presentation: presentation) {
                                UpcomingTile(presentation: presentation)
                            }
                        }
                    }
                }
            }
            if isDemo {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Text("Sample events")
                            .font(.title3.weight(.bold))
                        DemoBadge()
                    }
                    .padding(.horizontal, 4)
                    Shelf(fraction: 3) {
                        ForEach(SampleEvents.all) { presentation in
                            PresentationLink(presentation: presentation) {
                                UpcomingTile(presentation: presentation)
                            }
                        }
                    }
                }
            }
            if !earlier.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "Latest presentations") {
                        presentationsArchive
                    }
                    VideoGrid(items: Array(earlier.prefix(4)))
                }
            }
            if !morgenbors.items.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "Morgenbørs") {
                        morgenborsArchive
                    }
                    Shelf(fraction: 2) {
                        ForEach(morgenbors.items.prefix(10)) { episode in
                            PresentationLink(presentation: episode) {
                                SmallCard(imageURL: episode.imgUrl, company: nil, date: day(episode.liveTime), title: episode.title)
                            }
                        }
                    }
                }
            }
            archive {
                NavigationLink {
                    TranscriptsPage()
                } label: {
                    ArchiveRow(title: "Transcripts", subtitle: "Every call as searchable text") {
                        SymbolTile(symbol: "text.quote")
                    }
                }
            }
        }
    }

    private var researchPage: some View {
        let latest = Array(reports.items.prefix(7))
        return VStack(alignment: .leading, spacing: 36) {
            if let newest = latest.first {
                ReportLink(report: newest) {
                    ContentCard(
                        imageURL: newest.imgUrl,
                        title: newest.title,
                        caption: newest.createdAt.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)),
                        company: newest.company,
                        unread: UnreadDot(key: RadarEvent.contentKey(newest.id), date: newest.createdAt, companies: newest.companies ?? [])
                    )
                }
            } else {
                Text("No research yet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
            if latest.count > 1 {
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "Latest research") {
                        researchArchive
                    }
                    ReportGrid(items: Array(latest.dropFirst()))
                }
            }
            archive {
                NavigationLink {
                    ExternalResearchPage()
                } label: {
                    ArchiveRow(title: "Other research houses", subtitle: "ABG, Nordea and others on Danish companies") {
                        SymbolTile(symbol: "building.columns")
                    }
                }
                Divider()
                NavigationLink {
                    TeamPage()
                } label: {
                    ArchiveRow(title: "HCA team", subtitle: "Analysts, coverage and contact") {
                        SymbolTile(symbol: "person.2.fill")
                    }
                }
                .task {
                    await TeamStore.shared.load()
                }
            }
        }
    }

    private func archive<Rows: View>(@ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "More")
            VStack(spacing: 12) {
                rows()
            }
            .buttonStyle(.plain)
            .panel()
        }
    }

    private var upcomingArchive: some View {
        UpcomingAgenda(feed: upcoming)
    }

    private var researchArchive: some View {
        ResearchLibrary(title: "Research", feed: reports)
    }

    private var presentationsArchive: some View {
        VideoLibrary(title: "Presentations", feed: past, include: { $0.isLive != true })
    }

    private var morgenborsArchive: some View {
        MorgenborsPage(feed: morgenbors)
    }

    private func load() async {
        async let upcomingLoad: Void = upcoming.reload()
        async let pastLoad: Void = past.reload()
        async let episodesLoad: Void = morgenbors.reload()
        async let reportsLoad: Void = reports.reload()
        _ = await (upcomingLoad, pastLoad, episodesLoad, reportsLoad)
        if upcoming.error == nil {
            await Reminders.reconcile(next, locale: locale)
        }
    }

    private func card(_ presentation: Presentation) -> some View {
        ContentCard(
            imageURL: presentation.imgUrl,
            title: presentation.title,
            caption: presentation.liveTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(locale)),
            isLive: presentation.isLive == true,
            isSignedUp: SignUps.shared.isUpcoming(presentation),
            isToday: Calendar.current.isDateInToday(presentation.liveTime),
            company: presentation.company,
            startsAt: presentation.liveTime,
            unread: UnreadDot(key: RadarEvent.contentKey(presentation.id), date: presentation.liveTime, companies: presentation.companies ?? [])
        )
    }

    private func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }
}

private enum HCAMode: String, CaseIterable, Identifiable {
    case presentations, research

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .presentations: "Presentations"
        case .research: "Research"
        }
    }
}

private struct ModeSwitch: View {
    @Binding var mode: HCAMode

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            ForEach(HCAMode.allCases) { entry in
                Button {
                    withAnimation(.smooth(duration: 0.35)) {
                        mode = entry
                    }
                } label: {
                    Text(entry.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(mode == entry ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == entry ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }
}

private extension View {
    func modePage(isActive: Bool, from edge: HorizontalEdge) -> some View {
        fixedSize(horizontal: false, vertical: true)
            .frame(height: isActive ? nil : 0, alignment: .top)
            .opacity(isActive ? 1 : 0)
            .offset(x: isActive ? 0 : edge == .leading ? -24 : 24)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
    }
}

private struct UpcomingTile: View {
    let presentation: Presentation
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ContentImage(url: presentation.imgUrl)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 14))
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 6) {
                        if presentation.isLive == true {
                            LiveBadge()
                        } else {
                            if Calendar.current.isDateInToday(presentation.liveTime) {
                                TodayBadge()
                            }
                            if SignUps.shared.isUpcoming(presentation) {
                                SignedUpBadge()
                            }
                        }
                    }
                    .padding(8)
                }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    RowCaption(
                        company: presentation.company?.name,
                        date: presentation.liveTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(locale))
                    )
                    UnreadDot(key: RadarEvent.contentKey(presentation.id), date: presentation.liveTime, companies: presentation.companies ?? [])
                }
                Text(presentation.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 2)
        }
        .contentShape(.rect)
    }
}

private struct PresentationLink<Label: View>: View {
    let presentation: Presentation
    @ViewBuilder let label: () -> Label

    var body: some View {
        NavigationLink {
            PresentationDetailView(presentation: presentation)
        } label: {
            label()
        }
        .buttonStyle(.plain)
    }
}

private struct ReportLink<Label: View>: View {
    let report: Report
    @ViewBuilder let label: () -> Label

    var body: some View {
        NavigationLink {
            ReportDetailView(report: report)
        } label: {
            label()
        }
        .buttonStyle(.plain)
    }
}

private struct ArchiveRow<Icon: View>: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        HStack(spacing: 12) {
            icon()
                .frame(width: 44, height: 44)
                .clipShape(.rect(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.semibold))
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(.rect)
    }
}

private struct SymbolTile: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.title3.weight(.semibold))
            .foregroundStyle(.tint)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.tint.opacity(0.12))
    }
}

#Preview {
    HCAView()
}
