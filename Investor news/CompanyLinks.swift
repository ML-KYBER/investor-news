import SwiftUI

struct CompanyAvatar: View {
    let company: Company
    let size: CGFloat

    var body: some View {
        if let url = company.squareLogoUrl {
            CompanyLogo(url: url, size: size)
        } else {
            Text(company.name.prefix(1))
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: size, height: size)
                .background(.quaternary, in: .rect(cornerRadius: size * 0.24))
        }
    }
}

struct CompanyLogoLink: View {
    let company: Company
    let size: CGFloat

    var body: some View {
        if let url = company.squareLogoUrl {
            if company.slug != nil {
                NavigationLink {
                    CompanyView(company: company)
                } label: {
                    CompanyLogo(url: url, size: size)
                        .padding(10)
                        .contentShape(.rect)
                        .padding(-10)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(company.name)
            } else {
                CompanyLogo(url: url, size: size)
            }
        }
    }
}

struct CompanyChips: View {
    let companies: [Company]

    var body: some View {
        let linked = companies.filter { $0.slug != nil }
        if !linked.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(linked, id: \.name) { company in
                        NavigationLink {
                            CompanyView(company: company)
                        } label: {
                            HStack(spacing: 6) {
                                CompanyAvatar(company: company, size: 22)
                                Text(company.name)
                                    .font(.subheadline.weight(.medium))
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.leading, 5)
                            .padding(.trailing, 12)
                            .padding(.vertical, 5)
                            .glassEffect(.regular.interactive(), in: .capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollClipDisabled()
        }
    }
}

struct CompanyResults: View {
    let companies: [CompanySummary]

    var body: some View {
        if !companies.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("Companies")
                    .font(.title3.weight(.semibold))
                ForEach(companies) { summary in
                    CompanyRow(summary: summary)
                }
            }
        }
    }
}

struct CoverageBadge: View {
    let isClient: Bool

    var body: some View {
        Label(isClient ? LocalizedStringKey("HCA client") : LocalizedStringKey("Not an HCA client"),
              systemImage: isClient ? "checkmark.seal.fill" : "minus.circle")
            .font(.caption.weight(.semibold))
            .foregroundStyle(isClient ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(isClient ? AnyShapeStyle(.tint.opacity(0.12)) : AnyShapeStyle(.quaternary.opacity(0.6)), in: .capsule)
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .fixedSize()
    }
}

struct CompanyRow<Detail: View>: View {
    let summary: CompanySummary
    @ViewBuilder var detail: () -> Detail

    var body: some View {
        NavigationLink {
            CompanyView(company: summary.company)
        } label: {
            HStack(spacing: 12) {
                CompanyAvatar(company: summary.company, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.name)
                        .font(.headline)
                    detail()
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if summary.isClient {
                    CoverageBadge(isClient: true)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(summary.slug == nil)
    }
}

extension CompanyRow where Detail == Text? {
    init(summary: CompanySummary) {
        self.summary = summary
        detail = { summary.defaultInstrument?.summary.map { Text($0) } }
    }
}
