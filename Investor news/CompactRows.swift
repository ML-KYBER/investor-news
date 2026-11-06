import SwiftUI

struct SmallCard: View {
    let imageURL: URL?
    let company: String?
    let date: String
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ContentImage(url: imageURL)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                RowCaption(company: company, date: date)
                Text(title)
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

struct CompactRow: View {
    let imageURL: URL?
    let company: String?
    let date: String
    let title: String

    var body: some View {
        HStack(spacing: 12) {
            ContentImage(url: imageURL)
                .frame(width: 104, height: 58)
                .clipShape(.rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                RowCaption(company: company, date: date)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}

struct RowCaption: View {
    let company: String?
    let date: String

    var body: some View {
        HStack(spacing: 6) {
            if let company {
                Text(verbatim: company)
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

struct MonthGroups<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let date: KeyPath<Item, Date>
    @ViewBuilder let row: (Item) -> Row
    @Environment(\.locale) private var locale

    var body: some View {
        ForEach(groups, id: \.month) { group in
            VStack(alignment: .leading, spacing: 10) {
                Text(group.month.formatted(.dateTime.month(.wide).year().locale(locale)))
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Divider()
                        }
                        row(item)
                    }
                }
                .panel()
            }
        }
    }

    private var groups: [(month: Date, items: [Item])] {
        var groups: [(month: Date, items: [Item])] = []
        for item in items {
            let day = item[keyPath: date]
            let month = Calendar.current.dateInterval(of: .month, for: day)?.start ?? day
            if groups.last?.month == month {
                groups[groups.count - 1].items.append(item)
            } else {
                groups.append((month, [item]))
            }
        }
        return groups
    }
}

struct SectionTitle<Destination: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title3.weight(.bold))
            Spacer()
            if Destination.self != EmptyView.self {
                NavigationLink {
                    destination()
                } label: {
                    Text("Show all")
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
        .padding(.horizontal, 4)
    }
}

extension SectionTitle where Destination == EmptyView {
    init(title: LocalizedStringKey) {
        self.init(title: title, destination: { EmptyView() })
    }
}

struct Shelf<Content: View>: View {
    let fraction: Int
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 12) {
                content()
                    .containerRelativeFrame(.horizontal, count: 5, span: fraction, spacing: 12)
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
    }
}
