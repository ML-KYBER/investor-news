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
        case overview, stocks, clients, market, today, media, hca, analysis
    }

    nonisolated struct Section: Codable, Equatable, Identifiable, Sendable {
        var kind: SectionKind
        var title: String
        var points: [Point]
        var hash: String
        var isWritten: Bool

        var id: String { kind.rawValue }
    }

    var headline: String
    var watch: String?
    var sections: [Section]
    var createdAt: Date
    var language: String
    var profile: String
    var variant: BriefingVariant
    var factCount: Int
    var sourceCount: Int

    var isWritten: Bool {
        sections.contains { $0.isWritten }
    }

    var overview: [Point] {
        sections.first { $0.kind == .overview }?.points ?? []
    }

    var body: [Section] {
        sections.filter { $0.kind != .overview }
    }

    var spoken: String {
        var lines = [headline]
        lines += overview.map { "\($0.label). \($0.text)" }
        for section in body {
            lines.append(section.title + ".")
            lines += section.points.map { "\($0.label). \($0.text)" }
        }
        if let watch, !watch.isEmpty {
            lines.append(watch)
        }
        return lines.joined(separator: "\n")
    }
}

struct BriefingPlan {
    struct Section {
        let kind: Briefing.SectionKind
        let title: String
        let hint: String
        let facts: [Fact]
        let hash: String
        let fallback: Briefing.Section
        let prompt: String
    }

    let variant: BriefingVariant
    let profile: RadarProfile
    let language: String
    let locale: Locale
    let sections: [Section]
    let factCount: Int
    let sourceCount: Int
    let instructions: String
    let overviewHint: String

    func instructions(for section: Section) -> String {
        instructions + " " + section.hint
    }
}

struct BriefingPlanner {
    let universe: Universe
    let locale: Locale
    let now: Date
    let profile: RadarProfile

