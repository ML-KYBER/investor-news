import FoundationModels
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
nonisolated struct StatusDraft {
    @Guide(description: "One or two short sentences on how the company's day looks, using only the facts.")
    var text: String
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

    static func summarize(id: String, title: String, text: String, locale: Locale, progress: @escaping (Int, Int) -> Void) async -> [String]? {
        if let entry = cache[id] {
            return entry.points
        }
        guard OnDeviceAI.isAvailable(locale: locale) else { return nil }
        let chunks = Array(split(text).prefix(maxChunks))
        guard !chunks.isEmpty else { return nil }
        let danish = locale.language.languageCode?.identifier == "da"
        let instructions = danish
            ? "Du sammenfatter en tekst fra appen Investor news for en investor. Brug kun oplysninger fra teksten. Opfind ingen tal eller navne. Skriv korte, konkrete sætninger på dansk uden tankestreger."
            : "You summarise a text from the Investor news app for an investor. Use only information from the text. Do not invent numbers or names. Write short, concrete sentences in English without dashes."
        var points: [String] = []
        for (index, chunk) in chunks.enumerated() {
            progress(index + 1, chunks.count)
            let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
            let prompt = (danish ? "Titel: \(title)\nTekst:\n" : "Title: \(title)\nText:\n") + chunk
            guard let response = try? await session.respond(to: prompt, generating: ChunkDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 260)) else { continue }
            points += response.content.points.map(OnDeviceAI.clean).filter { !$0.isEmpty }
        }
        guard !points.isEmpty else { return nil }
        var result = points
        if chunks.count > 1 {
            let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
            let list = points.prefix(24).enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
            let prompt = (danish ? "Titel: \(title)\nPunkter fra teksten:\n" : "Title: \(title)\nPoints from the text:\n") + list + (danish ? "\n\nSaml dem til tre til fem punkter." : "\n\nMerge them into three to five points.")
            if let response = try? await session.respond(to: prompt, generating: MergeDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 320)) {
                let merged = response.content.points.map(OnDeviceAI.clean).filter { !$0.isEmpty }
                if merged.count >= 2 {
                    result = merged
                }
            }
        }
        result = Array(result.prefix(5))
        cache[id] = Entry(date: .now, points: result)
        if cache.count > 80 {
            for key in cache.sorted(by: { $0.value.date < $1.value.date }).prefix(cache.count - 80).map(\.key) {
                cache.removeValue(forKey: key)
            }
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(cache), forKey: storageKey)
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

extension OnDeviceAI {
    private static var statuses: [String: String] = [:]

    static func status(company: String, facts: [String], locale: Locale) async -> String? {
        guard !facts.isEmpty, isAvailable(locale: locale) else { return nil }
        let key = company + facts.joined()
        if let cached = statuses[key] {
            return cached
        }
        let danish = locale.language.languageCode?.identifier == "da"
        let instructions = danish
            ? "Du beskriver kort, hvordan dagen ser ud for et selskab, ud fra de nummererede fakta fra appen. Gengiv tal ordret fra faktaene, for eksempel -2,7 % eller 152,90 DKK, og nævn selskabets navn. Skriv aldrig en generel sætning uden tal. Opfind intet. Skriv på dansk i en til to korte sætninger uden tankestreger. Eksempel: DFDS faldt 2,7 % til 152,90 DKK uden nyheder, men Børsen skriver om pres på fragtpriserne, og regnskabet kommer 5. februar."
            : "You briefly describe how the day looks for a company, from the numbered facts in the app. Repeat numbers exactly as in the facts, for example -2.7 % or 152.90 DKK, and name the company. Never write a general sentence without numbers. Invent nothing. Write in English in one or two short sentences without dashes. Example: DFDS fell 2.7 % to 152.90 DKK without news, but Børsen writes about pressure on freight rates, and results are due on 5 February."
        let prompt = (danish ? "Selskab: \(company)\nFakta:\n" : "Company: \(company)\nFacts:\n") + facts.enumerated().map { "\($0.offset + 1). " + $0.element }.joined(separator: "\n")
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
        guard let response = try? await session.respond(to: prompt, generating: StatusDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 120)) else { return nil }
        let text = clean(response.content.text)
        guard BriefingVerifier.isSubstantive(text, lines: facts, names: [company]) else { return nil }
        statuses[key] = text
        return text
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

    var body: some View {
        Group {
            if let transcript, !transcript.text.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    SummaryCard(id: "transcript-" + presentation.id, title: presentation.title, text: transcript.text, heading: "The webcast in short", footnote: "Summarised on your iPhone from Inderes' transcript. Check the recording before you act on it.")
                    NavigationLink {
                        TranscriptPage(presentation: presentation, transcript: transcript)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "text.quote")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tint)
                                .frame(width: 30, height: 30)
                                .background(.tint.opacity(0.12), in: .circle)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Read the transcript")
                                    .font(.headline)
                                Text("\(transcript.minutes) minutes, \(transcript.segments.count) segments")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .panel()
                    }
                    .buttonStyle(.plain)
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
    @State private var status: String?
    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            if !isHidden, company.slug != nil, universe.builtAt != nil {
                let facts = Array(universe.facts(for: company, locale: locale).prefix(6))
                if !facts.isEmpty {
                    statusView(facts)
                }
            }
        }
        .task(id: company.slug) {
            await universe.load(locale: locale)
        }
    }

    private func statusView(_ facts: [Fact]) -> some View {
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "Status today")
                    VStack(alignment: .leading, spacing: 14) {
                        if let status {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "apple.intelligence")
                                    .foregroundStyle(.tint)
                                Text(verbatim: status)
                                    .font(.subheadline)
                            }
                            Divider()
                        }
                        ForEach(facts.prefix(4)) { fact in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: fact.ref.kind.symbol)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tint)
                                    .frame(width: 22, height: 22)
                                    .background(.tint.opacity(0.12), in: .circle)
                                Text(fact.styled)
                                    .font(.subheadline)
                            }
                        }
                    }
                    .panel()
                    .animation(.smooth, value: status)
                }
                .task(id: facts.map(\.id).joined()) {
                    status = await OnDeviceAI.status(company: company.name, facts: facts.map(\.line), locale: locale)
                }
    }
}
