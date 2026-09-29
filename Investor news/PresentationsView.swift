import SwiftUI

struct PresentationsView: View {
    @Environment(\.locale) private var locale
    enum Segment: String, CaseIterable, Identifiable {
        case upcoming = "Upcoming"
        case past = "Past"
        case morgenbors = "Morgenbørs"

        var id: Self { self }

        var title: LocalizedStringKey {
            switch self {
            case .upcoming: "Upcoming"
            case .past: "Past"
            case .morgenbors: "Morgenbørs"
            }
        }

        var emptyTitle: LocalizedStringKey {
            switch self {
            case .upcoming: "No upcoming presentations"
            case .past: "No past presentations"
            case .morgenbors: "No episodes yet"
            }
        }
    }

    @State private var segment = Segment.upcoming
    @State private var upcoming = Feed(fetch: { cursor in try await InderesAPI.presentations(upcoming: true, after: cursor) })
    @State private var past = Feed(fetch: { cursor in try await InderesAPI.presentations(upcoming: false, after: cursor) })
    @State private var morgenbors = Feed(fetch: { cursor in try await InderesAPI.morgenborsEpisodes(after: cursor) })
    @State private var search = GlobalSearch()

    private var feed: Feed<Presentation> {
        switch segment {
        case .upcoming: upcoming
        case .past: past
        case .morgenbors: morgenbors
        }
    }

    var body: some View {
        NavigationStack {
            FeedList(feed: feed, emptyTitle: segment.emptyTitle) {
                SegmentSwitch(selection: $segment)
            } row: { presentation in
                NavigationLink {
                    PresentationDetailView(presentation: presentation)
                } label: {
                    if segment == .morgenbors {
                        ContentCard(
                            imageURL: presentation.imgUrl,
                            title: presentation.title,
                            caption: presentation.liveTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(locale))
                        )
                    } else {
                        ContentCard(
                            imageURL: presentation.imgUrl,
                            title: presentation.title,
                            caption: presentation.liveTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(locale)),
                            isLive: presentation.isLive == true,
                            isSignedUp: SignUps.shared.isUpcoming(presentation),
                            isToday: Calendar.current.isDateInToday(presentation.liveTime),
                            company: presentation.company
                        )
                    }
                }
            }
            .id(ObjectIdentifier(feed))
            .searchResults(search)
            .pageTitle(Text("Presentations"))
            .expandingSearch(text: $search.query, prompt: "Search companies and content")
            .task(id: search.query) {
                await search.update()
            }
        }
    }
}

private struct SegmentSwitch: View {
    @Binding var selection: PresentationsView.Segment

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                ForEach(PresentationsView.Segment.allCases) { option in
                    Button {
                        selection = option
                    } label: {
                        Text(option.title)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(option == selection ? .primary : .tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(option == selection ? .isSelected : [])
                }
            }
        }
        .scrollClipDisabled()
    }
}

#Preview {
    PresentationsView()
}
