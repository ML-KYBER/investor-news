import FoundationModels
import SwiftUI

nonisolated enum BriefingVariant: String, Codable, Sendable {
    case preOpen, morning, midday, evening, weekend

    static func current(now: Date = .now) -> BriefingVariant {
        let calendar = Calendar.current
        if calendar.isDateInWeekend(now) {
            return .weekend
        }
        let hour = calendar.component(.hour, from: now)
        if hour < 9 {
            return .preOpen
        }
        if hour < 12 {
            return .morning
        }
        return hour < 17 ? .midday : .evening
    }

    var sinceClose: Bool {
        self == .weekend || self == .preOpen
    }

    var title: LocalizedStringResource {
        switch self {
        case .preOpen, .morning: "Morning briefing"
        case .midday: "Midday briefing"
        case .evening: "Evening briefing"
        case .weekend: "Weekend briefing"
        }
    }
}

nonisolated struct Briefing: Codable, Equatable, Sendable {
    nonisolated struct Point: Codable, Equatable, Hashable, Identifiable, Sendable {
        var id: String
        var label: String
        var text: String
        var sources: [FactRef]
        var isWritten: Bool
    }

    nonisolated struct Digest: Codable, Equatable, Hashable, Sendable {
        var ref: FactRef
        var points: [String]
    }

    nonisolated enum SectionKind: String, Codable, Sendable {
        case stocks, clients, earnings, market, today, media, hca, analysis

        var symbol: String {
            switch self {
            case .stocks: "star"
            case .clients: "person.2"
            case .earnings: "doc.text.magnifyingglass"
            case .market: "chart.line.uptrend.xyaxis"
            case .today: "calendar"
            case .media: "newspaper"
            case .hca: "text.bubble"
            case .analysis: "number"
            }
        }
    }

    nonisolated struct Overview: Codable, Equatable, Hashable, Identifiable, Sendable {
        var kind: SectionKind
        var text: String

        var id: String { kind.rawValue }
    }

    nonisolated struct Section: Codable, Equatable, Identifiable, Sendable {
        var kind: SectionKind
        var title: String
        var facts: [FactRef]
        var digests: [String: Digest]

        var id: String { kind.rawValue }
    }

    static let roundup = "roundup"

    var headline: String
    var points: [Point]
    var watch: String?
    var watchRef: FactRef?
    var sections: [Section]
    var overview: [Overview]?
    var createdAt: Date
    var language: String
    var profile: String
    var variant: BriefingVariant
    var factCount: Int
    var sourceCount: Int
    var slugs: [String]? = nil

    var isWritten: Bool {
        sections.contains { !$0.digests.isEmpty }
    }

}

nonisolated extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

struct BriefingPlan {
    struct Target {
        let key: String
        let section: Briefing.SectionKind
        let ref: FactRef
        let title: String
        let text: String

        var id: String {
            "digest-" + (ref.contentID ?? ref.id)
        }
    }

    struct Lead {
        let name: String
        let slug: String
        let move: Fact?
        let news: Fact?
        let isTelling: Bool
    }

    let variant: BriefingVariant
    let profile: RadarProfile
    let language: String
    let locale: Locale
    let sections: [Briefing.Section]
    let overview: [Briefing.Overview]
    let targets: [Target]
    let leads: [Lead]
    let market: Briefing.Point?
    let ownLine: Briefing.Point?
    let extra: Briefing.Point?
    let headline: String
    let watch: Fact?
    let agenda: (text: String, ref: FactRef)?
    let factCount: Int
    let sourceCount: Int

    func points(digests: [String: Briefing.Digest]) -> [Briefing.Point] {
        let L = Localizer(locale: locale)
        var points: [Briefing.Point] = []
        for lead in leads.prefix(2) {
            var text = variant.sinceClose ? "" : lead.move.flatMap { move in move.moves.first.map { BriefingPlanner.phrase(lead.name, change: $0.value, variant: variant, locale: locale) + "." } } ?? ""
            var sources = variant.sinceClose ? [] : lead.move.map { [$0.ref] } ?? []
            var isWritten = false
            if let digest = digests[lead.slug], let first = digest.points.first {
                text += (text.isEmpty ? "" : " ") + first
                sources.append(digest.ref)
                isWritten = true
            } else if let news = lead.news {
                text += (text.isEmpty ? "" : " ") + BriefingPlanner.newsText(news, locale: locale)
                sources.append(news.ref)
            }
            guard !text.isEmpty else { continue }
            points.append(Briefing.Point(id: "lead-\(lead.slug)", label: lead.name, text: text, sources: sources, isWritten: isWritten))
        }
        if points.isEmpty, let ownLine {
            points.append(ownLine)
        }
        if let market {
            points.append(market)
        }
        if points.count < 3 {
            if !variant.sinceClose, let roundup = digests[Briefing.roundup], let first = roundup.points.first {
                points.append(Briefing.Point(id: "roundup", label: L("HCA today"), text: first, sources: [roundup.ref], isWritten: true))
            } else if let extra {
                points.append(extra)
            }
        }
        return Array(points.prefix(3))
    }
}

