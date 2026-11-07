import SwiftUI

enum BriefingFormat {
    static func dateLine(_ date: Date, locale: Locale) -> String {
        let day = date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
        let time = date.formatted(.dateTime.hour().minute().locale(locale))
        return Browse.sentence(day, locale: locale) + ", " + time
    }

    static func when(_ date: Date, locale: Locale) -> String {
        if Calendar.current.isDateInToday(date) {
            return date.formatted(.dateTime.hour().minute().locale(locale))
        }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(locale))
    }

    static func stripped(_ line: String, of name: String?) -> String {
        guard let name, !name.isEmpty else { return line }
        for separator in [", ", ": ", " "] where line.hasPrefix(name + separator) {
            let rest = String(line.dropFirst(name.count + separator.count))
            return Browse.sentence(rest, locale: .current)
        }
        return line
    }
}

struct BriefingPane: View {
    @State private var store = BriefingStore.shared
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared
    @State private var desk = MarketDesk.shared
    @State private var holdings = Holdings.shared
    @AppStorage(RadarProfile.key) private var profile = RadarProfile.investor
    @Environment(\.locale) private var locale

    var body: some View {
        let shown = store.shown
        let isWorking = store.phase != .idle
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(shown?.variant.title ?? BriefingVariant.current().title)
                        .font(.title.weight(.bold))
                    Text(verbatim: BriefingFormat.dateLine(shown?.createdAt ?? .now, locale: locale))
                        .font(.subheadline)
                        .opacity(0.75)
                }
                Spacer(minLength: 12)
                if shown?.isWritten == true || store.phase == .writing {
                    Image(systemName: "apple.intelligence")
                        .font(.title3)
                        .symbolEffect(.pulse, isActive: store.phase == .writing)
                        .accessibilityLabel(Text("Written by Apple Intelligence on your iPhone"))
                }
            }
            Spacer(minLength: 16)
            if let shown {
                VStack(alignment: .leading, spacing: 14) {
                    Text(verbatim: shown.headline)
                        .font(.title2.weight(.semibold))
                        .lineLimit(3)
                        .minimumScaleFactor(0.85)
                    ForEach(shown.points.prefix(2)) { point in
                        PanePoint(point: point)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    if let watch = shown.watch, !watch.isEmpty {
                        Label {
                            Text(verbatim: watch)
                                .lineLimit(3)
                        } icon: {
                            Image(systemName: "eye")
                        }
                        .font(.subheadline.weight(.medium))
                    }
                }
                .animation(.smooth, value: shown)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(0..<4, id: \.self) { line in
                        RoundedRectangle(cornerRadius: 6)
                            .fill(.white.opacity(0.18))
                            .frame(height: 14)
                            .frame(maxWidth: line == 0 ? 220 : .infinity, alignment: .leading)
                    }
                }
                .phaseAnimator([0.5, 1]) { content, opacity in
                    content.opacity(opacity)
                }
            }
            Spacer(minLength: 16)
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    if let change = desk.indexes.first(where: { $0.symbol == "OMXC25" })?.priceData?.diff1dprc {
                        PaneStat(title: Text(verbatim: "C25"), change: change, detail: desk.indexes.first { $0.symbol == "OMXC25" }?.priceData?.livePrice.map { $0.formatted(.number.precision(.fractionLength(2)).locale(locale)) })
                    }
                    if let summary = Holdings.summary(holdings.positions(stocks: MediaBarometer.stocks(desk.stocks), details: radar.details)), let percent = summary.dayPercent {
                        PaneStat(title: Text("Your portfolio"), change: percent, detail: summary.dayChange.formatted(.currency(code: summary.currency).sign(strategy: .always()).precision(.fractionLength(0)).locale(locale)))
                    } else if let own = ownStats() {
                        PaneStat(title: Text("Your stocks"), change: own.average, detail: String(localized: LocalizedStringResource("\(own.up) up, \(own.down) down", locale: locale)))
                    }
                }
                if store.phase == .writing, store.steps > 0 {
                    Text("Writing \(store.step) of \(store.steps)")
                        .font(.caption)
                        .opacity(0.75)
                } else if let note = store.note, !isWorking {
                    Text(note)
                        .font(.caption)
                        .opacity(0.75)
                } else if let shown {
                    Text("\(watchlist.companies.count) companies, \(shown.factCount) facts from \(shown.sourceCount) sources")
                        .font(.caption)
                        .opacity(0.75)
                }
                HStack(spacing: 10) {
                    if shown != nil {
                        NavigationLink {
                            BriefingPage()
                        } label: {
                            Label("Read briefing", systemImage: "text.alignleft")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .foregroundStyle(Color.accentColor)
                                .background(.white, in: .capsule)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Spacer(minLength: 0)
                    }
                    Button {
                        store.start(locale: locale, force: true)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.body.weight(.semibold))
                            .symbolEffect(.rotate, options: .repeat(.continuous), isActive: isWorking)
                            .frame(width: 50, height: 50)
                            .background(.white.opacity(0.16), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .disabled(isWorking)
                    .accessibilityLabel(Text("New briefing"))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            store.start(locale: locale, force: false)
        }
        .onChange(of: profile) {
            store.start(locale: locale, force: false)
        }
    }

    private func ownStats() -> (average: Double, up: Int, down: Int)? {
        let stocks = MediaBarometer.stocks(desk.stocks)
        let changes = watchlist.companies.compactMap { company -> Double? in
            guard let slug = company.slug else { return nil }
            return stocks[slug]?.priceData?.diff1dPercentage ?? radar.details[slug]?.defaultInstrument?.priceData?.diff1dPercentage
        }
        guard !changes.isEmpty else { return nil }
        return (changes.reduce(0, +) / Double(changes.count), changes.filter { $0 > 0 }.count, changes.filter { $0 < 0 }.count)
    }
}

