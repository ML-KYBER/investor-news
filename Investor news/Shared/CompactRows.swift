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

struct SectionTitle<Destination: View>: View {
    let title: LocalizedStringKey
    var isSample = false
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title3.weight(.bold))
            if isSample {
                DemoBadge()
            }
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
    init(title: LocalizedStringKey, isSample: Bool = false) {
        self.init(title: title, isSample: isSample, destination: { EmptyView() })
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

struct DividedRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Divider()
                }
                row(item)
            }
        }
    }
}
