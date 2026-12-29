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
    @AppStorage(RadarProfile.key) private var profile = RadarProfile.investor
    @AppStorage(RadarProfile.staffKey) private var isStaff = false
    @Environment(\.locale) private var locale

    var body: some View {
        let shown = store.shown
        let isWorking = store.phase != .idle
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(shown?.variant.title ?? BriefingVariant.current().title)
                        .font(.title.weight(.bold))
                    HStack(spacing: 8) {
                        Text(verbatim: BriefingFormat.dateLine(shown?.createdAt ?? .now, locale: locale))
                            .font(.subheadline)
                            .opacity(0.75)
                        if Demo.isOn {
                            DemoBadge()
                        }
                    }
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
                BriefingStats()
                if store.phase == .writing, store.steps > 0 {
                    AIProgress(step: store.step, steps: store.steps, fill: AnyShapeStyle(.foreground))
                        .font(.caption)
                } else if let note = store.note, !isWorking {
                    Text(note)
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
        .onChange(of: isStaff) {
            store.start(locale: locale, force: false)
        }
        .onChange(of: watchlist.companies) {
            store.start(locale: locale, force: false)
        }
    }
}

struct BriefingStats: View {
    @State private var watchlist = Watchlist.shared
    @State private var radar = RadarStore.shared
    @State private var desk = MarketDesk.shared
    @State private var holdings = Holdings.shared
    @Environment(\.locale) private var locale

    var body: some View {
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
    @State private var universe = Universe.shared
    @State private var inbox = RadarInbox.shared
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
                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 18) {
                                HStack(alignment: .top, spacing: 12) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(verbatim: BriefingFormat.dateLine(shown.createdAt, locale: locale))
                                            .font(.subheadline)
                                            .opacity(0.75)
                                        Text("Built from \(shown.factCount) facts from \(shown.sourceCount) sources")
                                            .font(.caption)
                                            .opacity(0.75)
                                        if Demo.isOn {
                                            DemoBadge()
                                        }
                                    }
                                    Spacer(minLength: 12)
                                    if shown.isWritten || store.phase == .writing {
                                        Image(systemName: "apple.intelligence")
                                            .font(.title3)
                                            .symbolEffect(.pulse, isActive: store.phase == .writing)
                                            .frame(height: 34)
                                            .accessibilityLabel(Text("Written by Apple Intelligence on your iPhone"))
                                    }
                                    Button {
                                        store.start(locale: locale, force: true)
                                    } label: {
                                        Image(systemName: "arrow.clockwise")
                                            .font(.footnote.weight(.semibold))
                                            .symbolEffect(.rotate, options: .repeat(.continuous), isActive: isWorking)
                                            .frame(width: 34, height: 34)
                                            .background(.white.opacity(0.16), in: .circle)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(isWorking)
                                    .accessibilityLabel(Text("New briefing"))
                                }
                                Text(verbatim: shown.headline)
                                    .font(.title2.weight(.semibold))
                                    .fixedSize(horizontal: false, vertical: true)
                                BriefingStats()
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
                                if inbox.unread > 0 {
                                    NavigationLink {
                                        RadarLedgerPage()
                                    } label: {
                                        HStack(spacing: 8) {
                                            Label {
                                                Text("Since last time: \(inbox.unread) unread")
                                                    .multilineTextAlignment(.leading)
                                            } icon: {
                                                Image(systemName: "tray.full")
                                            }
                                            Image(systemName: "chevron.right")
                                                .font(.caption.weight(.semibold))
                                                .opacity(0.75)
                                        }
                                        .font(.subheadline.weight(.medium))
                                        .contentShape(.rect)
                                    }
                                    .buttonStyle(.plain)
                                }
                                if store.phase == .writing, store.steps > 0 {
                                    AIProgress(step: store.step, steps: store.steps, fill: AnyShapeStyle(.foreground))
                                        .font(.caption)
                                } else if let note = store.note, !isWorking {
                                    Text(note)
                                        .font(.caption)
                                        .opacity(0.75)
                                }
                            }
                            .foregroundStyle(.white)
                            .padding(20)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.accentColor, in: .rect(cornerRadius: 28))
                            .animation(.smooth, value: shown)
                            if shown.sections.count > 1 {
                                ScrollView(.horizontal) {
                                    HStack(spacing: 8) {
                                        ForEach(shown.sections) { section in
                                            Button {
                                                withAnimation(.smooth) {
                                                    proxy.scrollTo(section.id, anchor: .top)
                                                }
                                            } label: {
                                                Label(section.title, systemImage: section.kind.symbol)
                                                    .font(.subheadline.weight(.semibold))
                                                    .padding(.horizontal, 14)
                                                    .padding(.vertical, 9)
                                                    .card(cornerRadius: 20)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                                .scrollIndicators(.hidden)
                                .scrollClipDisabled()
                            }
                        }
                        ForEach(shown.sections) { section in
                            BriefingSectionBlock(section: section, summary: shown.overview?.first { $0.kind == section.kind }?.text, isWeekend: shown.variant == .weekend)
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

struct BriefingSectionBlock: View {
    let section: Briefing.Section
    var summary: String? = nil
    var isWeekend = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: section.title)
                    .font(.title3.weight(.bold))
                if let summary, !summary.isEmpty {
                    Text(verbatim: summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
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
