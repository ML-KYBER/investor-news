import FoundationModels
import SwiftUI
import Synchronization

nonisolated struct AskSnapshot: Sendable {
    nonisolated struct CompanyRef: Sendable {
        let name: String
        let slug: String
    }

    let facts: [FactSnapshot]
    let indices: [String: Int]
    let companies: [CompanyRef]
    let followed: [String]

    init(facts: [FactSnapshot], companies: [CompanyRef], followed: [String]) {
        self.facts = facts
        self.indices = Dictionary(facts.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.companies = companies
        self.followed = followed
    }

    func companies(matching query: String) -> [CompanyRef] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard needle.count > 1 else { return [] }
        let exact = companies.filter { $0.name.lowercased() == needle }
        if !exact.isEmpty {
            return exact
        }
        let words = needle.split(separator: " ").map(String.init)
        return companies.filter { company in
            let name = company.name.lowercased()
            return name.contains(needle) || needle.contains(name) || words.contains { word in word.count > 2 && name.split(separator: " ").contains { $0.hasPrefix(word) } }
        }
    }

    func lines(_ facts: some Sequence<FactSnapshot>) -> String {
        facts.map { "[F\(indices[$0.id] ?? 0)] \($0.line)" }.joined(separator: "\n")
    }

    func cited(in text: String) -> [String] {
        text.matches(of: /\[F([0-9]+)\]/).compactMap { match in
            guard let index = Int(match.output.1), facts.indices.contains(index) else { return nil }
            return facts[index].id
        }
    }

    static func stripped(_ text: String) -> String {
        text.replacing(/\s*\[F[0-9]+\]/, with: "").replacingOccurrences(of: " .", with: ".").replacingOccurrences(of: " ,", with: ",")
    }
}

nonisolated final class ToolLog: Sendable {
    private let ids = Mutex<[String]>([])

    func add(_ new: [String]) {
        ids.withLock { $0 += new }
    }

    func drain() -> [String] {
        ids.withLock { stored in
            var seen = Set<String>()
            return stored.filter { seen.insert($0).inserted }
        }
    }
}

nonisolated struct CompanyFactsTool: Tool {
    let name = "companyFacts"
    let description = "Facts about one Danish listed company: today's share price move and its reason, company announcements, media coverage, HCA's research and events, insider trades, short positions, key figures and upcoming dates."
    let snapshot: AskSnapshot
    let log: ToolLog

    @Generable
    nonisolated struct Arguments {
        @Guide(description: "The company's name, for example Novo Nordisk.")
        var companyName: String
    }

    @concurrent
    func call(arguments: Arguments) async throws -> String {
        let matches = snapshot.companies(matching: arguments.companyName)
        guard let company = matches.first else {
            return "No company named \(arguments.companyName) is in the data."
        }
        let facts = snapshot.facts.filter { $0.companies.contains(company.slug) }.sorted { $0.weight > $1.weight }.prefix(12)
        guard !facts.isEmpty else {
            return "There are no facts about \(company.name) in the data today."
        }
        log.add(facts.map(\.id))
        return "Facts about \(company.name):\n" + snapshot.lines(facts)
    }
}

nonisolated struct MarketFactsTool: Tool {
    let name = "marketFacts"
    let description = "The Danish stock market today: the C25 index, breadth, sectors, the biggest moves and their reasons, turnover, short positions, interest rates, currencies, oil and Bitcoin."
    let snapshot: AskSnapshot
    let log: ToolLog

    @Generable
    nonisolated struct Arguments {
        @Guide(description: "What to look at: everything, moves, sectors, rates, currencies or shorts.")
        var focus: String
    }

    @concurrent
    func call(arguments: Arguments) async throws -> String {
        let focus = arguments.focus.lowercased()
        let kinds: Set<FactKind>
        if focus.contains("move") || focus.contains("bevæg") || focus.contains("stig") || focus.contains("fald") {
            kinds = [.index, .breadth, .move, .turnover]
        } else if focus.contains("sector") || focus.contains("sektor") {
            kinds = [.index, .sector]
        } else if focus.contains("rate") || focus.contains("rente") || focus.contains("currenc") || focus.contains("valuta") || focus.contains("oil") || focus.contains("olie") || focus.contains("bitcoin") {
            kinds = [.quote]
        } else if focus.contains("short") {
            kinds = [.short]
        } else {
            kinds = [.index, .breadth, .sector, .move, .turnover, .quote, .short, .announcement]
        }
        let facts = snapshot.facts.filter { $0.ring == .market && kinds.contains($0.kind) }.sorted { $0.weight > $1.weight }.prefix(14)
        guard !facts.isEmpty else {
            return "There are no market facts in the data right now."
        }
        log.add(facts.map(\.id))
        return "Market facts:\n" + snapshot.lines(facts)
    }
}