struct BriefingPlanner {
    let universe: Universe
    let locale: Locale
    let now: Date
    let profile: RadarProfile

    static let quietKinds: Set<FactKind> = [.move, .figure, .sector]
    static let newsKinds: Set<FactKind> = [.announcement, .mention, .hcaPost, .hcaReport, .insider, .short]
    static let aheadKinds: Set<FactKind> = [.calendar, .macro, .webcast, .morgenbors, .listing]

    struct Group {
        let slug: String
        let name: String
        let facts: [Fact]
        let move: Fact?
        let news: [Fact]
        let isTelling: Bool

        var change: Double {
            move?.moves.first?.value ?? 0
        }

        var score: Double {
            (isTelling ? 3 : 0) + (news.isEmpty ? 0 : 1 + 0.3 * Double(news.count)) + abs(change) / 2
        }
    }

    func plan() -> BriefingPlan {
        let L = Localizer(locale: locale)
        let language = locale.language.languageCode?.identifier ?? "da"
        let variant = BriefingVariant.current(now: now)
        let facts = universe.facts
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        var sections: [Briefing.Section] = []
        var targets: [BriefingPlan.Target] = []
        let weekend = variant == .weekend
        let sinceClose = variant.sinceClose
        let recent = TradingDay.recentStart(now: now)
        let horizon = today.addingTimeInterval(8 * 86_400)
        func shown(_ group: Group, limit: Int) -> [FactRef] {
            let useful = group.facts.filter { fact in
                !fact.isRoutine && !(profile == .analyst && (fact.ref.kind == .figure || fact.ref.kind == .sector))
            }
            let picked = sinceClose ? useful.filter { fact in
                fact.ref.kind == .move || (Self.newsKinds.contains(fact.ref.kind) && fact.ref.date > recent) || (Self.aheadKinds.contains(fact.ref.kind) && fact.ref.date >= today && fact.ref.date < horizon)
            } : useful
            return Self.ordered(picked, now: now).prefix(limit).map(\.ref)
        }

        let own = Self.groups(facts.filter { $0.ring == .own }, now: now)
        if !own.isEmpty {
            sections.append(Briefing.Section(kind: .stocks, title: L("Your stocks"), facts: own.flatMap { shown($0, limit: 6) }, digests: [:]))
            targets += own.compactMap { Self.target(slug: $0.slug, facts: $0.facts, section: .stocks, now: now) }.prefix(4)
        }
        if universe.includesClients {
            let clients = Self.groups(facts.filter { $0.ring == .client }, now: now)
                .filter { group in !group.news.isEmpty || (!sinceClose && abs(group.change) >= 3) || group.facts.contains { $0.ref.kind == .calendar && $0.ref.date >= today && $0.ref.date < today.addingTimeInterval((weekend ? 3 : 2) * 86_400) } }
                .prefix(10)
            if !clients.isEmpty {
                sections.append(Briefing.Section(kind: .clients, title: L("HCA's clients"), facts: clients.flatMap { shown($0, limit: 4) }, digests: [:]))
                targets += clients.compactMap { Self.target(slug: $0.slug, facts: $0.facts, section: .clients, now: now) }.prefix(2)
            }
        }

        let earningsGroups = own + (universe.includesClients ? Self.groups(facts.filter { $0.ring == .client }, now: now) : [])
        let earnings = earningsGroups.compactMap { group -> FactRef? in
            if let results = group.facts.first(where: { fact in
                if case .announcement(let announcement) = fact.payload, announcement.kind == .results, fact.ref.date > now.addingTimeInterval(-EarningsReport.after) { return true }
                return false
            }) {
                return results.ref
            }
            return group.facts.first { fact in
                if case .event(let event) = fact.payload, event.type?.hasSuffix("REPORT") == true, fact.ref.date >= today, fact.ref.date < today.addingTimeInterval(EarningsReport.before) { return true }
                return false
            }?.ref
        }
        if !earnings.isEmpty {
            sections.append(Briefing.Section(kind: .earnings, title: L("Earnings"), facts: earnings, digests: [:]))
        }

        let marketKinds: [FactKind] = [.index, .breadth, .sector, .move, .turnover, .announcement, .short, .quote, .listing]
        let market = facts.filter { $0.ring == .market && marketKinds.contains($0.ref.kind) }
        if !market.isEmpty {
            let byKind = Dictionary(grouping: market, by: \.ref.kind)
            var picked: [Fact] = []
            for kind in marketKinds {
                let limit: Int
                switch kind {
                case .move: limit = sinceClose ? 4 : 8
                case .quote: limit = 5
                case .announcement: limit = 4
                case .short: limit = 3
                case .sector: limit = profile == .analyst ? 6 : 1
                default: limit = 2
                }
                picked += (byKind[kind] ?? []).sorted { $0.weight > $1.weight }.prefix(limit)
            }
            let marketTitle = sinceClose ? TradingDay.lastCloseTitle(now: now, locale: locale) : L("The market")
            sections.append(Briefing.Section(kind: .market, title: marketTitle, facts: picked.map(\.ref), digests: [:]))
        }

        let window: (start: Date, end: Date, title: String)
        switch variant {
        case .preOpen, .morning, .midday:
            window = (today, today.addingTimeInterval(86_400), L("Today"))
        case .evening:
            var next = today.addingTimeInterval(86_400)
            for _ in 0..<3 where calendar.isDateInWeekend(next) {
                next = next.addingTimeInterval(86_400)
            }
            window = (next, next.addingTimeInterval(86_400), calendar.isDateInTomorrow(next) ? L("Tomorrow") : Browse.weekday(next, locale: locale))
        case .weekend:
            window = (today, today.addingTimeInterval(8 * 86_400), L("The week ahead"))
        }
        var aheadTitle = window.title
        var ahead = facts.filter { Self.aheadKinds.contains($0.ref.kind) && $0.ref.date >= window.start && $0.ref.date < window.end }
        if ahead.count < 4, variant != .weekend {
            let extra = facts.filter { fact in
                Self.aheadKinds.contains(fact.ref.kind) && fact.ref.date >= window.end && fact.ref.date < today.addingTimeInterval(8 * 86_400) && !ahead.contains { $0.id == fact.id }
            }
            if !extra.isEmpty {
                ahead += extra
                aheadTitle = L("Upcoming")
            }
        }
        ahead.sort { ($0.ring == .market ? 1 : 0, $0.ref.date, $1.weight) < ($1.ring == .market ? 1 : 0, $1.ref.date, $0.weight) }
        if !ahead.isEmpty {
            sections.append(Briefing.Section(kind: .today, title: aheadTitle, facts: ahead.prefix(12).sorted { $0.ref.date < $1.ref.date }.map(\.ref), digests: [:]))
        }

        let media = facts.filter { [.mention, .buzz, .theme].contains($0.ref.kind) && $0.ring == .market }
        if !media.isEmpty {
            let byKind = Dictionary(grouping: media, by: \.ref.kind)
            let picked = (byKind[.theme] ?? []).sorted { $0.weight > $1.weight }.prefix(5)
                + (byKind[.mention] ?? []).sorted { $0.weight > $1.weight }.prefix(6)
                + (byKind[.buzz] ?? []).sorted { $0.weight > $1.weight }.prefix(4)
            sections.append(Briefing.Section(kind: .media, title: L("The media"), facts: picked.map(\.ref), digests: [:]))
        }

        let hca = facts.filter { [.hcaPost, .hcaReport, .webcast, .morgenbors].contains($0.ref.kind) && $0.ring == .market }.sorted { $0.weight > $1.weight }
        if !hca.isEmpty {
            sections.append(Briefing.Section(kind: .hca, title: "HCA", facts: hca.prefix(10).map(\.ref), digests: [:]))
            if let roundup = hca.first(where: { fact in
                if case .report(let report) = fact.payload { return report.isRoundup && fact.ref.date > now.addingTimeInterval(-36 * 3600) }
                return false
            }), case .report(let report) = roundup.payload, let html = report.htmlBody {
                targets.append(BriefingPlan.Target(key: Briefing.roundup, section: .hca, ref: roundup.ref, title: report.title, text: html.htmlPlainText))
            }
        }

        if profile == .analyst {
            let analysis = facts.filter { [.figure, .sector, .short].contains($0.ref.kind) && $0.ring != .market }.sorted { $0.weight > $1.weight }
            if !analysis.isEmpty {
                sections.append(Briefing.Section(kind: .analysis, title: L("Figures and sectors"), facts: analysis.prefix(12).map(\.ref), digests: [:]))
            }
        }

        if sinceClose {
            let order: [Briefing.SectionKind] = weekend ? [.stocks, .clients, .earnings, .media, .today, .market, .hca, .analysis] : [.stocks, .clients, .earnings, .today, .media, .market, .hca, .analysis]
            sections.sort { (order.firstIndex(of: $0.kind) ?? 0) < (order.firstIndex(of: $1.kind) ?? 0) }
        }

        let leads = own.filter { !$0.news.isEmpty || (!sinceClose && ($0.isTelling || abs($0.change) >= 3)) }
            .sorted { $0.score > $1.score }
            .map { BriefingPlan.Lead(name: $0.name, slug: $0.slug, move: $0.move, news: $0.news.first, isTelling: $0.isTelling) }
        let index = facts.first { $0.ref.kind == .index && $0.id == "index-c25" }
        let breadth = facts.first { $0.ref.kind == .breadth }
        var marketPoint: Briefing.Point?
        let topMover = facts.filter { $0.ring == .market && $0.ref.kind == .move }
            .max { ($0.detail == nil ? 0 : 1, abs($0.moves.first?.value ?? 0)) < ($1.detail == nil ? 0 : 1, abs($1.moves.first?.value ?? 0)) }
        let story = [topMover, facts.first { $0.id == "sectors" }].compactMap { $0 }
        let marketLabel = sinceClose ? TradingDay.lastCloseTitle(now: now, locale: locale) : L("The market")
        if !story.isEmpty {
            marketPoint = Briefing.Point(id: "market", label: marketLabel, text: story.map(\.line).joined(separator: ". ") + ".", sources: story.map(\.ref), isWritten: false)
        } else if let index {
            let text = [index.line, breadth?.line].compactMap { $0 }.joined(separator: ". ") + "."
            marketPoint = Briefing.Point(id: "market", label: marketLabel, text: text, sources: [index.ref] + (breadth.map { [$0.ref] } ?? []), isWritten: false)
        }
        let moved = own.filter { $0.move != nil }.sorted { abs($0.change) > abs($1.change) }.prefix(4)
        let ownLine = sinceClose || moved.isEmpty ? nil : Briefing.Point(id: "own-moves", label: L("Your stocks"), text: moved.map { "\($0.name) \(L.signed($0.change))" }.joined(separator: ", ") + ".", sources: moved.compactMap { $0.move?.ref }, isWritten: false)
        let extraFact = facts.first { $0.ring == .market && ($0.ref.kind == .announcement || $0.ref.kind == .mention) && (!sinceClose || $0.ref.date > recent) }
        let extra = extraFact.map { fact in
            Briefing.Point(id: "extra-\(fact.id)", label: fact.ref.company ?? fact.ref.source, text: Self.newsText(fact, locale: locale), sources: [fact.ref], isWritten: false)
        }

        return BriefingPlan(
            variant: variant,
            profile: profile,
            language: language,
            locale: locale,
            sections: sections,
            overview: overview(sections: sections),
            targets: targets,
            leads: leads,
            market: marketPoint,
            ownLine: ownLine,
            extra: extra,
            headline: headline(own: own, index: index, variant: variant),
            watch: watch(facts: facts, variant: variant, today: today),
            agenda: agenda(facts: facts, start: variant == .evening ? window.start : now),
            factCount: facts.count,
            sourceCount: universe.sources.count
        )
    }

