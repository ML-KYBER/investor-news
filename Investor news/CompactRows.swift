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
    var fallback: String?

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if imageURL == nil, let fallback {
                    SourceTile(name: fallback)
                } else {
                    ContentImage(url: imageURL)
                }
            }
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

struct SourceTile: View {
    let name: String
    var font = Font.caption.weight(.bold)

    var body: some View {
        Rectangle()
            .fill(Color.accentColor.gradient)
            .overlay {
                Text(verbatim: name)
                    .font(font)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .padding(6)
            }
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
