import SwiftUI

enum NewsItem: Identifiable {
    case hca(Report)
    case external(Headline)

    var id: String {
        switch self {
        case .hca(let report): "hca-\(report.id)"
        case .external(let headline): headline.url.absoluteString
        }
    }

    var date: Date {
        switch self {
        case .hca(let report): report.createdAt
        case .external(let headline): headline.date
        }
    }

    var title: String {
        switch self {
        case .hca(let report): report.title.trimmingCharacters(in: .whitespaces)
        case .external(let headline): headline.title
        }
    }

    var imageURL: URL? {
        switch self {
        case .hca(let report): report.imgUrl
        case .external(let headline): headline.imageURL
        }
    }
}

struct NewsPage: View {
    let items: [NewsItem]

    var body: some View {
        let top = Array(items.filter { $0.imageURL != nil }.prefix(3))
        let topIDs = Set(top.map(\.id))
        let rest = items.filter { !topIDs.contains($0.id) }

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                if let lead = top.first {
                    NewsLink(item: lead) {
                        VStack(alignment: .leading, spacing: 10) {
                            ContentImage(url: lead.imageURL)
                                .aspectRatio(16 / 9, contentMode: .fit)
                                .clipShape(.rect(cornerRadius: 16))
                            VStack(alignment: .leading, spacing: 4) {
                                NewsCaption(item: lead)
                                Text(lead.title)
                                    .font(.title3.weight(.bold))
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(.horizontal, 4)
                        }
                    }
                }

                let pair = Array(top.dropFirst())
                if !pair.isEmpty {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(pair) { item in
                            NewsLink(item: item) {
                                VStack(alignment: .leading, spacing: 8) {
                                    ContentImage(url: item.imageURL)
                                        .aspectRatio(16 / 9, contentMode: .fit)
                                        .clipShape(.rect(cornerRadius: 12))
                                    VStack(alignment: .leading, spacing: 3) {
                                        NewsCaption(item: item)
                                        Text(item.title)
                                            .font(.subheadline.weight(.semibold))
                                            .lineLimit(3)
                                            .multilineTextAlignment(.leading)
                                    }
                                    .padding(.horizontal, 2)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        if pair.count == 1 {
                            Color.clear
                                .frame(maxWidth: .infinity)
                        }
                    }
                }

                if !rest.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Latest")
                            .font(.footnote.weight(.semibold))
                            .textCase(.uppercase)
                            .foregroundStyle(.secondary)
                            .padding(.leading, 4)
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(Array(rest.enumerated()), id: \.element.id) { index, item in
                                if index > 0 {
                                    Divider()
                                }
                                NewsLink(item: item) {
                                    HStack(spacing: 12) {
                                        NewsThumbnail(item: item)
                                            .frame(width: 104, height: 58)
                                            .clipShape(.rect(cornerRadius: 8))
                                        VStack(alignment: .leading, spacing: 3) {
                                            NewsCaption(item: item)
                                            Text(item.title)
                                                .font(.subheadline.weight(.semibold))
                                                .lineLimit(2)
                                                .multilineTextAlignment(.leading)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                }
                            }
                        }
                        .panel()
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("News"))
    }
}

struct NewsRow: View {
    let item: NewsItem

    var body: some View {
        NewsLink(item: item) {
            VStack(alignment: .leading, spacing: 3) {
                NewsCaption(item: item)
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct NewsLink<Label: View>: View {
    let item: NewsItem
    @ViewBuilder let label: () -> Label

    var body: some View {
        switch item {
        case .hca(let report):
            NavigationLink {
                ReportDetailView(report: report, showsImage: false)
            } label: {
                label()
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        case .external(let headline):
            Link(destination: headline.url) {
                label()
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct NewsCaption: View {
    let item: NewsItem
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 6) {
            switch item {
            case .hca(let report):
                Text(verbatim: "HCA")
                    .font(.caption2.bold())
                    .foregroundStyle(Color(.canvas))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.tint, in: .capsule)
                if let name = report.company?.name {
                    Text(verbatim: name)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
            case .external(let headline):
                Text(verbatim: headline.source)
                    .fontWeight(.semibold)
                    .foregroundStyle(.tint)
                    .lineLimit(1)
            }
            Text(verbatim: item.date.formatted(.dateTime.hour().minute().locale(locale)))
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .font(.caption)
    }
}

private struct NewsThumbnail: View {
    let item: NewsItem

    var body: some View {
        if item.imageURL != nil {
            ContentImage(url: item.imageURL)
        } else {
            switch item {
            case .hca(let report):
                if let logo = report.company?.squareLogoUrl {
                    Color(.secondarySystemFill)
                        .overlay {
                            CompanyLogo(url: logo, size: 40)
                        }
                } else {
                    SourceTile(name: "HCA")
                }
            case .external(let headline):
                SourceTile(name: headline.source)
            }
        }
    }
}

private struct SourceTile: View {
    let name: String

    var body: some View {
        Rectangle()
            .fill(Color.accentColor.gradient)
            .overlay {
                Text(verbatim: name)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .padding(6)
            }
    }
}