struct PanePoint: View {
    let point: Briefing.Point

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: point.label)
                .font(.caption.weight(.bold))
                .opacity(0.7)
            Text(verbatim: point.text)
                .font(.subheadline)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PaneStat: View {
    let title: Text
    let change: Double
    let detail: String?
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            title
                .font(.caption.weight(.semibold))
                .opacity(0.75)
            HStack(spacing: 4) {
                Image(systemName: change >= 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                    .font(.caption)
                Text(verbatim: (change / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(2)).locale(locale)))
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .monospacedDigit()
            }
            .foregroundStyle(change >= 0 ? Color.green.mix(with: .white, by: 0.25) : Color.red.mix(with: .white, by: 0.3))
            if let detail {
                Text(verbatim: detail)
                    .font(.caption)
                    .opacity(0.75)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.14), in: .rect(cornerRadius: 18))
    }
}

struct BriefingPage: View {
    @State private var store = BriefingStore.shared
    @State private var speaker = BriefingSpeaker.shared
    @State private var universe = Universe.shared
    @AppStorage(RadarProfile.key) private var profile = RadarProfile.investor
    @State private var isChoosingProfile = false
    @Environment(\.locale) private var locale

    var body: some View {
        let shown = store.shown
        let isWorking = store.phase != .idle
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 36) {
                    if let shown {
                        VStack(alignment: .leading, spacing: 18) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(verbatim: BriefingFormat.dateLine(shown.createdAt, locale: locale))
                                        .font(.subheadline)
                                        .opacity(0.75)
                                    Text("Built from \(shown.factCount) facts from \(shown.sourceCount) sources")
                                        .font(.caption)
                                        .opacity(0.75)
                                }
                                Spacer(minLength: 12)
                                if shown.isWritten || store.phase == .writing {
                                    Image(systemName: "apple.intelligence")
                                        .font(.title3)
                                        .symbolEffect(.pulse, isActive: store.phase == .writing)
                                        .accessibilityLabel(Text("Written by Apple Intelligence on your iPhone"))
                                }
                            }
                            if let overview = shown.overview, !overview.isEmpty {
                                VStack(alignment: .leading, spacing: 14) {
                                    ForEach(overview) { line in
                                        if let section = shown.sections.first(where: { $0.kind == line.kind }) {
                                            Button {
                                                withAnimation(.smooth) {
                                                    proxy.scrollTo(section.id, anchor: .top)
                                                }
                                            } label: {
                                                OverviewRow(title: section.title, line: line)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                            if let watch = shown.watch, !watch.isEmpty {
                                NavigationLink {
                                    if let ref = shown.watchRef {
                                        FactDestination(ref: ref)
                                    }
                                } label: {
                                    Label {
                                        Text(verbatim: watch)
                                            .multilineTextAlignment(.leading)
                                    } icon: {
                                        Image(systemName: "eye")
                                    }
                                    .font(.subheadline.weight(.medium))
                                }
                                .buttonStyle(.plain)
                                .disabled(shown.watchRef == nil)
                            }
                            if store.phase == .writing, store.steps > 0 {
                                Text("Writing \(store.step) of \(store.steps)")
                                    .font(.caption)
                                    .opacity(0.75)
                            } else if let note = store.note, !isWorking {
                                Text(note)
                                    .font(.caption)
                                    .opacity(0.75)
                            }
                            HStack(spacing: 12) {
                                if let briefing = store.briefing, !isWorking {
                                    let listen: LocalizedStringKey = speaker.isSpeaking ? "Stop" : "Listen"
                                    Button {
                                        speaker.toggle(briefing.spoken, locale: locale)
                                    } label: {
                                        Label(listen, systemImage: speaker.isSpeaking ? "stop.fill" : "play.fill")
                                            .font(.subheadline.weight(.semibold))
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 9)
                                            .foregroundStyle(Color.accentColor)
                                            .background(.white, in: .capsule)
                                            .contentTransition(.symbolEffect(.replace))
                                    }
                                    .buttonStyle(.plain)
                                }
                                Spacer(minLength: 0)
                                Button {
                                    store.start(locale: locale, force: true)
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.subheadline.weight(.semibold))
                                        .symbolEffect(.rotate, options: .repeat(.continuous), isActive: isWorking)
                                        .frame(width: 36, height: 36)
                                        .background(.white.opacity(0.16), in: .circle)
                                }
                                .buttonStyle(.plain)
                                .disabled(isWorking)
                                .accessibilityLabel(Text("New briefing"))
                            }
                        }
                        .foregroundStyle(.white)
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.accentColor, in: .rect(cornerRadius: 28))
                        .animation(.smooth, value: shown)
                        ForEach(shown.sections) { section in
                            BriefingSectionBlock(section: section, isWeekend: shown.variant == .weekend)
                                .id(section.id)
                        }
                        AskRadarSection()
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
        }
        .background(Color(.canvas))
        .pageTitle(Text(shown?.variant.title ?? BriefingVariant.current().title))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isChoosingProfile = true
                } label: {
                    Label(profile.title, systemImage: profile.symbol)
                        .font(.subheadline.weight(.semibold))
                }
                .accessibilityLabel(Text("Profile"))
            }
        }
        .sheet(isPresented: $isChoosingProfile) {
            ProfileSheet()
        }
        .task {
            await universe.load(locale: locale)
            store.start(locale: locale, force: store.shown?.overview == nil)
        }
    }
}

