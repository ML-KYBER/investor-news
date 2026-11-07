import SwiftUI

struct SourceGlyphs: View {
    let refs: [FactRef]
    var onNavy = false

    var body: some View {
        HStack(spacing: -5) {
            ForEach(refs.prefix(3)) { ref in
                SourceGlyph(ref: ref, size: 18)
                    .overlay(Circle().strokeBorder(onNavy ? Color.accentColor : Color(.secondarySystemGroupedBackground), lineWidth: 1.5))
            }
        }
    }
}

struct SourceGlyph: View {
    let ref: FactRef
    var size: CGFloat = 32

    var body: some View {
        if let source = NewsSource.named(ref.source) {
            LogoTile(logo: source.logo, color: source.color)
                .frame(width: size, height: size)
                .clipShape(.circle)
        } else {
            Image(systemName: ref.kind.symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Color.accentColor, in: .circle)
        }
    }
}

struct SourcesSheet: View {
    let title: String
    let text: String
    let sources: [FactRef]
    @Environment(\.dismiss) private var dismiss
    @State private var detent = PresentationDetent.medium
    @State private var path: [FactRef] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: title)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.tint)
                        Text(verbatim: text)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                    DividedRows(items: sources) { ref in
                        NavigationLink(value: ref) {
                            SourceRow(ref: ref)
                        }
                        .buttonStyle(.plain)
                    }
                    .panel()
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Color(.canvas))
            .navigationTitle(Text("Sources"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
            .navigationDestination(for: FactRef.self) { ref in
                FactDestination(ref: ref)
            }
        }
        .environment(MarketDesk.shared)
        .presentationDetents([.medium, .large], selection: $detent)
        .onChange(of: path) {
            if !path.isEmpty {
                detent = .large
            }
        }
    }
}

struct SourceRow: View {
    let ref: FactRef
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SourceGlyph(ref: ref, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(verbatim: ref.source)
                        .fontWeight(.semibold)
                    Text(verbatim: BriefingFormat.when(ref.date, locale: locale))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                Text(verbatim: ref.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(.rect)
    }
}

struct FactDestination: View {
    let ref: FactRef
    @State private var universe = Universe.shared

    var body: some View {
        switch universe.fact(ref.id)?.payload {
        case .headline(let headline):
            ArticleView(headline: headline)
        case .report(let report):
            ReportDetailView(report: report, showsImage: false)
        case .announcement(let announcement):
            ReportDetailView(report: announcement.report, showsImage: false)
        case .presentation(let presentation):
            PresentationDetailView(presentation: presentation)
        case .company(let company):
            CompanyView(company: company)
        case .event(let event):
            if let company = event.company {
                CompanyView(company: company.company)
            } else {
                FactPage(ref: ref)
            }
        case .headlines(let headlines):
            ThemeHeadlinesPage(title: universe.fact(ref.id)?.names.first ?? ref.title, headlines: headlines)
        case .some(.none), nil:
            if ref.kind == .mention, let url = ref.url {
                ArticleView(headline: Headline(source: ref.source, title: ref.title, url: url, date: ref.date, imageURL: nil, topic: .economy))
            } else if let slug = ref.slug {
                CompanyView(company: Company(name: ref.company ?? slug, slug: slug, squareLogoUrl: nil))
            } else {
                FactPage(ref: ref)
            }
        }
    }
}

private struct FactPage: View {
    let ref: FactRef
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        SourceGlyph(ref: ref, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ref.kind.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(verbatim: ref.source)
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    Text(verbatim: ref.title)
                        .font(.title3.weight(.semibold))
                    Text(verbatim: BriefingFormat.dateLine(ref.date, locale: locale))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let url = ref.url {
                        Link(destination: url) {
                            Label("Open", systemImage: "arrow.up.right")
                                .font(.headline)
                        }
                    }
                }
                .panel()
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ProfileSheet: View {
    @AppStorage(RadarProfile.key) private var profile = RadarProfile.investor
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(RadarProfile.allCases) { option in
                        Button {
                            profile = option
                            dismiss()
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: option.symbol)
                                    .font(.title2)
                                    .foregroundStyle(.tint)
                                    .frame(width: 36)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(option.title)
                                        .font(.headline)
                                    Text(option.detail)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                                if option == profile {
                                    Image(systemName: "checkmark")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.tint)
                                }
                            }
                            .padding(.vertical, 4)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    Text("The profile sets the order and depth of the briefing. The facts are the same.")
                }
            }
            .navigationTitle(Text("Profile"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
