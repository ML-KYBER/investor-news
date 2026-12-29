import Charts
import SwiftUI

struct RadarPane: View {
    @State private var period = RadarPeriod.today
    @State private var watchlist = Watchlist.shared
    @State private var isAdding = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if watchlist.companies.isEmpty {
                FollowInvite {
                    isAdding = true
                }
                .transition(.opacity)
            } else {
                Picker(selection: $period) {
                    ForEach(RadarPeriod.allCases) { period in
                        Text(period.label)
                            .tag(period)
                    }
                } label: {
                    Text("Period")
                }
                .pickerStyle(.segmented)
                .environment(\.colorScheme, .dark)
                if period == .today {
                    BriefingPane()
                        .transition(.opacity)
                } else {
                    PeriodPane(period: period)
                        .id(period)
                        .transition(.opacity)
                }
            }
        }
        .animation(.smooth(duration: 0.25), value: period)
        .animation(.smooth(duration: 0.5), value: watchlist.companies.isEmpty)
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.accentColor, in: .rect(cornerRadius: 28))
        .sheet(isPresented: $isAdding) {
            CompanyPicker()
        }
    }
}

enum PeriodFormat {
    static func range(_ period: RadarPeriod, now: Date = .now, locale: Locale) -> String {
        let L = Localizer(locale: locale)
        let style = period == .year ? Date.FormatStyle.dateTime.day().month(.abbreviated).year() : Date.FormatStyle.dateTime.day().month(.abbreviated)
        let start = period.start(now: now).formatted(style.locale(locale))
        let end = now.formatted(style.locale(locale))
        return L("\(start) to \(end)")
    }
}