    private func overview(sections: [Briefing.Section]) -> [Briefing.Overview] {
        let L = Localizer(locale: locale)
        let formatter = ListFormatter()
        formatter.locale = locale
        func list(_ names: [String], limit: Int = 4) -> String {
            let shown = Array(names.filter { !$0.isEmpty }.uniqued().prefix(limit))
            return formatter.string(from: shown) ?? shown.joined(separator: ", ")
        }
        func name(_ fact: Fact) -> String? {
            fact.ref.company ?? fact.names.first
        }
        return sections.compactMap { section in
            let facts = section.facts.compactMap { universe.fact($0.id) }
            var parts: [String] = []
            switch section.kind {
            case .stocks, .clients:
                let moves = facts.filter { $0.ref.kind == .move }.compactMap { fact in fact.moves.first.map { (name: name(fact) ?? "", value: $0.value, text: $0.text) } }
                if !moves.isEmpty {
                    var text = L("\(moves.filter { $0.value > 0 }.count) up, \(moves.filter { $0.value < 0 }.count) down")
                    if let top = moves.max(by: { abs($0.value) < abs($1.value) }), abs(top.value) >= 1 {
                        text += ", " + top.name + " " + top.text
                    }
                    parts.append(text)
                }
                let news = facts.filter { Self.newsKinds.contains($0.ref.kind) && !$0.isRoutine }.compactMap(name)
                if !news.isEmpty {
                    parts.append(L("News on \(list(news))"))
                }
            case .earnings, .analysis:
                break
            case .today:
                parts.append(L("\(facts.count) events"))
            case .media:
                let themes = facts.filter { $0.ref.kind == .theme }.map { ($0.names.first ?? "") + ($0.value.map { " (\($0))" } ?? "") }
                if !themes.isEmpty {
                    parts.append(L("Themes: \(list(themes, limit: 3))"))
                }
                let mentioned = facts.filter { $0.ref.kind == .mention || $0.ref.kind == .buzz }.compactMap(name)
                if !mentioned.isEmpty {
                    parts.append(L("Mentioned: \(list(mentioned))"))
                }
            case .market:
                if let move = facts.first(where: { $0.id == "index-c25" })?.moves.first {
                    parts.append("C25 " + move.text)
                }
                if let breadth = facts.first(where: { $0.ref.kind == .breadth }) {
                    parts.append(breadth.line)
                }
            case .hca:
                var counts: [String] = []
                let posts = facts.filter { $0.ref.kind == .hcaPost || $0.ref.kind == .morgenbors }.count
                let reports = facts.filter { $0.ref.kind == .hcaReport }.count
                let webcasts = facts.filter { $0.ref.kind == .webcast }.count
                if posts > 0 {
                    counts.append(L("\(posts) posts"))
                }
                if reports > 0 {
                    counts.append(L("\(reports) research reports"))
                }
                if webcasts > 0 {
                    counts.append(L("\(webcasts) webcasts"))
                }
                parts.append(list(counts))
            }
            let text = parts.filter { !$0.isEmpty }.joined(separator: ". ")
            guard !text.isEmpty else { return nil }
            return Briefing.Overview(kind: section.kind, text: text + ".")
        }
    }

