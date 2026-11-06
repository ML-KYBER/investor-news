import AVFoundation
import FoundationModels
import SwiftUI

nonisolated enum BriefingVariant: String, Codable, Sendable {
    case morning, midday, evening, weekend

    static func current(now: Date = .now) -> BriefingVariant {
        let calendar = Calendar.current
        if calendar.isDateInWeekend(now) {
            return .weekend
        }
        let hour = calendar.component(.hour, from: now)
        if hour < 12 {
            return .morning
        }
        return hour < 17 ? .midday : .evening
    }

    var title: LocalizedStringResource {
        switch self {
        case .morning: "Morning briefing"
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

    nonisolated enum SectionKind: String, Codable, Sendable {
        case stocks, clients, market, today, media, hca, analysis
    }

    nonisolated struct Section: Codable, Equatable, Identifiable, Sendable {
        var kind: SectionKind
        var title: String
        var summary: Point?
        var statuses: [String: Point]
        var facts: [FactRef]
        var hash: String

        var id: String { kind.rawValue }

        var isWritten: Bool {
            summary != nil || !statuses.isEmpty
        }
    }

    var headline: String
    var points: [Point]
    var watch: String?
    var sections: [Section]
    var createdAt: Date
    var language: String
    var profile: String
    var variant: BriefingVariant
    var factCount: Int
    var sourceCount: Int

    var isWritten: Bool {
        points.contains { $0.isWritten } || sections.contains { $0.isWritten }
    }

    var spoken: String {
        var lines = [headline]
        lines += points.map { "\($0.label). \($0.text)" }
        for section in sections {
            lines.append(section.title + ".")
            if let summary = section.summary {
                lines.append(summary.text)
            }
            for slug in section.facts.compactMap(\.slug).uniqued() {
                if let status = section.statuses[slug] {
                    lines.append(status.text)
                }
            }
        }
        if let watch, !watch.isEmpty {
            lines.append(watch)
        }
        return lines.joined(separator: "\n")
    }
}

nonisolated extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

struct BriefingPlan {
    struct CompanyPlan {
        let company: Company
        let slug: String
        let facts: [Fact]
        let hasNews: Bool
    }

    struct Section {
        let kind: Briefing.SectionKind
        let title: String
        let hint: String
        let example: String
        let facts: [Fact]
        let companies: [CompanyPlan]
        let hash: String

        var refs: [FactRef] {
            facts.map(\.ref)
        }

        var lines: [String] {
            facts.map(\.line)
        }

        var names: [String] {
            facts.flatMap(\.names).uniqued()
        }
    }

    let variant: BriefingVariant
    let profile: RadarProfile
    let language: String
    let locale: Locale
    let sections: [Section]
    let factCount: Int
    let sourceCount: Int
    let base: String
    let frame: String
    let tone: String
    let statusExample: String
    let overviewExample: String

    var danish: Bool {
        language == "da"
    }

    func instructions(for section: Section) -> String {
        [base, frame, tone, section.hint, section.example].joined(separator: " ")
    }

    var statusInstructions: String {
        [base, frame, tone, danish ? "Du skriver en til to sætninger om, hvordan dagen er gået for ét selskab." : "You write one or two sentences on how the day went for one company.", statusExample].joined(separator: " ")
    }

    var overviewInstructions: String {
        [base, frame, tone, danish ? "Du skriver overblikket for hele briefingen ud fra de nummererede linjer: en kort overskrift på højst otte ord, de to til tre vigtigste punkter og en sætning om, hvad der er værd at holde øje med." : "You write the overview of the whole briefing from the numbered lines: a short headline of at most eight words, the two or three most important points and one sentence on what to watch.", overviewExample].joined(separator: " ")
    }

    func prompt(for section: Section) -> String {
        numbered(section.lines) + "\n\n" + (danish ? "Skriv to til tre sætninger om \"\(section.title)\"." : "Write two or three sentences about \"\(section.title)\".")
    }

    func statusPrompt(_ company: CompanyPlan) -> String {
        (danish ? "Selskab: \(company.company.name)\n" : "Company: \(company.company.name)\n") + numbered(company.facts.map(\.line)) + "\n\n" + (danish ? "Skriv en til to sætninger om \(company.company.name)." : "Write one or two sentences about \(company.company.name).")
    }

    func numbered(_ lines: [String]) -> String {
        (danish ? "Fakta:\n" : "Facts:\n") + lines.enumerated().map { "\($0.offset + 1). \(String($0.element.prefix(220)))" }.joined(separator: "\n")
    }
}

struct BriefingPlanner {
    let universe: Universe
    let locale: Locale
    let now: Date
    let profile: RadarProfile

    private static let charLimit = 1900
    private static let quietKinds: Set<FactKind> = [.move, .figure, .sector]

    func plan() -> BriefingPlan {
        let L = Localizer(locale: locale)
        let language = locale.language.languageCode?.identifier ?? "da"
        let danish = language == "da"
        let variant = BriefingVariant.current(now: now)
        let facts = universe.facts
        let today = Calendar.current.startOfDay(for: now)
        var sections: [BriefingPlan.Section] = []

        let own = facts.filter { $0.ring == .own }
        if !own.isEmpty {
            sections.append(companySection(.stocks, title: L("Your stocks"), facts: own, perCompany: 4, cap: 40, language: language, variant: variant,
                                           hint: danish ? "Afsnittet handler om læserens egne aktier." : "This section is about the reader's own stocks.",
                                           example: ""))
        }
        if profile == .hca {
            let clients = facts.filter { $0.ring == .client }
            if !clients.isEmpty {
                sections.append(companySection(.clients, title: L("HCA's clients"), facts: clients, perCompany: 3, cap: 40, language: language, variant: variant,
                                               hint: danish ? "Afsnittet handler om HC Andersen Capitals kunder." : "This section is about HC Andersen Capital's clients.",
                                               example: ""))
            }
        }

        let marketKinds: [FactKind] = [.index, .breadth, .sector, .move, .turnover, .announcement, .short, .quote, .listing]
        let market = facts.filter { $0.ring == .market && marketKinds.contains($0.ref.kind) }
            .sorted { (marketKinds.firstIndex(of: $0.ref.kind) ?? 0, $1.weight) < (marketKinds.firstIndex(of: $1.ref.kind) ?? 0, $0.weight) }
        if !market.isEmpty {
            let byKind = Dictionary(grouping: market, by: \.ref.kind)
            var picked: [Fact] = []
            for kind in marketKinds {
                let limit: Int
                switch kind {
                case .move: limit = 6
                case .quote: limit = 5
                case .announcement: limit = 4
                case .short: limit = 3
                case .sector: limit = profile == .analyst ? 6 : 1
                default: limit = 2
                }
                picked += (byKind[kind] ?? []).sorted { $0.weight > $1.weight }.prefix(limit)
            }
            sections.append(section(.market, title: L("The market"), facts: picked, language: language, variant: variant,
                                    hint: danish ? "Afsnittet handler om markedet som helhed: indeks, bredde, sektorer, de største bevægelser og renter, valuta eller olie, hvis de flyttede sig." : "This section is about the market as a whole: index, breadth, sectors, the biggest moves, and rates, currencies or oil if they moved.",
                                    example: danish ? "Eksempel: C25 faldt 0,6 %, og 98 af 144 aktier endte i minus. Energi var stærkest med +1,4 %, mens Ejendomme faldt 1,2 %. Gubra steg 1,8 % uden nyheder, og DFDS faldt 2,7 %." : "Example: C25 fell 0.6 % and 98 of 144 stocks closed lower. Energy was strongest at +1.4 % while Real Estate fell 1.2 %. Gubra rose 1.8 % without news and DFDS fell 2.7 %."))
        }

        let aheadKinds: Set<FactKind> = [.calendar, .macro, .webcast, .morgenbors, .listing]
        let window: (start: Date, end: Date, title: String, hint: String)
        switch variant {
        case .morning, .midday:
            window = (today, today.addingTimeInterval(86_400), L("Today"), danish ? "Afsnittet handler om dagens program: regnskaber, begivenheder, HCA's events og tal fra statistik og centralbanker." : "This section is about today's programme: reports, events, HCA's events and macro releases.")
        case .evening:
            window = (today.addingTimeInterval(86_400), today.addingTimeInterval(2 * 86_400), L("Tomorrow"), danish ? "Afsnittet handler om morgendagens program." : "This section is about tomorrow's programme.")
        case .weekend:
            window = (today, today.addingTimeInterval(8 * 86_400), L("The week ahead"), danish ? "Afsnittet handler om den kommende uges program." : "This section is about the coming week's programme.")
        }
        var ahead = facts.filter { aheadKinds.contains($0.ref.kind) && $0.ref.date >= window.start && $0.ref.date < window.end }
        if ahead.count < 4 {
            let extra = facts.filter { aheadKinds.contains($0.ref.kind) && $0.ref.date >= window.end && $0.ref.date < today.addingTimeInterval(8 * 86_400) }
            ahead += extra.filter { fact in !ahead.contains { $0.id == fact.id } }
        }
        ahead.sort { ($0.ref.date, $1.weight) < ($1.ref.date, $0.weight) }
        if !ahead.isEmpty {
            sections.append(section(.today, title: window.title, facts: Array(ahead.prefix(12)), language: language, variant: variant, hint: window.hint,
                                    example: danish ? "Eksempel: I morgen aflægger Novo Nordisk regnskab for Q3, og Danmarks Statistik offentliggør forbrugerpriser kl. 08.00. HCA holder webcast med Gubra kl. 11.00." : "Example: Tomorrow Novo Nordisk reports Q3, and Statistics Denmark publishes consumer prices at 08.00. HCA hosts a webcast with Gubra at 11.00."))
        }

        let media = facts.filter { [.mention, .buzz, .theme].contains($0.ref.kind) }
        if !media.isEmpty {
            let byKind = Dictionary(grouping: media, by: \.ref.kind)
            let picked = (byKind[.mention] ?? []).sorted { $0.weight > $1.weight }.prefix(6) + (byKind[.buzz] ?? []).prefix(4) + (byKind[.theme] ?? []).prefix(5)
            sections.append(section(.media, title: L("The media"), facts: Array(picked), language: language, variant: variant,
                                    hint: danish ? "Afsnittet handler om medierne: de største historier, hvem der omtales mest, og dagens temaer." : "This section is about the media: the biggest stories, who is mentioned most, and today's themes.",
                                    example: danish ? "Eksempel: Renter fylder med 6 artikler, blandt andet Børsens historie om Nationalbanken. Novo Nordisk er omtalt i 9 artikler fra 5 medier, mens aktien faldt 0,7 %." : "Example: Interest rates dominate with 6 articles, among them Børsen's story on the central bank. Novo Nordisk is mentioned in 9 articles from 5 outlets while the share fell 0.7 %."))
        }

        let hca = facts.filter { [.hcaPost, .hcaReport, .webcast, .morgenbors].contains($0.ref.kind) }.sorted { $0.weight > $1.weight }
        if !hca.isEmpty {
            sections.append(section(.hca, title: "HCA", facts: Array(hca.prefix(10)), language: language, variant: variant,
                                    hint: danish ? "Afsnittet handler om HC Andersen Capitals eget indhold: indlæg, analyser, events og Morgenbørs." : "This section is about HC Andersen Capital's own content: posts, research, events and Morgenbørs.",
                                    example: danish ? "Eksempel: HCA holdt webcast med Gubra kl. 11.00 og skrev om Ørsteds nye kontrakt. Dagens Morgenbørs handlede om renter." : "Example: HCA hosted a webcast with Gubra at 11.00 and wrote about Ørsted's new contract. Today's Morgenbørs was about interest rates."))
        }

        if profile == .analyst {
            let analysis = facts.filter { [.figure, .sector, .short].contains($0.ref.kind) }.sorted { $0.weight > $1.weight }
            if !analysis.isEmpty {
                sections.append(section(.analysis, title: L("Figures and sectors"), facts: Array(analysis.prefix(12)), language: language, variant: variant,
                                        hint: danish ? "Afsnittet er til en analytiker: nøgletal, sektorer og shortpositioner, præcist og med tal." : "This section is for an analyst: key figures, sectors and short positions, precise and with numbers.",
                                        example: danish ? "Eksempel: Novo Nordisk handles til P/E 14,2 med et udbytte på 4,1 %, og 2,1 % af aktierne er shortet. Sundhed faldt 0,9 % i dag." : "Example: Novo Nordisk trades at P/E 14.2 with a 4.1 % dividend yield, and 2.1 % of the shares are sold short. Health Care fell 0.9 % today."))
            }
        }

        let frame: String
        switch variant {
        case .morning: frame = danish ? "Det er morgen før børsens åbning, så kurserne er fra seneste handelsdag." : "It is morning before the open, so prices are from the latest trading day."
        case .midday: frame = danish ? "Børsen er åben, så kurserne er dagens foreløbige." : "The market is open, so prices are today's so far."
        case .evening: frame = danish ? "Børsen er lukket, så kurserne er dagens slutkurser." : "The market is closed, so prices are today's closes."
        case .weekend: frame = danish ? "Det er weekend, så kurserne er fra fredag." : "It is the weekend, so prices are from Friday."
        }
        let tone: String
        switch profile {
        case .investor: tone = danish ? "Skriv i et enkelt sprog til en privat investor." : "Write in plain language for a private investor."
        case .analyst: tone = danish ? "Skriv præcist med tal og sektorer, som til en analytiker." : "Write precisely with numbers and sectors, as for an analyst."
        case .hca: tone = danish ? "Læseren arbejder hos HC Andersen Capital. Fremhæv HCA's kunder og HCA's eget indhold." : "The reader works at HC Andersen Capital. Highlight HCA's clients and HCA's own content."
        }
        let base = danish
            ? "Du skriver korte, konkrete sætninger til en dansk investor i appen Investor news, kun ud fra de nummererede fakta. Gengiv tal ordret fra faktaene, for eksempel -2,7 % eller 152,90 DKK, og nævn navnene. Skriv aldrig en generel sætning uden tal eller navne. Opfind intet. Brug danske decimaltegn og ingen tankestreger."
            : "You write short, concrete sentences for an investor in the Investor news app, only from the numbered facts. Repeat numbers exactly as in the facts, for example -2.7 % or 152.90 DKK, and name the names. Never write a general sentence without numbers or names. Invent nothing. Do not use dashes."
        return BriefingPlan(
            variant: variant,
            profile: profile,
            language: language,
            locale: locale,
            sections: sections,
            factCount: facts.count,
            sourceCount: universe.sources.count,
            base: base,
            frame: frame,
            tone: tone,
            statusExample: danish ? "Eksempel: DFDS faldt 2,7 % til 152,90 DKK uden nyheder, men Børsen skriver om pres på fragtpriserne, og regnskabet kommer 5. februar." : "Example: DFDS fell 2.7 % to 152.90 DKK without news, but Børsen writes about pressure on freight rates, and results are due on 5 February.",
            overviewExample: danish ? "Eksempel på overskrift: DFDS falder 2,7 %, C25 ned 0,6 %. Eksempel på punkt: Ørsted steg 1,2 % med energisektoren, mens Børsen skrev om vindprojektet i USA." : "Example headline: DFDS falls 2.7 %, C25 down 0.6 %. Example point: Ørsted rose 1.2 % with the energy sector while Børsen wrote about the US wind project."
        )
    }

    private func companySection(_ kind: Briefing.SectionKind, title: String, facts: [Fact], perCompany: Int, cap: Int, language: String, variant: BriefingVariant, hint: String, example: String) -> BriefingPlan.Section {
        var order: [String] = []
        var grouped: [String: [Fact]] = [:]
        var weights: [String: Double] = [:]
        for fact in facts {
            guard let slug = fact.companies.first else { continue }
            if grouped[slug] == nil {
                order.append(slug)
            }
            grouped[slug, default: []].append(fact)
            weights[slug, default: 0] += fact.weight
        }
        let companies = order.sorted { (weights[$0] ?? 0) > (weights[$1] ?? 0) }.compactMap { slug -> BriefingPlan.CompanyPlan? in
            guard let group = grouped[slug] else { return nil }
            let sorted = group.sorted { ($0.ref.kind == .move ? 0 : 1, $1.weight) < ($1.ref.kind == .move ? 0 : 1, $0.weight) }
            let picked = Array(sorted.prefix(perCompany))
            let company: Company
            if case .company(let payload) = sorted.first?.payload {
                company = payload
            } else if let found = sorted.first.flatMap({ fact in fact.companies.first.flatMap { Watchlist.shared.company($0) } }) {
                company = found
            } else {
                company = Company(name: sorted.first?.ref.company ?? slug, slug: slug, squareLogoUrl: nil)
            }
            return BriefingPlan.CompanyPlan(company: company, slug: slug, facts: picked, hasNews: picked.contains { !Self.quietKinds.contains($0.ref.kind) })
        }
        let all = Array(companies.flatMap(\.facts).prefix(cap))
        let hash = Self.hash([language, profile.rawValue, variant.rawValue] + all.map(\.line))
        return BriefingPlan.Section(kind: kind, title: title, hint: hint, example: example, facts: all, companies: companies, hash: hash)
    }

    private func section(_ kind: Briefing.SectionKind, title: String, facts: [Fact], language: String, variant: BriefingVariant, hint: String, example: String) -> BriefingPlan.Section {
        var kept: [Fact] = []
        var total = 0
        for fact in facts {
            let count = min(fact.line.count, 220)
            if total + count > Self.charLimit {
                break
            }
            total += count
            kept.append(fact)
        }
        let hash = Self.hash([language, profile.rawValue, variant.rawValue] + kept.map(\.line))
        return BriefingPlan.Section(kind: kind, title: title, hint: hint, example: example, facts: kept, companies: [], hash: hash)
    }

    static func hash(_ parts: [String]) -> String {
        var value: UInt64 = 0xcbf29ce484222325
        for byte in parts.joined(separator: "\u{1F}").utf8 {
            value ^= UInt64(byte)
            value = value &* 0x100000001b3
        }
        return String(value, radix: 16)
    }
}

@Generable
nonisolated struct SummaryDraft {
    @Guide(description: "Two or three short sentences that repeat numbers and names from the facts.")
    var text: String
}

@Generable
nonisolated struct PointDraft {
    @Guide(description: "One to three words: a company name, the market or a topic.")
    var label: String
    @Guide(description: "One or two short sentences with numbers and names from the lines.")
    var text: String
    @Guide(description: "The numbers of the lines the point is based on.", .count(1...4))
    var sources: [Int]
}

@Generable
nonisolated struct OverviewDraft {
    @Guide(description: "A short, factual headline with a number in it. At most eight words.")
    var headline: String
    @Guide(description: "The two or three most important points, the most important first.", .count(2...3))
    var points: [PointDraft]
    @Guide(description: "One sentence on what to watch next.")
    var watch: String
}

enum BriefingVerifier {
    static func numbers(in text: String) -> [String] {
        text.matches(of: /[0-9]+(?:[.,][0-9]+)*/).map { normalized(String($0.output)) }
    }

    static func isConsistent(_ text: String, with facts: [String]) -> Bool {
        let haystack = normalized(facts.joined(separator: "\n"))
        return numbers(in: text).allSatisfy { haystack.contains($0) }
    }

    static func isSubstantive(_ text: String, lines: [String], names: [String]) -> Bool {
        guard text.count >= 25, isConsistent(text, with: lines) else { return false }
        if !numbers(in: text).isEmpty {
            return true
        }
        return names.contains { $0.count > 2 && text.localizedCaseInsensitiveContains($0) }
    }

    private static func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: ".", with: ",")
    }
}