private struct OverviewRow: View {
    let title: String
    let line: Briefing.Overview

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: line.kind.symbol)
                .font(.footnote.weight(.semibold))
                .frame(width: 30, height: 30)
                .background(.white.opacity(0.14), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.caption.weight(.bold))
                    .opacity(0.7)
                Text(verbatim: line.text)
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.bold))
                .opacity(0.6)
                .padding(.top, 9)
        }
        .contentShape(.rect)
    }
}

struct BriefingSectionBlock: View {
    let section: Briefing.Section
    var isWeekend = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: section.title)
                .font(.title3.weight(.bold))
                .padding(.horizontal, 4)
            switch section.kind {
            case .stocks, .clients:
                CompanyFactsPanel(section: section, isWeekend: isWeekend)
            case .earnings:
                EarningsPanel(section: section)
            case .market:
                MarketPanel(section: section)
            case .today:
                AgendaPanel(section: section)
            case .media:
                MediaPanel(section: section)
            case .hca:
                HCAPanel(section: section)
            case .analysis:
                FactsPanel(section: section)
            }
        }
    }
}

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
            LogoTile(logo: source.logo, color: source.color)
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

private struct CompanyFactsPanel: View {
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

private struct MarketPanel: View {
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
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: line.symbol)
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(line.tint)
                                .frame(width: 18)
                            Text(line.text)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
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

private struct AgendaPanel: View {
    let section: Briefing.Section

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(section.facts.enumerated()), id: \.element.id) { index, ref in
                if index > 0 {
                    Divider()
                }
                AgendaLine(ref: ref)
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

private struct MediaPanel: View {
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

private struct HCAPanel: View {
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

private struct FactsPanel: View {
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

struct PointRow: View {
    let point: Briefing.Point
    var onNavy = false
    var showsSources = true
    @State private var isShowingSources = false
    @State private var universe = Universe.shared

    var body: some View {
        let facts = point.sources.compactMap { universe.fact($0.id) }
        let names = (facts.flatMap(\.names) + point.sources.compactMap(\.company)).uniqued()
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: point.label)
                .font(.caption.weight(.bold))
                .foregroundStyle(onNavy ? AnyShapeStyle(.white.opacity(0.7)) : AnyShapeStyle(.tint))
            Text(FactStyle.styled(point.text, names: names, moves: onNavy ? [] : facts.flatMap(\.moves)))
                .font(.subheadline)
            if showsSources, !point.sources.isEmpty {
                Button {
                    isShowingSources = true
                } label: {
                    HStack(spacing: 6) {
                        SourceGlyphs(refs: point.sources, onNavy: onNavy)
                        Text("\(point.sources.count) sources")
                            .font(.caption.weight(.semibold))
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(onNavy ? AnyShapeStyle(.white.opacity(0.75)) : AnyShapeStyle(.secondary))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $isShowingSources) {
                    SourcesSheet(title: point.label, text: point.text, sources: point.sources)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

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