struct PeriodPane: View {
    let period: RadarPeriod
    @State private var store = PeriodStore.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let L = Localizer(locale: locale)
        let report = store.reports[period]
        let busy = store.isBusy(period)
        let fetching = busy && store.phase == .loading && report?.covered != true
        let shown = !fetching && report?.hasData == true ? report : nil
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(period.title)
                        .font(.title.weight(.bold))
                    HStack(spacing: 8) {
                        Text(verbatim: PeriodFormat.range(period, locale: locale))
                            .font(.subheadline)
                            .opacity(0.75)
                        if shown?.hasSamples == true {
                            DemoBadge()
                        }
                    }
                }
                Spacer(minLength: 12)
                if shown?.isWritten(store.points) == true || (busy && store.phase == .writing) {
                    Image(systemName: "apple.intelligence")
                        .font(.title3)
                        .symbolEffect(.pulse, isActive: busy && store.phase == .writing)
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
                    ForEach(shown.points) { point in
                        PanePoint(point: point)
                    }
                }
                .animation(.smooth, value: shown.headline)
            } else {
                PeriodLoadingView(period: period)
            }
            Spacer(minLength: 16)
            VStack(alignment: .leading, spacing: 14) {
                if let shown {
                    HStack(spacing: 10) {
                        if let average = shown.average {
                            PaneStat(title: Text("The portfolio"), change: average, detail: L("\(shown.up) up, \(shown.down) down"))
                        }
                        if let index = shown.index {
                            PaneStat(title: Text(verbatim: "C25"), change: index, detail: period == .year ? shown.indexYTD.map { L("\(L.signed($0)) this year") } : nil)
                        }
                    }
                }
                caption(shown, busy: busy)
                    .font(.caption)
                    .opacity(0.75)
                HStack(spacing: 10) {
                    if shown != nil {
                        NavigationLink {
                            PeriodPage(period: period)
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
                        store.start(period, locale: locale, force: true)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.body.weight(.semibold))
                            .symbolEffect(.rotate, options: .repeat(.continuous), isActive: busy)
                            .frame(width: 50, height: 50)
                            .background(.white.opacity(0.16), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .disabled(busy)
                    .accessibilityLabel(Text("Update"))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: period) {
            store.start(period, locale: locale)
        }
    }

    @ViewBuilder
    private func caption(_ report: PeriodReport?, busy: Bool) -> some View {
        let L = Localizer(locale: locale)
        if busy, store.phase == .loading, report != nil {
            Text("Updating \(store.done) of \(store.total)")
        } else if busy, store.phase == .writing, store.steps > 0 {
            AIProgress(step: store.step, steps: store.steps, fill: AnyShapeStyle(.foreground))
        } else if let note = store.note, store.period == period, !busy {
            Text(note)
        } else if let report {
            Text(verbatim: L("\(report.companies.count) companies, \(report.announcements) announcements and \(report.mentions) articles"))
        }
    }
}

struct PeriodLoadingView: View {
    let period: RadarPeriod
    @State private var store = PeriodStore.shared
    @State private var watchlist = Watchlist.shared

    var body: some View {
        let companies = Array(watchlist.companies.filter { $0.slug != nil }.prefix(18))
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 30, weight: .semibold))
                .symbolEffect(.variableColor.iterative.reversing, options: .repeat(.continuous))
            Text(period.loading)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 38, maximum: 44), spacing: 10)], alignment: .leading, spacing: 10) {
                ForEach(companies, id: \.self) { company in
                    let done = company.slug.map { store.finished.contains($0) } == true
                    CompanyAvatar(company: company, size: 38)
                        .opacity(done ? 1 : 0.35)
                        .scaleEffect(done ? 1 : 0.9)
                        .overlay(alignment: .bottomTrailing) {
                            if done {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption)
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .green)
                                    .offset(x: 3, y: 3)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .animation(.spring(duration: 0.45, bounce: 0.3), value: done)
                }
            }
            if store.total > 0 {
                ProgressView(value: Double(store.done), total: Double(store.total))
                    .tint(.white)
                    .animation(.smooth, value: store.done)
                Text("\(store.done) of \(store.total) companies")
                    .font(.caption)
                    .opacity(0.75)
                    .monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PeriodPage: View {
    let period: RadarPeriod
    @State private var store = PeriodStore.shared
    @State private var universe = Universe.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let report = store.reports[period]
        let fetching = store.isBusy(period) && store.phase == .loading && report?.covered != true
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if let report, report.hasData, !fetching {
                    PeriodHero(report: report)
                    PeriodDevelopment(report: report)
                    VStack(alignment: .leading, spacing: 14) {
                        PeriodHeader(title: "The companies")
                        ForEach(report.companies.sorted { $0.score > $1.score }) { row in
                            CompanyPeriodCard(row: row, period: period)
                        }
                    }
                    upcoming
                    PeriodMedia(report: report)
                    PeriodResearch(report: report)
                    PeriodFootnote(report: report)
                } else {
                    PeriodLoadingView(period: period)
                        .foregroundStyle(.white)
                        .padding(20)
                        .background(Color.accentColor, in: .rect(cornerRadius: 28))
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text(period.title))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.start(period, locale: locale, force: true)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .symbolEffect(.rotate, options: .repeat(.continuous), isActive: store.isBusy(period))
                }
                .disabled(store.isBusy(period))
                .accessibilityLabel(Text("Update"))
            }
        }
        .task {
            store.start(period, locale: locale)
            await universe.load(locale: locale)
        }
    }

    @ViewBuilder
    private var upcoming: some View {
        let today = Calendar.current.startOfDay(for: .now)
        let end = today.addingTimeInterval(period.ahead * 86_400)
        let kinds: Set<FactKind> = [.calendar, .webcast]
        let refs = universe.facts
            .filter { $0.ring == .own && kinds.contains($0.ref.kind) && $0.ref.date >= today && $0.ref.date < end }
            .sorted { $0.ref.date < $1.ref.date }
            .prefix(12)
            .map(\.ref)
        if !refs.isEmpty {
            BriefingSectionBlock(section: Briefing.Section(kind: .today, title: String(localized: LocalizedStringResource("Upcoming", locale: locale)), facts: Array(refs), digests: [:]))
        }
    }
}