@Observable
final class BriefingStore {
    static let shared = BriefingStore()
    private static let storageKey = "briefing.v3"

    enum Phase: Equatable {
        case idle, gathering, writing
    }

    private(set) var briefing: Briefing?
    private(set) var draft: Briefing?
    private(set) var phase = Phase.idle
    private(set) var note: LocalizedStringResource?
    private(set) var step = 0
    private(set) var steps = 0

    init() {
        for key in ["briefing", "briefing.v2"] {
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
        guard phase == .idle, force || needsRefresh(locale: locale) else { return }
        phase = .gathering
        Task {
            await refresh(locale: locale, force: force)
        }
    }

    private func needsRefresh(locale: Locale) -> Bool {
        let language = locale.language.languageCode?.identifier ?? "da"
        guard let briefing, briefing.language == language, briefing.profile == RadarProfile.current.rawValue, briefing.variant == BriefingVariant.current(), Calendar.current.isDateInToday(briefing.createdAt) else { return true }
        let age = -briefing.createdAt.timeIntervalSinceNow
        return briefing.isWritten ? age > 3 * 3600 : age > 15 * 60
    }

    private func refresh(locale: Locale, force: Bool) async {
        defer {
            draft = nil
            phase = .idle
            step = 0
            steps = 0
        }
        let universe = Universe.shared
        await universe.load(locale: locale, force: force)
        let plan = BriefingPlanner(universe: universe, locale: locale, now: .now, profile: RadarProfile.current).plan()
        guard !plan.sections.isEmpty else {
            note = "There is no data to build a briefing from yet. Pull to refresh."
            return
        }
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available where model.supportsLocale(locale):
            phase = .writing
            let written = await write(plan)
            note = written.isWritten ? nil : "The briefing couldn't be written this time, so it is put together from the data."
            save(written)
        case .available:
            note = "Apple Intelligence can't write in this language yet, so the briefing is put together from the data."
            save(dataOnly(plan))
        case .unavailable(.appleIntelligenceNotEnabled):
            note = "Turn on Apple Intelligence in Settings to have the briefing written for you."
            save(dataOnly(plan))
        case .unavailable(.modelNotReady):
            note = "Apple Intelligence is still getting ready. Until then the briefing is put together from the data."
            save(dataOnly(plan))
        case .unavailable:
            note = "This iPhone can't run Apple Intelligence, so the briefing is put together from the data."
            save(dataOnly(plan))
        }
    }