    static func groups(_ facts: [Fact], now: Date) -> [Group] {
        var order: [String] = []
        var grouped: [String: [Fact]] = [:]
        for fact in facts {
            guard let slug = fact.companies.first else { continue }
            if grouped[slug] == nil {
                order.append(slug)
            }
            grouped[slug, default: []].append(fact)
        }
        let recent = TradingDay.recentStart(now: now)
        let sinceClose = BriefingVariant.current(now: now).sinceClose
        return order.compactMap { slug -> Group? in
            guard let items = grouped[slug] else { return nil }
            let move = items.first { $0.ref.kind == .move }
            let news = items.filter { newsKinds.contains($0.ref.kind) && !$0.isRoutine && $0.ref.date > recent }.sorted { $0.weight > $1.weight }
            let name = move?.ref.company ?? items.first?.ref.company ?? slug
            let telling = (!sinceClose && move?.isTelling == true) || news.contains { $0.isTelling }
            return Group(slug: slug, name: name, facts: items, move: move, news: news, isTelling: telling)
        }
        .sorted { $0.score > $1.score }
    }

    static func ordered(_ facts: [Fact], now: Date) -> [Fact] {
        let recent = TradingDay.recentStart(now: now)
        func rank(_ fact: Fact) -> Int {
            switch fact.ref.kind {
            case .move: return 0
            case _ where newsKinds.contains(fact.ref.kind) && !fact.isRoutine && fact.ref.date > recent: return 1
            case .calendar, .webcast: return 2
            case .figure, .sector: return 4
            default: return 3
            }
        }
        return facts.sorted { (rank($0), $1.weight) < (rank($1), $0.weight) }
    }

