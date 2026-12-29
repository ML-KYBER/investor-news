import SwiftUI

struct DigestView: View {
    let digest: Briefing.Digest
    var report: Report?
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            if let report {
                ReportDetailView(report: report, showsImage: false)
            } else {
                FactDestination(ref: digest.ref)
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "apple.intelligence")
                        .foregroundStyle(.tint)
                    Text("In short")
                        .fontWeight(.semibold)
                    Text(verbatim: digest.ref.kind == .announcement ? String(localized: LocalizedStringResource("Company announcement", locale: locale)) : digest.ref.source)
                        .foregroundStyle(.secondary)
                    Text(verbatim: BriefingFormat.when(digest.ref.date, locale: locale))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .font(.caption)
                .lineLimit(1)
                ForEach(digest.points, id: \.self) { point in
                    HStack(alignment: .top, spacing: 10) {
                        Circle()
                            .fill(.tint)
                            .frame(width: 5, height: 5)
                            .padding(.top, 7)
                        Text(verbatim: point)
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.tint.opacity(0.07), in: .rect(cornerRadius: 16))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct FactLine: View {
    let ref: FactRef
    var strip: String?
    @State private var universe = Universe.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let fact = universe.fact(ref.id)
        NavigationLink {
            FactDestination(ref: ref)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                FactGlyph(ref: ref, fact: fact, size: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(text(fact))
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                    Text(verbatim: "\(ref.source), \(BriefingFormat.when(ref.date, locale: locale))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func text(_ fact: Fact?) -> AttributedString {
        guard let fact else { return AttributedString(BriefingFormat.stripped(ref.title, of: strip)) }
        return FactStyle.styled(BriefingFormat.stripped(fact.line, of: strip), names: fact.names, moves: fact.moves)
    }
}

struct FactGlyph: View {
    let ref: FactRef
    let fact: Fact?
    var size: CGFloat = 26

    var body: some View {
        if let source = NewsSource.named(ref.source) {
            LogoTile(name: source.name, color: source.color)
                .frame(width: size, height: size)
                .clipShape(.circle)
        } else if case .company(let company)? = fact?.payload, company.squareLogoUrl != nil {
            CompanyAvatar(company: company, size: size)
        } else {
            Image(systemName: fact?.detailSymbol ?? ref.kind.symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: size, height: size)
                .background(.tint.opacity(0.12), in: .circle)
        }
    }
}

struct CompanyFactsPanel: View {
    let section: Briefing.Section
    var isWeekend = false
    @State private var universe = Universe.shared

    var body: some View {
        let order = section.facts.compactMap(\.slug).uniqued()
        let grouped = Dictionary(grouping: section.facts, by: { $0.slug ?? "" })
        let blocks = order.filter { slug in
            section.digests[slug] != nil || (grouped[slug] ?? []).contains { ref in
                !BriefingPlanner.quietKinds.contains(ref.kind) && universe.fact(ref.id)?.isRoutine != true
            }
        }
        let quiet = order.filter { !blocks.contains($0) }.compactMap { slug in grouped[slug]?.first { $0.kind == .move } }
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(blocks.enumerated()), id: \.element) { index, slug in
                if index > 0 {
                    Divider()
                }
                CompanyBlock(refs: grouped[slug] ?? [], digest: section.digests[slug])
            }
            if !quiet.isEmpty {
                if !blocks.isEmpty {
                    Divider()
                }
                QuietLine(refs: quiet, isWeekend: isWeekend)
            }
        }
        .panel()
    }
}

private struct CompanyBlock: View {
    let refs: [FactRef]
    let digest: Briefing.Digest?
    @State private var universe = Universe.shared

    var body: some View {
        let moveRef = refs.first { $0.kind == .move }
        let move = moveRef.flatMap { universe.fact($0.id) }
        let first = refs.first
        let company: Company = {
            if case .company(let payload)? = (move ?? first.flatMap { universe.fact($0.id) })?.payload {
                return payload
            }
            return Company(name: first?.company ?? first?.slug ?? "", slug: first?.slug, squareLogoUrl: nil)
        }()
        let others = refs.filter { $0.kind != .move && $0.id != digest?.ref.id && !BriefingPlanner.quietKinds.contains($0.kind) }
        let figures = refs.filter { [.figure, .sector].contains($0.kind) }
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink {
                CompanyView(company: company)
            } label: {
                HStack(spacing: 12) {
                    CompanyAvatar(company: company, size: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: company.name)
                            .font(.headline)
                            .lineLimit(1)
                        if let detail = move?.detail {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: move?.detailSymbol ?? "info.circle")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tint)
                                Text(verbatim: detail)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        } else if let value = move?.value {
                            Text(verbatim: value)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 3) {
                        if let change = move?.moves.first {
                            PercentChange(percent: change.value)
                                .font(.subheadline)
                        }
                        if move?.detail != nil, let value = move?.value {
                            Text(verbatim: value)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if let digest {
                DigestView(digest: digest)
                    .padding(.leading, 52)
            }
            ForEach(others.prefix(digest == nil ? 4 : 3)) { ref in
                FactLine(ref: ref, strip: company.name)
                    .padding(.leading, 52)
            }
            ForEach(figures) { ref in
                FactLine(ref: ref, strip: company.name)
                    .padding(.leading, 52)
            }
        }
    }
}

private struct QuietLine: View {
    let refs: [FactRef]
    var isWeekend = false
    @State private var universe = Universe.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let facts = refs.compactMap { universe.fact($0.id) }
        let parts = facts.compactMap { fact -> String? in
            guard let name = fact.names.first, let move = fact.moves.first else { return nil }
            return "\(name) \(move.text)"
        }
        if !parts.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "moon.zzz")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 26, height: 26)
                    .background(.tint.opacity(0.12), in: .circle)
                let joined = parts.joined(separator: ", ")
                let resource = isWeekend ? LocalizedStringResource("Nothing new since Friday: \(joined)", locale: locale) : LocalizedStringResource("Quiet today: \(joined)", locale: locale)
                Text(FactStyle.styled(String(localized: resource), names: facts.compactMap(\.names.first), moves: facts.flatMap(\.moves)))
                    .font(.subheadline)
            }
        }
    }
}