    private static func dataSection(_ section: BriefingPlan.Section) -> Briefing.Section {
        Briefing.Section(kind: section.kind, title: section.title, summary: nil, statuses: [:], facts: section.refs, hash: section.hash)
    }

    private func dataOnly(_ plan: BriefingPlan) -> Briefing {
        let sections = plan.sections.map { Self.dataSection($0) }
        let overview = Self.dataOverview(plan)
        return assemble(plan: plan, sections: sections, headline: overview.headline, points: overview.points, watch: nil)
    }

    private func assemble(plan: BriefingPlan, sections: [Briefing.Section], headline: String, points: [Briefing.Point], watch: String?) -> Briefing {
        Briefing(
            headline: headline,
            points: points,
            watch: watch,
            sections: sections,
            createdAt: .now,
            language: plan.language,
            profile: plan.profile.rawValue,
            variant: plan.variant,
            factCount: plan.factCount,
            sourceCount: plan.sourceCount
        )
    }

    private static func dataOverview(_ plan: BriefingPlan) -> (headline: String, points: [Briefing.Point]) {
        let L = Localizer(locale: plan.locale)
        let all = plan.sections.flatMap(\.facts)
        let own = all.filter { $0.ring != .market }.sorted { $0.weight > $1.weight }
        let index = all.first { $0.ref.kind == .index }
        let moves = own.filter { $0.ref.kind == .move }.prefix(2)
        var parts: [String] = []
        if let index, let move = index.moves.first {
            parts.append("C25 \(move.text)")
        }
        for fact in moves {
            if let name = fact.names.first, let move = fact.moves.first {
                parts.append("\(name) \(move.text)")
            }
        }
        let headline = parts.isEmpty ? L("Today's market") : parts.joined(separator: ", ")
        var picked: [Fact] = []
        for fact in own.filter({ $0.ref.kind != .move }).prefix(2) + all.filter({ $0.ring == .market && [.index, .announcement, .move].contains($0.ref.kind) }).prefix(2) + own.prefix(2) {
            if !picked.contains(where: { $0.id == fact.id }) {
                picked.append(fact)
            }
        }
        let points = picked.prefix(3).map { fact in
            Briefing.Point(id: "data-" + fact.id, label: fact.ref.company ?? L.resource(fact.ref.kind.title), text: fact.line, sources: [fact.ref], isWritten: false)
        }
        return (headline, points)
    }