    static func target(slug: String, facts: [Fact], section: Briefing.SectionKind, now: Date) -> BriefingPlan.Target? {
        let recent = TradingDay.recentStart(now: now)
        var best: (priority: Int, date: Date, fact: Fact, title: String, text: String)?
        for fact in facts where fact.ref.date > recent {
            var candidate: (Int, String, String)?
            switch fact.payload {
            case .announcement(let announcement) where !announcement.isRoutine:
                if let html = announcement.report.htmlBody {
                    candidate = (announcement.isTelling ? 3 : 1, announcement.report.title, html.htmlPlainText)
                }
            case .report(let report) where !report.isRoundup && (fact.ref.kind == .hcaPost || fact.ref.kind == .hcaReport):
                if let html = report.htmlBody {
                    candidate = (2, report.title, html.htmlPlainText)
                }
            default:
                break
            }
            guard let (priority, title, text) = candidate, text.count >= 600 else { continue }
            if let current = best, (current.priority, current.date) >= (priority, fact.ref.date) {
                continue
            }
            best = (priority, fact.ref.date, fact, title, text)
        }
        guard let best else { return nil }
        return BriefingPlan.Target(key: slug, section: section, ref: best.fact.ref, title: best.title, text: best.text)
    }

    static func phrase(_ name: String, change: Double, variant: BriefingVariant, locale: Locale) -> String {
        let L = Localizer(locale: locale)
        let amount = L.percent(abs(change))
        if abs(change) < 0.05 {
            return L("\(name) is unchanged")
        }
        if variant == .midday {
            return change > 0 ? L("\(name) is up \(amount)") : L("\(name) is down \(amount)")
        }
        return change > 0 ? L("\(name) rose \(amount)") : L("\(name) fell \(amount)")
    }