private struct PeriodHeader: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.title3.weight(.bold))
            .padding(.horizontal, 4)
    }
}

private struct PeriodHero: View {
    let report: PeriodReport
    @State private var store = PeriodStore.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let L = Localizer(locale: locale)
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(report.period.title)
                    .font(.title.weight(.bold))
                HStack(spacing: 8) {
                    Text(verbatim: PeriodFormat.range(report.period, locale: locale))
                        .font(.subheadline)
                        .opacity(0.75)
                    if report.hasSamples {
                        DemoBadge()
                    }
                }
            }
            Text(verbatim: report.headline)
                .font(.title2.weight(.semibold))
            ForEach(report.points) { point in
                PanePoint(point: point)
            }
            HStack(spacing: 10) {
                if let average = report.average {
                    PaneStat(title: Text("The portfolio"), change: average, detail: L("\(report.up) up, \(report.down) down"))
                }
                if let index = report.index {
                    PaneStat(title: Text(verbatim: "C25"), change: index, detail: nil)
                }
            }
            if report.period == .year, report.averageYTD != nil || report.indexYTD != nil {
                HStack(spacing: 10) {
                    if let ytd = report.averageYTD {
                        PaneStat(title: Text("The portfolio this year"), change: ytd, detail: nil)
                    }
                    if let ytd = report.indexYTD {
                        PaneStat(title: Text("C25 this year"), change: ytd, detail: nil)
                    }
                }
            }
            if store.isBusy(report.period), store.phase == .writing, store.steps > 0 {
                AIProgress(step: store.step, steps: store.steps, fill: AnyShapeStyle(.foreground))
                    .font(.caption)
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor, in: .rect(cornerRadius: 28))
    }
}

private struct PeriodDevelopment: View {
    let report: PeriodReport

    var body: some View {
        let ranked = report.companies.filter { $0.change != nil }.sorted { ($0.change ?? 0) > ($1.change ?? 0) }
        if !ranked.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                PeriodHeader(title: "Development")
                VStack(alignment: .leading, spacing: 16) {
                    if report.portfolioLine.count > 1 {
                        PeriodChart(report: report)
                    }
                    DividedRows(items: ranked) { row in
                        PeriodRankRow(row: row, period: report.period)
                    }
                }
                .panel()
            }
        }
    }
}

private struct PeriodChart: View {
    let report: PeriodReport
    @Environment(\.locale) private var locale

    var body: some View {
        let L = Localizer(locale: locale)
        let portfolio = L("The portfolio")
        Chart {
            RuleMark(y: .value("Start", 100))
                .foregroundStyle(.secondary.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            ForEach(report.indexLine) { point in
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value), series: .value("Series", "C25"))
                    .foregroundStyle(by: .value("Series", "C25"))
                    .lineStyle(StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }
            ForEach(report.portfolioLine) { point in
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value), series: .value("Series", portfolio))
                    .foregroundStyle(by: .value("Series", portfolio))
                    .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            }
        }
        .chartForegroundStyleScale([portfolio: Color.accentColor, "C25": Color.gray])
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxis {
            AxisMarks(position: .trailing) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(verbatim: L.signed(number - 100))
                    }
                }
            }
        }
        .chartLegend(position: .top, alignment: .leading)
        .frame(height: 200)
    }
}

private struct PeriodRankRow: View {
    let row: CompanyPeriod
    let period: RadarPeriod
    @Environment(\.locale) private var locale

