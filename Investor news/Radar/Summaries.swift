import FoundationModels
import NaturalLanguage
import SwiftUI

@Generable
nonisolated struct ChunkDraft {
    @Guide(description: "Two to four short, factual points from the text, each one sentence.", .count(2...4))
    var points: [String]
}

@Generable
nonisolated struct MergeDraft {
    @Guide(description: "Three to five short points that cover the whole text, the most important first.", .count(3...5))
    var points: [String]
}

@Generable
nonisolated struct KeyPointsDraft {
    @Guide(description: "The three most important facts for an investor, each one short sentence with the key number if there is one.", .count(3))
    var points: [String]
}

enum TextSummary {
    private static let storageKey = "textSummaries"
    private static let chunkSize = 4500
    private static let maxChunks = 10

    private struct Entry: Codable {
        let date: Date
        let points: [String]
    }

    private static var cache: [String: Entry] = {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return [:] }
        return (try? JSONDecoder().decode([String: Entry].self, from: data)) ?? [:]
    }()

    static func cached(_ id: String) -> [String]? {
        cache[id]?.points
    }

    static func cachedKeyPoints(id: String, locale: Locale) -> [String]? {
        cache[keyID(id, locale: locale)]?.points
    }

    private static func keyID(_ id: String, locale: Locale) -> String {
        "key-" + id + "-" + (locale.language.languageCode?.identifier ?? "da")
    }

    static func keyPoints(id: String, title: String, text: String, locale: Locale) async -> [String]? {
        let key = keyID(id, locale: locale)
        if let entry = cache[key] {
            return entry.points
        }
        guard OnDeviceAI.isAvailable(locale: locale) else { return nil }
        let danish = locale.language.languageCode?.identifier == "da"
        let source = language(of: text)
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions(danish: danish, source: source))
        let body = String(text.prefix(chunkSize))
        let prompt = (danish ? "Titel: \(title)\nTekst:\n" : "Title: \(title)\nText:\n") + body + (danish ? "\n\nGiv de tre vigtigste fakta for en investor." : "\n\nGive the three most important facts for an investor.")
        guard let response = try? await session.respond(to: prompt, generating: KeyPointsDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 320)) else { return nil }
        let points = checked(response.content.points, danish: danish, source: source, text: title + "\n" + text)
        guard points.count >= 2 else { return nil }
        store(key, points)
        return points
    }

    static func summarize(id: String, title: String, text: String, locale: Locale, progress: @escaping (Int, Int) -> Void) async -> [String]? {
        if let entry = cache[id] {
            return entry.points
        }
        guard OnDeviceAI.isAvailable(locale: locale) else { return nil }
        let chunks = Array(split(text).prefix(maxChunks))
        guard !chunks.isEmpty else { return nil }
        let danish = locale.language.languageCode?.identifier == "da"
        let source = language(of: text)
        let instructions = instructions(danish: danish, source: source)
        var points: [String] = []
        for (index, chunk) in chunks.enumerated() {
            progress(index + 1, chunks.count)
            let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
            let prompt = (danish ? "Titel: \(title)\nTekst:\n" : "Title: \(title)\nText:\n") + chunk
            guard let response = try? await session.respond(to: prompt, generating: ChunkDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 260)) else { continue }
            points += checked(response.content.points, danish: danish, source: source, text: title + "\n" + chunk)
        }
        guard !points.isEmpty else { return nil }
        var result = points
        if chunks.count > 1 {
            let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
            let list = points.prefix(24).enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
            let prompt = (danish ? "Titel: \(title)\nPunkter fra teksten:\n" : "Title: \(title)\nPoints from the text:\n") + list + (danish ? "\n\nSaml dem til tre til fem punkter." : "\n\nMerge them into three to five points.")
            if let response = try? await session.respond(to: prompt, generating: MergeDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 320)) {
                let merged = checked(response.content.points, danish: danish, source: danish ? "da" : "en", text: title + "\n" + text)
                if merged.count >= 2 {
                    result = merged
                }
            }
        }
        result = Array(result.prefix(5))
        store(id, result)
        return result
    }

    private static func store(_ key: String, _ points: [String]) {
        cache[key] = Entry(date: .now, points: points)
        if cache.count > 600 {
            for old in cache.sorted(by: { $0.value.date < $1.value.date }).prefix(cache.count - 600).map(\.key) {
                cache.removeValue(forKey: old)
            }
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(cache), forKey: storageKey)
    }

    static func language(of text: String) -> String {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.danish, .english, .swedish, .norwegian, .german]
        recognizer.processString(String(text.prefix(1500)))
        return recognizer.dominantLanguage?.rawValue ?? "da"
    }

    private static func instructions(danish: Bool, source: String) -> String {
        if danish {
            if source == "da" {
                return "Du sammenfatter en tekst for en dansk investor. Brug kun oplysninger fra teksten. Gengiv tal præcis som i teksten. Skriv korte, konkrete sætninger på dansk. Brug ikke tankestreger eller fed skrift."
            }
            return "Du sammenfatter en udenlandsk tekst på dansk for en dansk investor. Brug kun oplysninger fra teksten. Skriv beløb og tal på dansk: million skrives mio., billion skrives mia. (aldrig billioner), decimaler med komma og tusinder med punktum. Eksempel: 'DKK 5,260 million' bliver '5.260 mio. kr.', 'DKK 28 billion' bliver '28 mia. kr.', '7.4%' bliver '7,4 %'. Skriv korte, konkrete sætninger uden tankestreger eller fed skrift."
        }
        if source == "en" {
            return "You summarise a text for an investor. Use only information from the text. Repeat numbers exactly as in the text. Write short, concrete sentences in English without dashes or bold text."
        }
        return "You summarise a foreign-language text in English for an investor. Use only information from the text. Write amounts in English: mio. is million, mia. is billion, a decimal comma becomes a point and a thousands point becomes a comma. Write short, concrete sentences without dashes or bold text."
    }

    private static func checked(_ points: [String], danish: Bool, source: String, text: String) -> [String] {
        var result: [String] = []
        for point in points {
            var line = OnDeviceAI.clean(point)
            if danish, source != "da" {
                line = line.replacing(/(\d)\.(\d{1,2})(?!\d)/) { "\($0.output.1),\($0.output.2)" }
                line = line.replacingOccurrences(of: "billioner", with: "milliarder").replacingOccurrences(of: "billion", with: "milliard")
            }
            if danish {
                line = line.replacing(/(\d)%/) { "\($0.output.1) %" }
            }
            guard (12...260).contains(line.count), !result.contains(line), BriefingVerifier.isConsistent(line, with: [text]) else { continue }
            result.append(line)
        }
        return result
    }

    private static func split(_ text: String) -> [String] {
        let paragraphs = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var chunks: [String] = []
        var current = ""
        for paragraph in paragraphs {
            let piece = paragraph.count > chunkSize ? String(paragraph.prefix(chunkSize)) : paragraph
            if current.count + piece.count + 1 > chunkSize, !current.isEmpty {
                chunks.append(current)
                current = ""
            }
            current += (current.isEmpty ? "" : "\n") + piece
        }
        if !current.isEmpty {
            chunks.append(current)
        }
        return chunks
    }
}