    private static let lineLimit = 220
    private static let charLimit = 1900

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
            let hint = danish
                ? "Afsnittet handler om læserens egne aktier. Skriv et punkt per selskab med nyt, det vigtigste først, og nævn kursen og årsagen."
                : "This section is about the reader's own stocks. Write one point per company with news, the most important first, with the move and the reason."
            sections.append(section(.stocks, title: L("Your stocks"), hint: hint, facts: balanced(own, perCompany: 3, cap: 14), language: language))
        }
        if profile == .hca {
            let clients = facts.filter { $0.ring == .client }
            if !clients.isEmpty {
                let hint = danish
                    ? "Afsnittet handler om HC Andersen Capitals kunder. Fremhæv, hvem der aflægger regnskab, er i medierne eller bevæger sig markant."
                    : "This section is about HC Andersen Capital's clients. Highlight who reports, who is in the media and who moved."
                sections.append(section(.clients, title: L("HCA's clients"), hint: hint, facts: balanced(clients, perCompany: 2, cap: 14), language: language))
            }
        }
        let marketKinds: Set<FactKind> = [.index, .breadth, .sector, .move, .turnover, .announcement, .short, .quote, .listing]
        let market = facts.filter { $0.ring == .market && marketKinds.contains($0.ref.kind) }
        if !market.isEmpty {
            let hint = danish
                ? "Afsnittet handler om markedet som helhed: indeks, bredde, sektorer, de største bevægelser og renter, valuta eller olie, hvis de flyttede sig."
                : "This section is about the market as a whole: index, breadth, sectors, the biggest moves, and rates, currencies or oil if they moved."
            sections.append(section(.market, title: L("The market"), hint: hint, facts: Array(market.prefix(14)), language: language))
        }

        let aheadKinds: Set<FactKind> = [.calendar, .macro, .webcast, .morgenbors, .listing]
        let window: (start: Date, end: Date, title: String, hint: String)
        switch variant {
        case .morning, .midday:
            window = (today, today.addingTimeInterval(86_400), L("Today"), danish ? "Afsnittet handler om dagens program: regnskaber, begivenheder, HCA's events og nøgletal fra statistik og centralbanker." : "This section is about today's programme: reports, events, HCA's events and macro releases.")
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
            sections.append(section(.today, title: window.title, hint: window.hint, facts: Array(ahead.prefix(12)), language: language))
        }

        let media = facts.filter { [.mention, .buzz, .theme].contains($0.ref.kind) }
        if !media.isEmpty {
            let hint = danish
                ? "Afsnittet handler om medierne: de største historier, hvem der omtales mest, og dagens temaer."
                : "This section is about the media: the biggest stories, who is mentioned most, and today's themes."
            sections.append(section(.media, title: L("The media"), hint: hint, facts: Array(media.prefix(12)), language: language))
        }

        let hca = facts.filter { [.hcaPost, .hcaReport, .webcast, .morgenbors].contains($0.ref.kind) }
        if !hca.isEmpty {
            let hint = danish
                ? "Afsnittet handler om HC Andersen Capitals eget indhold: indlæg, analyser, events og Morgenbørs."
                : "This section is about HC Andersen Capital's own content: posts, research, events and Morgenbørs."
            sections.append(section(.hca, title: "HCA", hint: hint, facts: Array(hca.prefix(10)), language: language))
        }

        if profile == .analyst {
            let analysis = facts.filter { [.figure, .sector, .short].contains($0.ref.kind) }
            if !analysis.isEmpty {
                let hint = danish
                    ? "Afsnittet er til en analytiker: nøgletal, sektorer og shortpositioner, præcist og med tal."
                    : "This section is for an analyst: key figures, sectors and short positions, precise and with numbers."
                sections.append(section(.analysis, title: L("Figures and sectors"), hint: hint, facts: Array(analysis.prefix(12)), language: language))
            }
        }

        let frame: String
        switch variant {
        case .morning: frame = danish ? "Det er morgen før børsens åbning, så kurserne er fra seneste handelsdag." : "It is morning before the open, so prices are from the latest trading day."
        case .midday: frame = danish ? "Børsen er åben, så kurserne er dagens foreløbige." : "The market is open, so prices are today's so far."
        case .evening: frame = danish ? "Børsen er lukket. Opsummer dagen." : "The market is closed. Sum up the day."
        case .weekend: frame = danish ? "Det er weekend. Opsummer ugen og se frem mod næste uge." : "It is the weekend. Sum up the week and look ahead."
        }
        let tone: String
        switch profile {
        case .investor: tone = danish ? "Skriv i et enkelt sprog til en privat investor." : "Write in plain language for a private investor."
        case .analyst: tone = danish ? "Skriv præcist med tal og sektorer, som til en analytiker." : "Write precisely with numbers and sectors, as for an analyst."
        case .hca: tone = danish ? "Læseren arbejder hos HC Andersen Capital. Fremhæv HCA's kunder og HCA's eget indhold." : "The reader works at HC Andersen Capital. Highlight HCA's clients and HCA's own content."
        }
        let base = danish
            ? "Du skriver en briefing i appen Investor news. Brug kun de nummererede fakta. Opfind ingen tal, navne, årsager eller begivenheder. Skriv kort, konkret og neutralt på dansk med danske decimaltegn. Brug ikke tankestreger. Hvert punkt angiver numrene på de fakta, det bygger på."
            : "You write a briefing in the Investor news app. Use only the numbered facts. Do not invent numbers, names, causes or events. Write briefly, concretely and neutrally in English. Do not use dashes. Every point lists the numbers of the facts it is based on."
        let overviewHint = danish
            ? "Skriv overblikket for hele briefingen ud fra de nummererede punkter: en kort overskrift, de to til tre vigtigste punkter og en sætning om, hvad der er værd at holde øje med."
            : "Write the overview of the whole briefing from the numbered points: a short headline, the two or three most important points and one sentence on what to watch."
        return BriefingPlan(
            variant: variant,
            profile: profile,
            language: language,
            locale: locale,
            sections: sections,
            factCount: facts.count,
            sourceCount: universe.sources.count,
            instructions: [base, frame, tone].joined(separator: " "),
            overviewHint: overviewHint
        )
    }

    private func balanced(_ facts: [Fact], perCompany: Int, cap: Int) -> [Fact] {
        var counts: [String: Int] = [:]
        var picked: [Fact] = []
        for fact in facts {
            let key = fact.companies.first ?? fact.id
            if counts[key, default: 0] >= perCompany {
                continue
            }
            counts[key, default: 0] += 1
            picked.append(fact)
            if picked.count >= cap {
                break
            }
        }
        return picked
    }

    private func section(_ kind: Briefing.SectionKind, title: String, hint: String, facts: [Fact], language: String) -> BriefingPlan.Section {
        let L = Localizer(locale: locale)
        var lines: [String] = []
        var kept: [Fact] = []
        var total = 0
        for fact in facts {
            let line = String(fact.line.prefix(Self.lineLimit))
            if total + line.count > Self.charLimit {
                break
            }
            total += line.count
            kept.append(fact)
            lines.append("\(lines.count + 1). \(line)")
        }
        let danish = language == "da"
        let prompt = (danish ? "Fakta:\n" : "Facts:\n") + lines.joined(separator: "\n") + "\n\n" + (danish ? "Skriv afsnittet \"\(title)\"." : "Write the section \"\(title)\".")
        let hash = Self.hash([language, profile.rawValue, BriefingVariant.current(now: now).rawValue] + kept.map(\.line))
        let fallbackPoints = kept.prefix(4).map { fact in
            Briefing.Point(id: kind.rawValue + "-" + fact.id, label: fact.ref.company ?? L.resource(fact.ref.kind.title), text: fact.line, sources: [fact.ref], isWritten: false)
        }
        let fallback = Briefing.Section(kind: kind, title: title, points: fallbackPoints, hash: hash, isWritten: false)
        return BriefingPlan.Section(kind: kind, title: title, hint: hint, facts: kept, hash: hash, fallback: fallback, prompt: prompt)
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
nonisolated struct SectionDraft {
    @Guide(description: "Two to four points, the most important first.", .count(2...4))
    var points: [PointDraft]
}

@Generable
nonisolated struct PointDraft {
    @Guide(description: "One to three words: a company name, the market or a topic.")
    var label: String
    @Guide(description: "One or two short sentences that only use the numbered facts.")
    var text: String
    @Guide(description: "The numbers of the facts the point is based on.", .count(1...4))
    var sources: [Int]
}

@Generable
nonisolated struct OverviewDraft {
    @Guide(description: "A short, factual headline for the whole briefing. At most eight words.")
    var headline: String
    @Guide(description: "The two or three most important points across all sections, the most important first.", .count(2...3))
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

    private static func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: ".", with: ",")
    }
}