    private func write(_ plan: BriefingPlan) async -> Briefing {
        let units = plan.sections.reduce(0) { $0 + ($1.companies.isEmpty ? 1 : min(6, $1.companies.filter(\.hasNews).count)) } + 1
        steps = units
        step = 0
        var sections = plan.sections.map { Self.dataSection($0) }
        let data = Self.dataOverview(plan)
        draft = assemble(plan: plan, sections: sections, headline: data.headline, points: data.points, watch: nil)
        var reused = 0
        for (index, section) in plan.sections.enumerated() {
            if let cached = briefing?.sections.first(where: { $0.kind == section.kind && $0.hash == section.hash && $0.isWritten }) {
                sections[index] = cached
                reused += 1
                step += section.companies.isEmpty ? 1 : min(6, section.companies.filter(\.hasNews).count)
                draft = assemble(plan: plan, sections: sections, headline: data.headline, points: data.points, watch: nil)
                continue
            }
            if section.companies.isEmpty {
                step += 1
                if let text = await OnDeviceAI.narrate(instructions: plan.instructions(for: section), prompt: plan.prompt(for: section), lines: section.lines, names: section.names) {
                    sections[index].summary = Briefing.Point(id: "summary-\(section.kind.rawValue)", label: section.title, text: text, sources: section.refs, isWritten: true)
                }
            } else {
                for company in section.companies.filter(\.hasNews).prefix(6) {
                    step += 1
                    let lines = company.facts.map(\.line)
                    if let text = await OnDeviceAI.narrate(instructions: plan.statusInstructions, prompt: plan.statusPrompt(company), lines: lines, names: [company.company.name] + company.facts.flatMap(\.names)) {
                        sections[index].statuses[company.slug] = Briefing.Point(id: "status-\(company.slug)", label: company.company.name, text: text, sources: company.facts.map(\.ref), isWritten: true)
                        draft = assemble(plan: plan, sections: sections, headline: data.headline, points: data.points, watch: nil)
                    }
                }
            }
            draft = assemble(plan: plan, sections: sections, headline: data.headline, points: data.points, watch: nil)
        }
        step = steps
        if reused == plan.sections.count, let old = briefing, old.points.contains(where: \.isWritten) {
            return assemble(plan: plan, sections: sections, headline: old.headline, points: old.points, watch: old.watch)
        }
        if let overview = await writeOverview(sections, plan: plan) {
            return assemble(plan: plan, sections: sections, headline: overview.headline, points: overview.points, watch: overview.watch)
        }
        return assemble(plan: plan, sections: sections, headline: data.headline, points: data.points, watch: nil)
    }