nonisolated struct CalendarTool: Tool {
    let name = "calendar"
    let description = "Upcoming and today's reports, dividends, general meetings, IPOs, HCA events, Morgenbørs and macro releases from central banks and Statistics Denmark."
    let snapshot: AskSnapshot
    let log: ToolLog

    @Generable
    nonisolated struct Arguments {
        @Guide(description: "How many days ahead to look, 1 to 30.", .range(1...30))
        var days: Int
    }

    @concurrent
    func call(arguments: Arguments) async throws -> String {
        let now = Date.now
        let end = now.addingTimeInterval(Double(arguments.days) * 86_400)
        let kinds: Set<FactKind> = [.calendar, .macro, .webcast, .morgenbors, .listing]
        let facts = snapshot.facts
            .filter { kinds.contains($0.kind) && $0.date > now.addingTimeInterval(-86_400) && $0.date < end }
            .sorted { ($0.ring == .own ? 0 : 1, $0.date) < ($1.ring == .own ? 0 : 1, $1.date) }
            .prefix(14)
        guard !facts.isEmpty else {
            return "Nothing is in the calendar for the next \(arguments.days) days."
        }
        log.add(facts.map(\.id))
        return "Calendar:\n" + snapshot.lines(facts)
    }
}

nonisolated struct NewsTool: Tool {
    let name = "news"
    let description = "Search today's headlines from the Danish media, the media barometer, today's themes and HCA's posts for a word or a name."
    let snapshot: AskSnapshot
    let log: ToolLog

    @Generable
    nonisolated struct Arguments {
        @Guide(description: "A word or name to search for, for example renter or Ørsted.")
        var query: String
    }

    @concurrent
    func call(arguments: Arguments) async throws -> String {
        let needle = arguments.query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let kinds: Set<FactKind> = [.mention, .buzz, .theme, .hcaPost]
        let slugs = Set(snapshot.companies(matching: needle).map(\.slug))
        var facts = snapshot.facts.filter { fact in
            kinds.contains(fact.kind) && (needle.isEmpty || fact.line.lowercased().contains(needle) || fact.companies.contains(where: slugs.contains))
        }
        if facts.isEmpty {
            facts = snapshot.facts.filter { kinds.contains($0.kind) }
        }
        let picked = facts.sorted { $0.weight > $1.weight }.prefix(10)
        guard !picked.isEmpty else {
            return "No headlines are in the data right now."
        }
        log.add(picked.map(\.id))
        return "Headlines:\n" + snapshot.lines(picked)
    }
}

nonisolated struct ResearchTool: Tool {
    let name = "hcaResearch"
    let description = "HC Andersen Capital's own content: research reports, analyst posts, webcasts and Morgenbørs, for one company or for all."
    let snapshot: AskSnapshot
    let log: ToolLog

    @Generable
    nonisolated struct Arguments {
        @Guide(description: "A company name, or all for everything.")
        var companyName: String
    }

    @concurrent
    func call(arguments: Arguments) async throws -> String {
        let kinds: Set<FactKind> = [.hcaPost, .hcaReport, .webcast, .morgenbors]
        let slugs = Set(snapshot.companies(matching: arguments.companyName).map(\.slug))
        var facts = snapshot.facts.filter { kinds.contains($0.kind) && $0.companies.contains(where: slugs.contains) }
        if facts.isEmpty {
            facts = snapshot.facts.filter { kinds.contains($0.kind) }
        }
        let picked = facts.sorted { $0.weight > $1.weight }.prefix(10)
        guard !picked.isEmpty else {
            return "There is no HCA content in the data right now."
        }
        log.add(picked.map(\.id))
        return "HCA content:\n" + snapshot.lines(picked)
    }
}