struct SummaryCard: View {
    let id: String
    let title: String
    let text: String
    var heading: LocalizedStringKey = "In short"
    var footnote: LocalizedStringKey = "Summarised on your iPhone from the text below. Check the original before you act on it."
    @State private var points: [String]?
    @State private var done = 0
    @State private var total = 0
    @State private var failed = false
    @Environment(\.locale) private var locale

    var body: some View {
        if OnDeviceAI.isAvailable(locale: locale), text.count >= 600 {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "apple.intelligence")
                        .foregroundStyle(.tint)
                        .symbolEffect(.pulse, isActive: points == nil && !failed)
                    Text(heading)
                        .font(.headline)
                    Spacer()
                    if points == nil, !failed, total > 1 {
                        Text("\(done) of \(total)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                if let points {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(points, id: \.self) { point in
                            HStack(alignment: .top, spacing: 10) {
                                Circle()
                                    .fill(.tint)
                                    .frame(width: 6, height: 6)
                                    .padding(.top, 7)
                                Text(verbatim: point)
                                    .font(.subheadline)
                            }
                        }
                    }
                } else if failed {
                    Text("The text couldn't be summarised this time.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(0..<3, id: \.self) { line in
                            RoundedRectangle(cornerRadius: 6)
                                .fill(.quaternary)
                                .frame(height: 12)
                                .frame(maxWidth: line == 2 ? 180 : .infinity, alignment: .leading)
                        }
                    }
                    .phaseAnimator([0.5, 1]) { content, opacity in
                        content.opacity(opacity)
                    }
                }
                Text(footnote)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .panel()
            .animation(.smooth, value: points)
            .task(id: id) {
                if let cached = TextSummary.cached(id) {
                    points = cached
                    return
                }
                let result = await TextSummary.summarize(id: id, title: title, text: text, locale: locale) { current, count in
                    done = current
                    total = count
                }
                if let result {
                    points = result
                } else {
                    failed = true
                }
            }
        }
    }
}

struct Transcript: Decodable {
    struct Speaker: Decodable {
        let speakerId: String
        let name: String
    }

    struct Sentence: Decodable {
        let start: Double
        let end: Double
        let text: String
    }

    struct Segment: Decodable {
        let speakerId: String?
        let sentences: [Sentence]
    }

    let speakers: [Speaker]?
    let segments: [Segment]

    func name(of segment: Segment) -> String? {
        guard let id = segment.speakerId, let speaker = speakers?.first(where: { $0.speakerId == id }) else { return nil }
        return speaker.name.hasPrefix("Unknown") ? nil : speaker.name
    }