struct MarketPanel: View {
    let section: Briefing.Section
    @State private var universe = Universe.shared
    @State private var desk = MarketDesk.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let refs = section.facts
        let index = desk.indexes.first { $0.symbol == "OMXC25" }
        let movers = refs.filter { $0.kind == .move }
        let rest = refs.filter { ![.index, .breadth, .sector, .move].contains($0.kind) }
        let lines = index.map { MarketExplainer(desk: desk, index: $0, locale: locale).lines } ?? []
        VStack(alignment: .leading, spacing: 14) {
            if let index, let change = index.priceData?.diff1dprc {
                NavigationLink {
                    IndexOverview(index: index)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: "C25")
                                .font(.headline)
                            if let value = index.priceData?.livePrice {
                                Text(verbatim: value.formatted(.number.precision(.fractionLength(2)).locale(locale)))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                        Spacer(minLength: 8)
                        PercentChange(percent: change)
                            .font(.title3)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if !lines.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(lines) { line in
                        ExplainerRow(line: line)
                    }
                }
            }
            if !movers.isEmpty {
                Divider()
                ForEach(movers) { ref in
                    StockLine(ref: ref)
                }
            }
            if !rest.isEmpty {
                Divider()
                ForEach(rest) { ref in
                    FactLine(ref: ref)
                }
            }
        }
        .panel()
    }
}

struct StockLine: View {
    let ref: FactRef
    @State private var universe = Universe.shared