@Observable
final class BriefingStore {
    static let shared = BriefingStore()
    private static let storageKey = "briefing.v2"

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
        UserDefaults.standard.removeObject(forKey: "briefing")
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
            save(fallback(plan))
        case .unavailable(.appleIntelligenceNotEnabled):
            note = "Turn on Apple Intelligence in Settings to have the briefing written for you."
            save(fallback(plan))
        case .unavailable(.modelNotReady):
            note = "Apple Intelligence is still getting ready. Until then the briefing is put together from the data."
            save(fallback(plan))
        case .unavailable:
            note = "This iPhone can't run Apple Intelligence, so the briefing is put together from the data."
            save(fallback(plan))
        }
    }

    private func fallback(_ plan: BriefingPlan) -> Briefing {
        let sections = plan.sections.map(\.fallback)
        return assemble(plan: plan, sections: sections, overview: Self.fallbackOverview(sections, plan: plan))
    }

    private func assemble(plan: BriefingPlan, sections: [Briefing.Section], overview: (section: Briefing.Section, headline: String, watch: String?)) -> Briefing {
        Briefing(
            headline: overview.headline,
            watch: overview.watch,
            sections: [overview.section] + sections,
            createdAt: .now,
            language: plan.language,
            profile: plan.profile.rawValue,
            variant: plan.variant,
            factCount: plan.factCount,
            sourceCount: plan.sourceCount
        )
    }

    private static func fallbackOverview(_ sections: [Briefing.Section], plan: BriefingPlan) -> (section: Briefing.Section, headline: String, watch: String?) {
        let L = Localizer(locale: plan.locale)
        let points = sections.prefix(3).compactMap { section -> Briefing.Point? in
            guard let first = section.points.first else { return nil }
            return Briefing.Point(id: "overview-" + first.id, label: section.title, text: first.text, sources: first.sources, isWritten: false)
        }
        let headline = sections.first { $0.kind == .stocks }?.points.first?.text ?? sections.first?.points.first?.text ?? L("Today's market")
        let section = Briefing.Section(kind: .overview, title: L("Overview"), points: points, hash: "", isWritten: false)
        return (section, String(headline.prefix(90)), nil)
    }

    private func write(_ plan: BriefingPlan) async -> Briefing {
        steps = plan.sections.count + 1
        var sections: [Briefing.Section] = []
        var reused = 0
        let fallbackOverview = { (sections: [Briefing.Section]) in Self.fallbackOverview(sections, plan: plan) }
        for (index, section) in plan.sections.enumerated() {
            step = index + 1
            let remaining = plan.sections.dropFirst(index + 1).map(\.fallback)
            if let cached = briefing?.sections.first(where: { $0.kind == section.kind && $0.hash == section.hash && $0.isWritten }) {
                sections.append(cached)
                reused += 1
            } else {
                let done = sections
                let written = await writeSection(section, plan: plan) { partial in
                    let current = Briefing.Section(kind: section.kind, title: section.title, points: partial, hash: section.hash, isWritten: true)
                    let all = done + [current] + remaining
                    self.draft = self.assemble(plan: plan, sections: all, overview: fallbackOverview(all))
                }
                sections.append(written)
            }
            let all = sections + remaining
            draft = assemble(plan: plan, sections: all, overview: fallbackOverview(all))
        }
        step = steps
        var overview = fallbackOverview(sections)
        if reused == plan.sections.count, let old = briefing, let cached = old.sections.first(where: { $0.kind == .overview }), cached.isWritten {
            overview = (cached, old.headline, old.watch)
        } else if let written = await writeOverview(sections, plan: plan, publish: { partial in
            self.draft = self.assemble(plan: plan, sections: sections, overview: partial)
        }) {
            overview = written
        }
        return assemble(plan: plan, sections: sections, overview: overview)
    }

    private func writeSection(_ section: BriefingPlan.Section, plan: BriefingPlan, publish: @escaping ([Briefing.Point]) -> Void) async -> Briefing.Section {
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: plan.instructions(for: section))
        let stream = session.streamResponse(to: section.prompt, generating: SectionDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.3, maximumResponseTokens: 500))
        var latest: SectionDraft.PartiallyGenerated?
        do {
            for try await snapshot in stream {
                latest = snapshot.content
                publish(Self.points(from: snapshot.content.points ?? [], facts: section.facts, prefix: section.kind.rawValue, strict: false))
            }
        } catch {
            return section.fallback
        }
        let points = Self.points(from: latest?.points ?? [], facts: section.facts, prefix: section.kind.rawValue, strict: true)
        guard !points.isEmpty else { return section.fallback }
        return Briefing.Section(kind: section.kind, title: section.title, points: points, hash: section.hash, isWritten: true)
    }

    private func writeOverview(_ sections: [Briefing.Section], plan: BriefingPlan, publish: @escaping ((section: Briefing.Section, headline: String, watch: String?)) -> Void) async -> (section: Briefing.Section, headline: String, watch: String?)? {
        let L = Localizer(locale: plan.locale)
        let points = sections.flatMap { section in section.points.map { (section: section, point: $0) } }
        guard !points.isEmpty else { return nil }
        let danish = plan.language == "da"
        var lines: [String] = []
        var total = 0
        var kept: [(section: Briefing.Section, point: Briefing.Point)] = []
        for entry in points {
            let line = "\(lines.count + 1). (\(entry.section.title)) \(String(entry.point.text.prefix(200)))"
            if total + line.count > 1900 {
                break
            }
            total += line.count
            kept.append(entry)
            lines.append(line)
        }
        let prompt = (danish ? "Punkter:\n" : "Points:\n") + lines.joined(separator: "\n") + "\n\n" + (danish ? "Skriv overblikket." : "Write the overview.")
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: plan.instructions + " " + plan.overviewHint)
        let stream = session.streamResponse(to: prompt, generating: OverviewDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.3, maximumResponseTokens: 400))
        let texts = kept.map(\.point.text)
        func build(_ partial: OverviewDraft.PartiallyGenerated, strict: Bool) -> (section: Briefing.Section, headline: String, watch: String?)? {
            guard let headline = partial.headline, !headline.isEmpty else { return nil }
            let drafts = partial.points ?? []
            var result: [Briefing.Point] = []
            for (index, draft) in drafts.enumerated() {
                guard let label = draft.label, let text = draft.text, !text.isEmpty else { continue }
                if strict, !BriefingVerifier.isConsistent(text, with: texts) {
                    continue
                }
                let indices = (draft.sources ?? []).filter { $0 >= 1 && $0 <= kept.count }.map { $0 - 1 }
                var sources: [FactRef] = []
                for entry in (indices.isEmpty ? Array(kept.indices.prefix(3)) : indices).map({ kept[$0] }) {
                    for ref in entry.point.sources where !sources.contains(ref) {
                        sources.append(ref)
                    }
                }
                result.append(Briefing.Point(id: "overview-\(index)", label: OnDeviceAI.clean(label), text: OnDeviceAI.clean(text), sources: Array(sources.prefix(6)), isWritten: true))
            }
            let section = Briefing.Section(kind: .overview, title: L("Overview"), points: result, hash: "", isWritten: true)
            return (section, OnDeviceAI.clean(headline), partial.watch.map(OnDeviceAI.clean))
        }
        var latest: OverviewDraft.PartiallyGenerated?
        do {
            for try await snapshot in stream {
                latest = snapshot.content
                if let partial = build(snapshot.content, strict: false) {
                    publish(partial)
                }
            }
        } catch {
            return nil
        }
        guard let latest, let result = build(latest, strict: true), !result.section.points.isEmpty else { return nil }
        return result
    }

    private static func points(from drafts: [PointDraft.PartiallyGenerated], facts: [Fact], prefix: String, strict: Bool) -> [Briefing.Point] {
        let lines = facts.map(\.line)
        var points: [Briefing.Point] = []
        for (index, draft) in drafts.enumerated() {
            guard let label = draft.label, let text = draft.text, !text.isEmpty else { continue }
            if strict, !BriefingVerifier.isConsistent(text, with: lines) {
                continue
            }
            var chosen = (draft.sources ?? []).filter { $0 >= 1 && $0 <= facts.count }.map { facts[$0 - 1] }
            if chosen.isEmpty {
                chosen = facts.filter { fact in fact.names.contains { text.localizedCaseInsensitiveContains($0) } }
            }
            if chosen.isEmpty {
                chosen = Array(facts.prefix(3))
            }
            var refs: [FactRef] = []
            for fact in chosen where !refs.contains(fact.ref) {
                refs.append(fact.ref)
            }
            points.append(Briefing.Point(id: "\(prefix)-\(index)", label: OnDeviceAI.clean(label), text: OnDeviceAI.clean(text), sources: Array(refs.prefix(6)), isWritten: true))
        }
        return points
    }

    private func save(_ briefing: Briefing) {
        self.briefing = briefing
        UserDefaults.standard.set(try? JSONEncoder().encode(briefing), forKey: Self.storageKey)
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

struct BriefingCard: View {
    @State private var store = BriefingStore.shared
    @State private var speaker = BriefingSpeaker.shared
    @AppStorage(RadarProfile.key) private var profile = RadarProfile.investor
    @Environment(\.locale) private var locale

    var body: some View {
        let shown = store.shown
        let isWorking = store.phase != .idle
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(shown?.variant.title ?? BriefingVariant.current().title)
                        .font(.title2.weight(.bold))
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
            if let shown {
                VStack(alignment: .leading, spacing: 16) {
                    Text(verbatim: shown.headline)
                        .font(.title3.weight(.semibold))
                    ForEach(shown.overview.prefix(3)) { point in
                        PointRow(point: point, onNavy: true, showsSources: false)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    if let watch = shown.watch, !watch.isEmpty {
                        Label {
                            Text(verbatim: watch)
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
            if store.phase == .writing, store.steps > 0 {
                Text("Writing section \(store.step) of \(store.steps)")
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
                if shown != nil {
                    NavigationLink {
                        BriefingPage()
                    } label: {
                        HStack(spacing: 6) {
                            Text("Read all")
                                .font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                        }
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    store.start(locale: locale, force: true)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.16), in: .circle)
                        .rotationEffect(.degrees(isWorking ? 360 : 0))
                        .animation(isWorking ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: isWorking)
                }
                .buttonStyle(.plain)
                .disabled(isWorking)
                .accessibilityLabel(Text("New briefing"))
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color.accentColor, Color.accentColor.mix(with: .blue, by: 0.3)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: .rect(cornerRadius: 28)
        )
        .onAppear {
            store.start(locale: locale, force: false)
        }
        .onChange(of: profile) {
            store.start(locale: locale, force: false)
        }
    }
}

enum BriefingFormat {
    static func dateLine(_ date: Date, locale: Locale) -> String {
        let day = date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
        let time = date.formatted(.dateTime.hour().minute().locale(locale))
        return Browse.sentence(day, locale: locale) + ", " + time
    }
}

struct BriefingPage: View {
    @State private var store = BriefingStore.shared
    @State private var speaker = BriefingSpeaker.shared
    @AppStorage(RadarProfile.key) private var profile = RadarProfile.investor
    @State private var isChoosingProfile = false
    @Environment(\.locale) private var locale

    var body: some View {
        let shown = store.shown
        let isWorking = store.phase != .idle
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: BriefingFormat.dateLine(shown?.createdAt ?? .now, locale: locale))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if let shown {
                                Text("Built from \(shown.factCount) facts from \(shown.sourceCount) sources")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 12)
                        if shown?.isWritten == true || store.phase == .writing {
                            Image(systemName: "apple.intelligence")
                                .font(.title3)
                                .foregroundStyle(.tint)
                                .symbolEffect(.pulse, isActive: store.phase == .writing)
                                .accessibilityLabel(Text("Written by Apple Intelligence on your iPhone"))
                        }
                    }
                    if let shown {
                        VStack(alignment: .leading, spacing: 16) {
                            Text(verbatim: shown.headline)
                                .font(.title2.weight(.bold))
                            ForEach(shown.overview) { point in
                                PointRow(point: point, onNavy: true)
                            }
                            if let watch = shown.watch, !watch.isEmpty {
                                Label {
                                    Text(verbatim: watch)
                                } icon: {
                                    Image(systemName: "eye")
                                }
                                .font(.subheadline.weight(.medium))
                            }
                            if store.phase == .writing, store.steps > 0 {
                                Text("Writing section \(store.step) of \(store.steps)")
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
                                        .frame(width: 36, height: 36)
                                        .background(.white.opacity(0.16), in: .circle)
                                        .rotationEffect(.degrees(isWorking ? 360 : 0))
                                        .animation(isWorking ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: isWorking)
                                }
                                .buttonStyle(.plain)
                                .disabled(isWorking)
                                .accessibilityLabel(Text("New briefing"))
                            }
                        }
                        .foregroundStyle(.white)
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            LinearGradient(colors: [Color.accentColor, Color.accentColor.mix(with: .blue, by: 0.3)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: .rect(cornerRadius: 28)
                        )
                        .animation(.smooth, value: shown)
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 160)
                    }
                }
                if let shown {
                    ForEach(shown.body) { section in
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(verbatim: section.title)
                                    .font(.title3.weight(.bold))
                                Spacer()
                                if !section.isWritten, shown.isWritten {
                                    Text("From the data")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.horizontal, 4)
                            if section.points.isEmpty {
                                SectionPlaceholder()
                            } else {
                                VStack(alignment: .leading, spacing: 14) {
                                    ForEach(Array(section.points.enumerated()), id: \.element.id) { index, point in
                                        if index > 0 {
                                            Divider()
                                        }
                                        PointRow(point: point)
                                    }
                                }
                                .panel()
                            }
                        }
                    }
                    AskRadarSection()
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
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
        .onAppear {
            store.start(locale: locale, force: false)
        }
    }
}

private struct SectionPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(0..<3, id: \.self) { line in
                RoundedRectangle(cornerRadius: 6)
                    .fill(.quaternary)
                    .frame(height: 14)
                    .frame(maxWidth: line == 0 ? 160 : .infinity, alignment: .leading)
            }
        }
        .panel()
        .phaseAnimator([0.5, 1]) { content, opacity in
            content.opacity(opacity)
        }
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
        let names = Array(Set(facts.flatMap(\.names) + point.sources.compactMap(\.company)))
        let moves = facts.flatMap(\.moves)
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: point.label)
                .font(.caption.weight(.bold))
                .foregroundStyle(onNavy ? AnyShapeStyle(.white.opacity(0.7)) : AnyShapeStyle(.tint))
            Text(FactStyle.styled(point.text, names: names, moves: onNavy ? [] : moves))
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
                    Text(verbatim: Calendar.current.isDateInToday(ref.date) ? ref.date.formatted(.dateTime.hour().minute().locale(locale)) : ref.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(locale)))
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