@Observable
final class RadarAssistant {
    private(set) var question = ""
    private(set) var answer: String?
    private(set) var sources: [FactRef] = []
    private(set) var isAnswering = false
    private(set) var problem: LocalizedStringResource?
    private var previous: (question: String, answer: String)?

    func ask(_ text: String, scope: Company?, locale: Locale) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isAnswering else { return }
        isAnswering = true
        defer { isAnswering = false }
        question = trimmed
        answer = nil
        sources = []
        problem = nil
        guard OnDeviceAI.isAvailable(locale: locale) else {
            problem = "Apple Intelligence is needed to answer questions. Turn it on in Settings."
            return
        }
        let universe = Universe.shared
        await universe.load(locale: locale)
        let stocks = MediaBarometer.stocks(MarketDesk.shared.stocks)
        var companies = stocks.map { AskSnapshot.CompanyRef(name: $0.value.title, slug: $0.key) }
        for company in Watchlist.shared.companies {
            if let slug = company.slug, stocks[slug] == nil {
                companies.append(AskSnapshot.CompanyRef(name: company.name, slug: slug))
            }
        }
        let snapshot = AskSnapshot(facts: universe.snapshots, companies: companies, followed: Watchlist.shared.companies.map(\.name))
        let log = ToolLog()
        let tools: [any Tool] = [
            CompanyFactsTool(snapshot: snapshot, log: log),
            MarketFactsTool(snapshot: snapshot, log: log),
            CalendarTool(snapshot: snapshot, log: log),
            NewsTool(snapshot: snapshot, log: log),
            ResearchTool(snapshot: snapshot, log: log),
        ]
        let danish = locale.language.languageCode?.identifier == "da"
        var instructions = danish
            ? "Du er Radar, assistenten i appen Investor news. Svar kort og konkret på dansk om danske aktier, markedet, kalenderen, medierne og HCA's indhold. Brug værktøjerne til at finde fakta, og svar kun ud fra dem. Opfind ingen tal, navne eller årsager. Hvis værktøjerne ikke har svaret, så sig det ærligt. Skriv uden tankestreger. Henvis til fakta med deres nummer i firkantede parenteser, for eksempel [F12]."
            : "You are Radar, the assistant in the app Investor news. Answer briefly and concretely in English about Danish stocks, the market, the calendar, the media and HCA's content. Use the tools to find facts and answer only from them. Do not invent numbers, names or causes. If the tools do not have the answer, say so honestly. Write without dashes. Refer to facts by their number in square brackets, for example [F12]."
        if !snapshot.followed.isEmpty {
            instructions += " " + (danish ? "Læseren følger: " : "The reader follows: ") + snapshot.followed.prefix(12).joined(separator: ", ") + "."
        }
        if let previous {
            instructions += " " + (danish ? "Forrige spørgsmål: " : "Previous question: ") + String(previous.question.prefix(200)) + " " + (danish ? "Forrige svar: " : "Previous answer: ") + String(previous.answer.prefix(300))
        }
        var prompt = trimmed
        if let scope {
            prompt = (danish ? "Spørgsmålet handler om \(scope.name). " : "The question is about \(scope.name). ") + trimmed
        }
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), tools: tools, instructions: instructions)
        do {
            let response = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 320))
            let cited = snapshot.cited(in: response.content)
            let used = log.drain()
            let ids = cited.isEmpty ? Array(used.prefix(6)) : cited
            var refs: [FactRef] = []
            for id in ids {
                if let ref = universe.fact(id)?.ref, !refs.contains(ref) {
                    refs.append(ref)
                }
            }
            let text = OnDeviceAI.clean(AskSnapshot.stripped(response.content))
            answer = text
            sources = Array(refs.prefix(6))
            previous = (trimmed, text)
        } catch {
            problem = "I couldn't answer that this time. Try a shorter question."
        }
    }
}