    static func newsText(_ fact: Fact, locale: Locale) -> String {
        let L = Localizer(locale: locale)
        switch fact.ref.kind {
        case .mention:
            return "\(fact.ref.source): \(fact.ref.title)"
        case .announcement:
            return fact.ref.title
        case .hcaPost, .hcaReport:
            return L("HCA: \(fact.ref.title)")
        default:
            return BriefingFormat.stripped(fact.line, of: fact.ref.company)
        }
    }

    private func headline(own: [Group], index: Fact?, variant: BriefingVariant) -> String {
        let L = Localizer(locale: locale)
        if variant.sinceClose {
            let friday = TradingDay.lastCloseWasFriday(now: now)
            let market = index?.moves.first.map { move in
                let phrase = Self.phrase("C25", change: move.value, variant: variant, locale: locale)
                return friday ? L("\(phrase) on Friday") : L("\(phrase) yesterday")
            }
            guard !own.isEmpty else {
                return market ?? L("Today's market")
            }
            let names = Array(own.filter { !$0.news.isEmpty }.prefix(3).map(\.name))
            let formatter = ListFormatter()
            formatter.locale = locale
            let list = formatter.string(from: names) ?? names.joined(separator: ", ")
            let news: String
            if names.isEmpty {
                news = friday ? L("No news on your stocks since Friday's close") : L("No news on your stocks since yesterday's close")
            } else {
                news = friday ? L("News on \(list) since Friday's close") : L("News on \(list) since yesterday's close")
            }
            return news
        }
        let moved = own.filter { $0.move != nil }
        guard !moved.isEmpty else {
            return index?.moves.first.map { Self.phrase("C25", change: $0.value, variant: variant, locale: locale) } ?? L("Today's market")
        }
        func lead(_ group: Group) -> String {
            var text = Self.phrase(group.name, change: group.change, variant: variant, locale: locale)
            if group.isTelling, let reason = group.move?.detail {
                text += " " + L.lowered(reason)
            }
            return text
        }
        if moved.count == 1, let only = moved.first {
            return lead(only)
        }
        let average = moved.map(\.change).reduce(0, +) / Double(moved.count)
        let summary = abs(average) < 0.3 ? L("A quiet day for your stocks") : Self.phrase(L("Your stocks"), change: average, variant: variant, locale: locale)
        let top = moved.filter { $0.isTelling || abs($0.change) >= 1 }
            .max { ($0.isTelling ? 1 : 0, abs($0.change)) < ($1.isTelling ? 1 : 0, abs($1.change)) }
        return [summary, top.map(lead)].compactMap { $0 }.joined(separator: ". ")
    }

    private func agenda(facts: [Fact], start: Date) -> (text: String, ref: FactRef)? {
        let L = Localizer(locale: locale)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let first = calendar.startOfDay(for: start)
        let end = today.addingTimeInterval(8 * 86_400)
        let upcoming = facts.filter { fact in
            switch fact.ref.kind {
            case .calendar: return fact.ref.date >= first && fact.ref.date < end
            case .macro: return fact.ref.date >= start && fact.ref.date > now && fact.ref.date < end
            default: return false
            }
        }
        let byDay = Dictionary(grouping: upcoming) { calendar.startOfDay(for: $0.ref.date) }
        var days = Array(byDay.keys.sorted().prefix(2))
        if let ownDay = upcoming.filter({ $0.ring == .own }).map({ calendar.startOfDay(for: $0.ref.date) }).min(), !days.contains(ownDay) {
            days.append(ownDay)
        }
        let formatter = ListFormatter()
        formatter.locale = locale
        func list(_ names: [String]) -> String {
            formatter.string(from: names) ?? names.joined(separator: ", ")
        }
        func isReport(_ fact: Fact) -> Bool {
            if case .event(let event) = fact.payload {
                return event.type?.hasSuffix("REPORT") == true
            }
            return false
        }
        var parts: [String] = []
        var ref: FactRef?
        for day in days {
            let items = (byDay[day] ?? []).sorted { ($0.ring == .own ? 0 : 1, $1.weight) < ($1.ring == .own ? 0 : 1, $0.weight) }
            var bits: [String] = []
            let macro = items.filter { $0.ref.kind == .macro }.prefix(2)
            bits += macro.map { ($0.names.first ?? $0.ref.title) + " " + L.time($0.ref.date) }
            let reports = items.filter(isReport)
            let names = Array(reports.compactMap { $0.ref.company ?? $0.names.first }.uniqued().prefix(4))
            if !names.isEmpty {
                bits.append(L("\(list(names)) report results"))
            }
            for fact in items.filter({ $0.ring == .own && $0.ref.kind == .calendar && !isReport($0) }).prefix(2) {
                if case .event(let event) = fact.payload, let name = fact.ref.company {
                    bits.append(name + ": " + L.lowered(event.event.title(locale: locale)))
                }
            }
            if let fact = items.first(where: { $0.ring == .own && isReport($0) }), let detail = fact.detail, let name = fact.ref.company {
                bits.append(name + ": " + L.lowered(detail))
            }
            guard !bits.isEmpty else { continue }
            ref = ref ?? (items.first { $0.ring == .own } ?? macro.first ?? reports.first ?? items.first)?.ref
            parts.append(L.day(day) + ": " + bits.joined(separator: ", "))
        }
        guard let ref, !parts.isEmpty else { return nil }
        return (parts.joined(separator: ". ") + ".", ref)
    }