    var body: some View {
        let fact = universe.fact(ref.id)
        NavigationLink {
            FactDestination(ref: ref)
        } label: {
            HStack(spacing: 12) {
                FactGlyph(ref: ref, fact: fact, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: ref.company ?? fact?.names.first ?? ref.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if let detail = fact?.detail {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: fact?.detailSymbol ?? "info.circle")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tint)
                            Text(verbatim: detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    } else if let value = fact?.value {
                        Text(verbatim: value)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                Spacer(minLength: 8)
                if let change = fact?.moves.first {
                    PercentChange(percent: change.value)
                        .font(.subheadline)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct AgendaPanel: View {
    let section: Briefing.Section
    @State private var showsAll = false

    var body: some View {
        let shown = showsAll ? section.facts : Array(section.facts.prefix(3))
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, ref in
                if index > 0 {
                    Divider()
                }
                AgendaLine(ref: ref)
            }
            if shown.count < section.facts.count {
                Divider()
                Button {
                    withAnimation(.smooth) {
                        showsAll = true
                    }
                } label: {
                    HStack {
                        Text("Show all")
                        Text(section.facts.count, format: .number)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .font(.subheadline.weight(.semibold))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .panel()
    }
}

private struct AgendaLine: View {
    let ref: FactRef
    @State private var universe = Universe.shared
    @State private var holdings = Holdings.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let fact = universe.fact(ref.id)
        let primary = ref.company ?? (ref.kind == .macro ? ref.source : ref.title)
        let hasTime = [.webcast, .morgenbors, .macro].contains(ref.kind)
        NavigationLink {
            FactDestination(ref: ref)
        } label: {
            HStack(spacing: 14) {
                DateTile(date: ref.date, showsMonth: true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(verbatim: primary)
                            .font(.headline)
                            .lineLimit(1)
                        if fact?.ring == .own {
                            Image(systemName: "star.fill")
                                .font(.caption2)
                                .foregroundStyle(.tint)
                                .accessibilityLabel(Text("Your stocks"))
                        }
                    }
                    Text(verbatim: BriefingFormat.stripped(fact?.line ?? ref.title, of: ref.company))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if let detail = fact?.detail, ref.kind == .calendar {
                        Text(verbatim: detail)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                    if case .event(let event)? = fact?.payload, let dividend = event.dividend, let holding = holdings.holding(ref.slug) {
                        Text("\((dividend * holding.shares).formatted(.currency(code: holding.currency).precision(.fractionLength(0)).locale(locale))) for your \(holding.shares.formatted(.number.precision(.fractionLength(0...2)).locale(locale))) shares")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                    if hasTime {
                        Text(verbatim: ref.date.formatted(.dateTime.hour().minute().locale(locale)))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct MediaPanel: View {
    let section: Briefing.Section
    @State private var universe = Universe.shared

    var body: some View {
        let mentions = section.facts.filter { $0.kind == .mention }
        let buzz = section.facts.filter { $0.kind == .buzz }
        let themes = section.facts.filter { $0.kind == .theme }
        VStack(alignment: .leading, spacing: 14) {
            if !themes.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(themes) { ref in
                            let fact = universe.fact(ref.id)
                            NavigationLink {
                                FactDestination(ref: ref)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: fact?.detailSymbol ?? "tag")
                                    Text(verbatim: fact?.names.first ?? ref.title)
                                    if let count = fact?.value {
                                        Text(verbatim: count)
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                    }
                                }
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(.quaternary.opacity(0.6), in: .capsule)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                if !mentions.isEmpty || !buzz.isEmpty {
                    Divider()
                }
            }
            ForEach(Array(mentions.enumerated()), id: \.element.id) { index, ref in
                if index > 0 {
                    Divider()
                }
                if case .headline(let headline)? = universe.fact(ref.id)?.payload {
                    MentionRow(headline: headline)
                } else {
                    FactLine(ref: ref)
                }
            }
            if !buzz.isEmpty {
                if !mentions.isEmpty {
                    Divider()
                }
                ForEach(buzz) { ref in
                    StockLine(ref: ref)
                }
            }
        }
        .panel()
    }
}

struct HCAPanel: View {
    let section: Briefing.Section
    @State private var universe = Universe.shared

    var body: some View {
        let roundup = section.digests[Briefing.roundup]
        let events = section.facts.filter { [.webcast, .morgenbors].contains($0.kind) }.sorted { $0.date < $1.date }
        let texts = section.facts.filter { [.hcaPost, .hcaReport].contains($0.kind) && $0.id != roundup?.ref.id }
        VStack(alignment: .leading, spacing: 14) {
            if let roundup {
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: roundup.ref.title)
                        .font(.subheadline.weight(.semibold))
                    DigestView(digest: roundup)
                }
                if !events.isEmpty || !texts.isEmpty {
                    Divider()
                }
            }
            ForEach(Array(events.enumerated()), id: \.element.id) { index, ref in
                if index > 0 {
                    Divider()
                }
                WebcastLine(ref: ref)
            }
            ForEach(Array(texts.enumerated()), id: \.element.id) { index, ref in
                if index > 0 || !events.isEmpty {
                    Divider()
                }
                if case .report(let report)? = universe.fact(ref.id)?.payload {
                    NewsLine(report: report)
                } else {
                    FactLine(ref: ref)
                }
            }
        }
        .panel()
    }
}

private struct WebcastLine: View {
    let ref: FactRef
    @State private var universe = Universe.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let fact = universe.fact(ref.id)
        let presentation: Presentation? = {
            if case .presentation(let value)? = fact?.payload { return value }
            return nil
        }()
        NavigationLink {
            FactDestination(ref: ref)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                ContentImage(url: presentation?.imgUrl)
                    .frame(width: 72, height: 48)
                    .clipShape(.rect(cornerRadius: 8))
                    .overlay {
                        if presentation?.imgUrl == nil {
                            PlayBadge(size: 24)
                        }
                    }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        if presentation?.isLive == true {
                            LiveBadge()
                        }
                        Text(verbatim: Browse.day(ref.date, locale: locale) + ", " + ref.date.formatted(.dateTime.hour().minute().locale(locale)))
                        if presentation?.isSample == true {
                            DemoBadge()
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    Text(verbatim: ref.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let fact, let extra = fact.line.components(separatedBy: " (").dropFirst().last, fact.line.hasSuffix(")") {
                        Text(verbatim: String(extra.dropLast()))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct FactsPanel: View {
    let section: Briefing.Section

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(section.facts.enumerated()), id: \.element.id) { index, ref in
                if index > 0 {
                    Divider()
                }
                FactLine(ref: ref)
            }
        }
        .panel()
    }
}
