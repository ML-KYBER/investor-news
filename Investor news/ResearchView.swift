import SwiftUI

struct ResearchView: View {
    @Environment(\.locale) private var locale
    @State private var feed = Feed(fetch: { cursor in try await InderesAPI.reports(after: cursor) })
    @State private var search = GlobalSearch()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    let items = feed.items
                    if let newest = items.first {
                        link(newest) {
                            ContentCard(
                                imageURL: newest.imgUrl,
                                title: newest.title,
                                caption: newest.createdAt.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)),
                                company: newest.company
                            )
                        }
                    }

                    let pair = Array(items.dropFirst().prefix(2))
                    if !pair.isEmpty {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(pair) { report in
                                link(report) {
                                    HalfCard(report: report)
                                }
                            }
                            if pair.count == 1 {
                                Color.clear
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }

                    ForEach(months(Array(items.dropFirst(3))), id: \.month) { group in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(group.month.formatted(.dateTime.month(.wide).year().locale(locale)))
                                .font(.footnote.weight(.semibold))
                                .textCase(.uppercase)
                                .foregroundStyle(.secondary)
                                .padding(.leading, 4)
                            VStack(alignment: .leading, spacing: 12) {
                                ForEach(Array(group.reports.enumerated()), id: \.element.id) { index, report in
                                    if index > 0 {
                                        Divider()
                                    }
                                    link(report) {
                                        CompactRow(report: report)
                                    }
                                }
                            }
                            .panel()
                        }
                    }

                    if feed.canLoadMore {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .task(id: feed.items.count) {
                                await feed.loadMore()
                            }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(Color(.canvas))
            .overlay {
                if feed.items.isEmpty {
                    if let error = feed.error {
                        ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error.localizedDescription))
                    } else if feed.hasLoaded {
                        ContentUnavailableView("No research yet", systemImage: "tray")
                    } else {
                        ProgressView()
                    }
                }
            }
            .refreshable {
                await feed.reload()
            }
            .task {
                if !feed.hasLoaded {
                    await feed.reload()
                }
            }
            .searchResults(search)
            .pageTitle(Text("Research"))
            .expandingSearch(text: $search.query, prompt: "Search companies and content")
            .task(id: search.query) {
                await search.update()
            }
        }
    }

    private func link<Label: View>(_ report: Report, @ViewBuilder label: () -> Label) -> some View {
        NavigationLink {
            ReportDetailView(report: report)
        } label: {
            label()
        }
        .buttonStyle(.plain)
    }

    private func months(_ reports: [Report]) -> [(month: Date, reports: [Report])] {
        var groups: [(month: Date, reports: [Report])] = []
        for report in reports {
            let month = Calendar.current.dateInterval(of: .month, for: report.createdAt)?.start ?? report.createdAt
            if groups.last?.month == month {
                groups[groups.count - 1].reports.append(report)
            } else {
                groups.append((month, [report]))
            }
        }
        return groups
    }
}

private struct HalfCard: View {
    let report: Report
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ContentImage(url: report.imgUrl)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                ReportCaption(report: report, date: report.createdAt.formatted(.dateTime.day().month(.abbreviated).locale(locale)))
                Text(report.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

private struct CompactRow: View {
    let report: Report
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 12) {
            ContentImage(url: report.imgUrl)
                .frame(width: 104, height: 58)
                .clipShape(.rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                ReportCaption(report: report, date: report.createdAt.formatted(.dateTime.day().month(.abbreviated).locale(locale)))
                Text(report.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}

private struct ReportCaption: View {
    let report: Report
    let date: String

    var body: some View {
        HStack(spacing: 6) {
            if let name = report.company?.name {
                Text(verbatim: name)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            Text(verbatim: date)
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .font(.caption)
    }
}

#Preview {
    ResearchView()
}