    private func watch(facts: [Fact], variant: BriefingVariant, today: Date) -> Fact? {
        let start = variant == .evening ? today.addingTimeInterval(86_400) : today
        func upcoming(_ fact: Fact, within days: Double) -> Bool {
            guard Self.aheadKinds.contains(fact.ref.kind) else { return false }
            let date = fact.ref.date
            let notPast = fact.ref.kind == .calendar ? date >= start : date > now
            return notPast && date < today.addingTimeInterval(days * 86_400)
        }
        let earliest = { (candidates: [Fact]) in candidates.min { $0.ref.date < $1.ref.date } }
        if let own = earliest(facts.filter { $0.ring == .own && upcoming($0, within: 8) }) {
            return own
        }
        if let macro = earliest(facts.filter { $0.ref.kind == .macro && upcoming($0, within: 3) }) {
            return macro
        }
        if universe.includesClients, let client = earliest(facts.filter { $0.ring == .client && upcoming($0, within: 3) }) {
            return client
        }
        return earliest(facts.filter { $0.ref.kind == .webcast && upcoming($0, within: 4) })
    }
}

extension TradingDay {
    static func newsStart(now: Date) -> Date {
        BriefingVariant.current(now: now).sinceClose ? lastClose(now: now) : now.addingTimeInterval(-86_400)
    }

    static func recentStart(now: Date) -> Date {
        BriefingVariant.current(now: now).sinceClose ? lastClose(now: now) : now.addingTimeInterval(-36 * 3600)
    }

    static func lastCloseWasFriday(now: Date) -> Bool {
        Calendar.current.component(.weekday, from: lastClose(now: now)) == 6
    }

    static func lastCloseTitle(now: Date, locale: Locale) -> String {
        let L = Localizer(locale: locale)
        let calendar = Calendar.current
        let close = lastClose(now: now)
        let weekday = calendar.component(.weekday, from: close)
        if weekday == 6 {
            return L("Friday's market")
        }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) ?? now
        if calendar.isDate(close, inSameDayAs: yesterday) {
            return L("Yesterday's market")
        }
        switch weekday {
        case 2: return L("Monday's market")
        case 3: return L("Tuesday's market")
        case 4: return L("Wednesday's market")
        default: return L("Thursday's market")
        }
    }
}

enum BriefingVerifier {
    static func numbers(in text: String) -> [String] {
        text.matches(of: /[0-9]+(?:[.,][0-9]+)*/).map { normalized(String($0.output)) }
    }

    static func isConsistent(_ text: String, with facts: [String]) -> Bool {
        let haystack = normalized(facts.joined(separator: "\n"))
        return numbers(in: text).allSatisfy { haystack.contains($0) }
    }

    private static func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: ".", with: ",")
    }
}

@Observable
final class BriefingStore {
    static let shared = BriefingStore()
    private static let storageKey = "briefing.v5"

    enum Phase: Equatable {
        case idle, gathering, writing
    }

    private(set) var briefing: Briefing?
    private(set) var draft: Briefing?
    private(set) var phase = Phase.idle
    private(set) var note: LocalizedStringResource?
    private(set) var step = 0
    private(set) var steps = 0
    private var pending: (locale: Locale, force: Bool)?