    var body: some View {
        let L = Localizer(locale: locale)
        NavigationLink {
            CompanyView(company: row.company)
        } label: {
            HStack(spacing: 12) {
                CompanyAvatar(company: row.company, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: row.company.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if period == .year, let ytd = row.ytd {
                        Text(verbatim: L("\(L.signed(ytd)) this year"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                if let change = row.change {
                    PercentChange(percent: change)
                        .font(.subheadline)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct CompanyPeriodCard: View {
    let row: CompanyPeriod
    let period: RadarPeriod
    @State private var store = PeriodStore.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let L = Localizer(locale: locale)
        let digests = period == .year ? Array(row.targets.prefix(1)) : row.targets
        let digestIDs = Set(digests.map(\.id))
        let telling = row.announcements.filter(\.isTelling)
        let listed = row.announcements.filter { announcement in
            !digestIDs.contains("digest-" + announcement.id) && (period != .year || !announcement.isTelling)
        }
        let total = row.announcements.count + row.routineCount
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink {
                CompanyView(company: row.company)
            } label: {
                HStack(spacing: 12) {
                    CompanyAvatar(company: row.company, size: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: row.company.name)
                            .font(.headline)
                            .lineLimit(1)
                        if let high = row.high, let low = row.low {
                            Text(verbatim: L("High \(CompanyFormat.price(high.price, locale: locale)), low \(CompanyFormat.price(low.price, locale: locale))"))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 8)
                    if let change = row.change {
                        PercentChange(percent: change)
                            .font(.subheadline)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if row.line.count > 2 {
                Sparkline(points: row.line, isUp: (row.change ?? 0) >= 0)
                    .frame(height: 44)
            }
            if let biggest = row.biggest, abs(biggest.change) >= 0.5 {
                Label {
                    Text(verbatim: L("Biggest day: \(L.signed(biggest.change)) on \(L.shortDate(biggest.date))"))
                } icon: {
                    Image(systemName: "bolt")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            ForEach(digests) { target in
                if let points = store.points[target.id] {
                    DigestView(digest: Briefing.Digest(ref: target.ref, points: points), report: target.report)
                }
            }
            if period == .year, !telling.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("The year in short")
                        .font(.subheadline.weight(.semibold))
                    ForEach(telling.prefix(8)) { announcement in
                        PeriodAnnouncementLine(announcement: announcement, point: store.points["digest-" + announcement.id]?.first)
                    }
                }
            }
            if !listed.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    PeriodLabel(title: "Announcements")
                    ForEach(listed.prefix(4)) { announcement in
                        PeriodAnnouncementLine(announcement: announcement)
                    }
                }
            }
            if !row.routine.isEmpty {
                Label {
                    Text(verbatim: L("Routine: \(row.routine.map { "\(L.lowered($0.title)) (\($0.count))" }.joined(separator: ", "))"))
                } icon: {
                    Image(systemName: "tray.full")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            if total > listed.prefix(4).count {
                NavigationLink {
                    PeriodAnnouncementsPage(row: row, period: period)
                } label: {
                    HStack {
                        Text("All \(total) announcements")
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.tint)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if !row.research.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    PeriodLabel(title: "HCA's research")
                    ForEach(row.research.prefix(3)) { report in
                        NewsLine(report: report)
                    }
                }
            }
            if !row.webcasts.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    PeriodLabel(title: "Webcasts")
                    ForEach(row.webcasts.prefix(2)) { presentation in
                        PeriodWebcastLine(presentation: presentation)
                    }
                }
            }
            if !row.mentions.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("In the media: \(row.mentions.count) articles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(row.mentions.prefix(3)) { headline in
                        MentionRow(headline: headline)
                    }
                }
            }
            if period == .week {
                NavigationLink {
                    RadarLedgerPage(company: row.company)
                } label: {
                    HStack {
                        Text("Everything from the past week")
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.tint)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .panel()
    }
}

private struct PeriodLabel: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

struct PeriodAnnouncementLine: View {
    let announcement: Announcement
    var point: String?

    var body: some View {
        NavigationLink {
            ReportDetailView(report: announcement.report, showsImage: false)
        } label: {
            HStack(alignment: .top, spacing: 14) {
                DateTile(date: announcement.report.createdAt, showsMonth: true)
                VStack(alignment: .leading, spacing: 5) {
                    if let kind = announcement.kind {
                        KindTag(kind: kind)
                    }
                    Text(verbatim: point ?? announcement.report.title)
                        .font(.subheadline.weight(point == nil ? .semibold : .regular))
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct PeriodWebcastLine: View {
    let presentation: Presentation

    var body: some View {
        NavigationLink {
            PresentationDetailView(presentation: presentation)
        } label: {
            HStack(alignment: .top, spacing: 14) {
                DateTile(date: presentation.liveTime, showsMonth: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: presentation.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    Label("Webcast", systemImage: "play.rectangle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct PeriodAnnouncementsPage: View {
    let row: CompanyPeriod
    let period: RadarPeriod
    @State private var store = PeriodStore.shared

    var body: some View {
        let start = period.start(now: .now)
        let all = (store.histories[row.slug]?.announcements ?? []).filter { $0.report.createdAt >= start }.sorted { $0.report.createdAt > $1.report.createdAt }
        ScrollView {
            DividedRows(items: all) { announcement in
                PeriodAnnouncementLine(announcement: announcement, point: store.points["digest-" + announcement.id]?.first)
            }
            .panel()
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text(verbatim: row.company.name))
    }
}

private struct PeriodMedia: View {
    let report: PeriodReport

    var body: some View {
        let covered = report.companies.filter { !$0.mentions.isEmpty }.sorted { $0.mentions.count > $1.mentions.count }
        if !covered.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    PeriodHeader(title: "The media")
                    if report.hasSamples {
                        DemoBadge()
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(covered.prefix(6)) { row in
                        HStack(spacing: 12) {
                            CompanyAvatar(company: row.company, size: 28)
                            Text(verbatim: row.company.name)
                                .font(.subheadline)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text("\(row.mentions.count) articles")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
                .panel()
                DividedRows(items: Self.stories(report)) { headline in
                    MentionRow(headline: headline)
                }
                .panel()
            }
        }
    }

    private static func stories(_ report: PeriodReport) -> [Headline] {
        var urls = Set<URL>()
        return Array(report.companies.flatMap(\.mentions)
            .sorted { ($0.outlets.count, $0.date) > ($1.outlets.count, $1.date) }
            .filter { urls.insert($0.url).inserted }
            .prefix(6))
    }
}

private struct PeriodResearch: View {
    let report: PeriodReport

    var body: some View {
        let research = Self.research(report)
        if !research.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                PeriodHeader(title: "HCA's research")
                DividedRows(items: research) { report in
                    NewsLine(report: report)
                }
                .panel()
            }
        }
    }

    private static func research(_ report: PeriodReport) -> [Report] {
        var ids = Set<String>()
        return Array(report.companies.flatMap(\.research)
            .sorted { $0.createdAt > $1.createdAt }
            .filter { ids.insert($0.id).inserted }
            .prefix(10))
    }
}

private struct PeriodFootnote: View {
    let report: PeriodReport
    @Environment(\.locale) private var locale

    var body: some View {
        let L = Localizer(locale: locale)
        VStack(alignment: .leading, spacing: 6) {
            if report.weighted {
                Text("Announcements, research and prices come from Inderes. The portfolio is weighted by your holdings; followed companies without a holding are left out of the curve.")
            } else {
                Text("Announcements, research and prices come from Inderes. The portfolio is equal-weighted, since the app doesn't know the position sizes.")
            }
            if let since = report.archiveSince, since > report.start {
                Text(verbatim: L("News comes from the app's archive, which keeps articles about the followed companies from \(L.shortDate(since))."))
            }
            if let reach = report.reach, reach > report.start, reach < .distantFuture {
                Text(verbatim: L("Announcements are fetched back to \(L.shortDate(reach))."))
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }
}