    private func writeOverview(_ sections: [Briefing.Section], plan: BriefingPlan) async -> (headline: String, points: [Briefing.Point], watch: String?)? {
        let universe = Universe.shared
        var entries: [(text: String, sources: [FactRef], names: [String])] = []
        for section in sections {
            if let summary = section.summary {
                entries.append((summary.text, summary.sources, summary.sources.compactMap(\.company)))
            }
            for ref in section.facts {
                if let slug = ref.slug, let status = section.statuses[slug], !entries.contains(where: { $0.text == status.text }) {
                    entries.append((status.text, status.sources, [status.label]))
                }
            }
        }
        let shown = Set(entries.flatMap { $0.sources.map(\.id) })
        for fact in plan.sections.flatMap(\.facts).sorted(by: { $0.weight > $1.weight }).prefix(10) where !shown.contains(fact.id) {
            entries.append((fact.line, [fact.ref], fact.names))
            _ = universe
        }
        guard !entries.isEmpty else { return nil }
        var kept: [(text: String, sources: [FactRef], names: [String])] = []
        var total = 0
        for entry in entries {
            let count = min(entry.text.count, 220)
            if total + count > 1900 {
                break
            }
            total += count
            kept.append(entry)
        }
        let prompt = plan.numbered(kept.map(\.text)) + "\n\n" + (plan.danish ? "Skriv overblikket." : "Write the overview.")
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: plan.overviewInstructions)
        guard let response = try? await session.respond(to: prompt, generating: OverviewDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 380)) else { return nil }
        let lines = kept.map(\.text)
        let names = kept.flatMap(\.names).uniqued()
        let headline = OnDeviceAI.clean(response.content.headline)
        guard !headline.isEmpty, BriefingVerifier.isConsistent(headline, with: lines) else { return nil }
        var points: [Briefing.Point] = []
        for (index, draft) in response.content.points.enumerated() {
            let text = OnDeviceAI.clean(draft.text)
            guard BriefingVerifier.isSubstantive(text, lines: lines, names: names) else { continue }
            var indices = draft.sources.filter { $0 >= 1 && $0 <= kept.count }.map { $0 - 1 }
            if indices.isEmpty {
                indices = kept.indices.filter { index in kept[index].names.contains { text.localizedCaseInsensitiveContains($0) } }
            }
            var sources: [FactRef] = []
            for index in indices.prefix(4) {
                for ref in kept[index].sources where !sources.contains(ref) {
                    sources.append(ref)
                }
            }
            points.append(Briefing.Point(id: "overview-\(index)", label: OnDeviceAI.clean(draft.label), text: text, sources: Array(sources.prefix(6)), isWritten: true))
        }
        guard !points.isEmpty else { return nil }
        let watch = OnDeviceAI.clean(response.content.watch)
        return (headline, points, BriefingVerifier.isConsistent(watch, with: lines) && !watch.isEmpty ? watch : nil)
    }

    private func save(_ briefing: Briefing) {
        self.briefing = briefing
        UserDefaults.standard.set(try? JSONEncoder().encode(briefing), forKey: Self.storageKey)
    }
}

extension OnDeviceAI {
    static func narrate(instructions: String, prompt: String, lines: [String], names: [String]) async -> String? {
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
        guard let response = try? await session.respond(to: prompt, generating: SummaryDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 220)) else { return nil }
        let text = clean(response.content.text)
        return BriefingVerifier.isSubstantive(text, lines: lines, names: names) ? text : nil
    }
}

@Observable
final class BriefingSpeaker {
    static let shared = BriefingSpeaker()

    private(set) var isSpeaking = false
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let delegate = SpeechDelegate()

    init() {
        synthesizer.delegate = delegate
        delegate.onFinish = { [weak self] in
            self?.finish()
        }
    }

    func toggle(_ text: String, locale: Locale) {
        if isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            finish()
            return
        }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: locale.language.languageCode?.identifier == "da" ? "da-DK" : "en-GB")
        synthesizer.speak(utterance)
        isSpeaking = true
    }

    private func finish() {
        guard isSpeaking else { return }
        isSpeaking = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

private final class SpeechDelegate: NSObject, AVSpeechSynthesizerDelegate {
    var onFinish: (() -> Void)?

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.onFinish?()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.onFinish?()
        }
    }
}