    init() {
        for key in ["briefing", "briefing.v2", "briefing.v3", "briefing.v4", "themeTags"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        if let data = UserDefaults.standard.data(forKey: Self.storageKey) {
            briefing = try? JSONDecoder().decode(Briefing.self, from: data)
        }
    }

    var shown: Briefing? {
        draft ?? briefing
    }

    func start(locale: Locale, force: Bool) {
        guard phase == .idle else {
            pending = (locale, force || pending?.force == true)
            return
        }
        guard force || needsRefresh(locale: locale) else { return }
        phase = .gathering
        Task {
            await refresh(locale: locale, force: force)
        }
    }

    private func needsRefresh(locale: Locale) -> Bool {
        let language = locale.language.languageCode?.identifier ?? "da"
        guard let briefing, briefing.language == language, briefing.profile == RadarProfile.signature, briefing.slugs == Self.slugs, briefing.variant == BriefingVariant.current(), Calendar.current.isDateInToday(briefing.createdAt) else { return true }
        let age = -briefing.createdAt.timeIntervalSinceNow
        return briefing.isWritten ? age > 3 * 3600 : age > 15 * 60
    }

    func buildInBackground(locale: Locale) async -> Briefing? {
        guard phase == .idle else { return nil }
        phase = .gathering
        await refresh(locale: locale, force: true, writes: false)
        return briefing
    }

    private func refresh(locale: Locale, force: Bool, writes: Bool = true) async {
        let profile = RadarProfile.current
        let universe = Universe.shared
        await universe.load(locale: locale, profile: profile, force: force)
        let plan = BriefingPlanner(universe: universe, locale: locale, now: .now, profile: profile).plan()
        guard !plan.sections.isEmpty else {
            note = "There is no data to build a briefing from yet. Pull to refresh."
            finish()
            return
        }
        let earningsSlugs = plan.sections.first { $0.kind == .earnings }?.facts.compactMap(\.slug).uniqued() ?? []
        await EarningsStore.shared.load(slugs: earningsSlugs, language: plan.language)
        var digests: [String: Briefing.Digest] = [:]
        for target in plan.targets {
            if let points = TextSummary.cachedKeyPoints(id: target.id, locale: locale) {
                digests[target.key] = Briefing.Digest(ref: target.ref, points: points)
            }
        }
        draft = assemble(plan, digests: digests)
        let model = SystemLanguageModel.default
        switch model.availability {
        case _ where !writes:
            note = nil
        case .available where model.supportsLocale(locale):
            note = nil
            let todo = plan.targets.filter { digests[$0.key] == nil }
            if !todo.isEmpty {
                phase = .writing
                steps = todo.count
                var failures = 0
                for (position, target) in todo.enumerated() {
                    step = position + 1
                    if let points = await TextSummary.keyPoints(id: target.id, title: target.title, text: target.text, locale: locale) {
                        digests[target.key] = Briefing.Digest(ref: target.ref, points: points)
                        draft = assemble(plan, digests: digests)
                    } else {
                        failures += 1
                    }
                }
                if failures == todo.count {
                    note = "The briefing couldn't be written this time, so it is put together from the data."
                }
            }
            await EarningsStore.shared.write(locale: locale)
        case .available:
            note = plan.targets.isEmpty ? nil : "Apple Intelligence can't write in this language yet, so the briefing is put together from the data."
        case .unavailable(.appleIntelligenceNotEnabled):
            note = "Turn on Apple Intelligence in Settings to have the briefing written for you."
        case .unavailable(.modelNotReady):
            note = "Apple Intelligence is still getting ready. Until then the briefing is put together from the data."
        case .unavailable:
            note = "This iPhone can't run Apple Intelligence, so the briefing is put together from the data."
        }
        guard !Task.isCancelled else {
            finish()
            return
        }
        save(assemble(plan, digests: digests))
        finish()
    }

    private func finish() {
        draft = nil
        phase = .idle
        step = 0
        steps = 0
        if let pending {
            self.pending = nil
            start(locale: pending.locale, force: pending.force)
        }
    }

    private func assemble(_ plan: BriefingPlan, digests: [String: Briefing.Digest]) -> Briefing {
        var sections = plan.sections
        for target in plan.targets {
            guard let digest = digests[target.key], let index = sections.firstIndex(where: { $0.kind == target.section }) else { continue }
            sections[index].digests[target.key] = digest
        }
        return Briefing(
            headline: plan.headline,
            points: plan.points(digests: digests),
            watch: plan.agenda?.text ?? plan.watch?.line,
            watchRef: plan.agenda?.ref ?? plan.watch?.ref,
            sections: sections,
            overview: plan.overview,
            createdAt: .now,
            language: plan.language,
            profile: RadarProfile.signature,
            variant: plan.variant,
            factCount: plan.factCount,
            sourceCount: plan.sourceCount,
            slugs: Self.slugs
        )
    }

    private static var slugs: [String] {
        Watchlist.shared.companies.compactMap(\.slug).sorted()
    }

    private func save(_ briefing: Briefing) {
        self.briefing = briefing
        UserDefaults.standard.set(try? JSONEncoder().encode(briefing), forKey: Self.storageKey)
        RadarShare.update()
    }
}