struct AskRadarSection: View {
    var scope: Company?
    @State private var assistant = RadarAssistant()
    @State private var text = ""
    @State private var isShowingSources = false
    @FocusState private var isFocused: Bool
    @Environment(\.locale) private var locale

    private var suggestions: [LocalizedStringResource] {
        if let scope {
            return ["Why is \(scope.name) moving?", "What is new about \(scope.name)?", "When does \(scope.name) report next?", "What has HCA written about \(scope.name)?"]
        }
        return ["What happened to my stocks today?", "Why is the market moving?", "Which reports are coming this week?", "What is HCA writing about?", "Who is in the media today?"]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Ask Radar")
            VStack(alignment: .leading, spacing: 14) {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(suggestions, id: \.key) { suggestion in
                            let question = String(localized: resolved(suggestion))
                            Chip(title: Text(verbatim: question), isOn: false) {
                                ask(question)
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                HStack(alignment: .bottom, spacing: 10) {
                    TextField(text: $text, prompt: scope.map { Text("Ask about \($0.name)") } ?? Text("Ask about your stocks, the market or HCA"), axis: .vertical) {
                        EmptyView()
                    }
                    .lineLimit(1...4)
                    .focused($isFocused)
                    .submitLabel(.send)
                    .onSubmit {
                        ask(text)
                    }
                    Button {
                        ask(text)
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                            .foregroundStyle(text.trimmingCharacters(in: .whitespaces).isEmpty || assistant.isAnswering ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.tint))
                    }
                    .buttonStyle(.plain)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty || assistant.isAnswering)
                    .accessibilityLabel(Text("Ask"))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 18))
                if assistant.isAnswering {
                    AIProgress(step: 1, steps: 1, label: "Looking through the data", pace: 10)
                        .font(.subheadline)
                }
                if let answer = assistant.answer {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(verbatim: assistant.question)
                            .font(.subheadline.weight(.semibold))
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "apple.intelligence")
                                .foregroundStyle(.tint)
                            Text(verbatim: answer)
                                .font(.subheadline)
                        }
                        if assistant.sources.isEmpty {
                            Text("No facts from the app were used for this answer, so treat it with care.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            HStack(spacing: 10) {
                                Button {
                                    isShowingSources = true
                                } label: {
                                    HStack(spacing: 6) {
                                        SourceGlyphs(refs: assistant.sources)
                                        Text("\(assistant.sources.count) sources")
                                            .font(.caption.weight(.semibold))
                                        Image(systemName: "chevron.right")
                                            .font(.caption2.weight(.bold))
                                    }
                                    .foregroundStyle(.secondary)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                if assistant.sources.contains(where: \.isSample) {
                                    DemoBadge()
                                }
                            }
                        }
                    }
                    .transition(.opacity)
                }
                if let problem = assistant.problem {
                    Text(problem)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .panel()
            .animation(.smooth, value: assistant.answer)
            Text("Answers are written on your iPhone from the app's own data, and nothing leaves the phone. Check the sources before you act on an answer.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
        .sheet(isPresented: $isShowingSources) {
            SourcesSheet(title: assistant.question, text: assistant.answer ?? "", sources: assistant.sources)
        }
    }

    private func resolved(_ resource: LocalizedStringResource) -> LocalizedStringResource {
        var resource = resource
        resource.locale = locale
        return resource
    }

    private func ask(_ question: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        text = ""
        isFocused = false
        Task {
            await assistant.ask(trimmed, scope: scope, locale: locale)
        }
    }
}

struct AskRadarSheet: View {
    let company: Company?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                AskRadarSection(scope: company)
                    .padding(.horizontal)
                    .padding(.vertical, 12)
            }
            .background(Color(.canvas))
            .navigationTitle(Text("Ask Radar"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
        }
        .environment(MarketDesk.shared)
    }
}