    var text: String {
        segments.compactMap { segment in
            let sentence = segment.sentences.map(\.text).joined(separator: " ")
            guard !sentence.isEmpty else { return nil }
            return (name(of: segment).map { $0 + ": " } ?? "") + sentence
        }
        .joined(separator: "\n")
    }

    var minutes: Int {
        Int((segments.flatMap(\.sentences).map(\.end).max() ?? 0) / 60)
    }

    var names: [String] {
        (speakers ?? []).map(\.name).filter { !$0.hasPrefix("Unknown") }
    }
}

extension InderesAPI {
    static func transcript(id: String) async throws -> Transcript? {
        let query = """
            query($id: ID) {
              content(id: $id) { ... on Webcast { transcript { speakers { speakerId name } segments { speakerId sentences { start end text } } } } }
            }
            """
        let payload: TranscriptPayload = try await send(query: query, variables: TranscriptVariables(id: id))
        return payload.content?.transcript
    }

    private struct TranscriptVariables: Encodable {
        let id: String
    }

    private struct TranscriptPayload: Decodable {
        struct Content: Decodable {
            let transcript: Transcript?
        }

        let content: Content?
    }
}

struct TranscriptCard: View {
    let presentation: Presentation
    @State private var transcript: Transcript?
    @State private var hasLoaded = false
    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            if let transcript, !transcript.text.isEmpty {
                let usesAI = OnDeviceAI.isAvailable(locale: locale)
                VStack(alignment: .leading, spacing: 14) {
                    NavigationLink {
                        TranscriptDetail(presentation: presentation, previous: nil, transcript: transcript)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "text.quote")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.tint)
                                .frame(width: 40, height: 40)
                                .background(.tint.opacity(0.12), in: .rect(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text("Transcript")
                                        .font(.headline)
                                    if usesAI {
                                        Image(systemName: "apple.intelligence")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(.tint)
                                            .accessibilityLabel(Text("Uses Apple Intelligence"))
                                    }
                                }
                                Text(usesAI ? "\(transcript.minutes) minutes. Key quotes, Q&A, tone and search" : "\(transcript.minutes) minutes. Full text and search")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(.rect)
                        .panel()
                    }
                    .buttonStyle(.plain)
                    SummaryCard(id: "transcript-" + presentation.id, title: presentation.title, text: transcript.text, heading: "The webcast in short", footnote: "Summarised on your iPhone from Inderes' transcript. Check the recording before you act on it.")
                }
            }
        }
        .task(id: presentation.id) {
            guard !hasLoaded, presentation.hasStarted else { return }
            hasLoaded = true
            transcript = try? await InderesAPI.transcript(id: presentation.id)
        }
    }
}

struct TranscriptPage: View {
    let presentation: Presentation
    let transcript: Transcript

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(verbatim: presentation.title)
                    .font(.title3.weight(.semibold))
                    .padding(.horizontal, 4)
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(transcript.segments.enumerated()), id: \.offset) { index, segment in
                        let sentence = segment.sentences.map(\.text).joined(separator: " ")
                        if !sentence.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    if let name = transcript.name(of: segment) {
                                        Text(verbatim: name)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(.tint)
                                    }
                                    if let start = segment.sentences.first?.start {
                                        Text(verbatim: Self.clock(start))
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                    }
                                }
                                .font(.caption)
                                Text(verbatim: sentence)
                                    .font(.body)
                            }
                        }
                    }
                }
                .panel()
                Text("Transcript by Inderes. It is machine written and can contain errors.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Transcript"))
    }

    private static func clock(_ seconds: Double) -> String {
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct CompanyStatusCard: View {
    let company: Company
    let isHidden: Bool
    @State private var universe = Universe.shared
    @State private var points: [String]?
    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            if !isHidden, company.slug != nil, universe.builtAt != nil {
                let facts = universe.facts(for: company, locale: locale)
                let shown = Array(BriefingPlanner.ordered(facts, now: .now).filter { $0.ref.kind != .move && !$0.isRoutine }.prefix(4))
                let target = company.slug.flatMap { BriefingPlanner.target(slug: $0, facts: facts, section: .stocks, now: .now) }
                if !shown.isEmpty || target != nil {
                    statusView(shown, target: target)
                }
            }
        }
        .task(id: company.slug) {
            await universe.load(locale: locale)
        }
    }

    private func statusView(_ facts: [Fact], target: BriefingPlan.Target?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Status today")
            VStack(alignment: .leading, spacing: 14) {
                if let target, let points = points ?? TextSummary.cachedKeyPoints(id: target.id, locale: locale) {
                    DigestView(digest: Briefing.Digest(ref: target.ref, points: points))
                    if !facts.isEmpty {
                        Divider()
                    }
                }
                ForEach(facts) { fact in
                    FactLine(ref: fact.ref, strip: company.name)
                }
            }
            .panel()
            .animation(.smooth, value: points)
        }
        .task(id: target?.id) {
            guard let target, OnDeviceAI.isAvailable(locale: locale) else { return }
            points = await TextSummary.keyPoints(id: target.id, title: target.title, text: target.text, locale: locale)
        }
    }
}
