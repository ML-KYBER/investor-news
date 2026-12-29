import FoundationModels
import SwiftUI

extension InderesAPI {
    static func transcripts(companyID: String? = nil, search: String? = nil, first: Int = 40) async throws -> [TranscriptHit] {
        let term = search.map { TranscriptFilterInput.Search(q: $0) }
        if let sample = companyID.flatMap(SampleEvents.transcripts) {
            return sample
        }
        if let companyID {
            return try await transcriptPage(TranscriptFilterInput(companyId: [companyID], regions: nil, search: term), first: first)
        }
        async let danish = transcriptPage(TranscriptFilterInput(companyId: nil, regions: ["DENMARK"], search: term), first: first)
        async let everywhere = transcriptPage(TranscriptFilterInput(companyId: nil, regions: nil, search: term), first: 100)
        let local = try await danish
        let known = Set(local.map(\.id))
        let elsewhere = ((try? await everywhere) ?? []).filter { hit in
            !known.contains(hit.id) && hit.presentation.publishers?.contains { $0.name == publisher } == true
        }
        let merged = local + elsewhere
        return search == nil ? merged.sorted { $0.presentation.liveTime > $1.presentation.liveTime } : merged
    }

    private static func transcriptPage(_ filter: TranscriptFilterInput, first: Int) async throws -> [TranscriptHit] {
        let query = """
            query($first: Int, $filter: TranscriptFilter) {
              transcripts(first: $first, filter: $filter) {
                edges {
                  node {
                    ... on VideoInterface { id title imgUrl liveTime isLive videoEmbedUrl htmlBody pageUrl }
                    ... on Content { companies { name slug squareLogoUrl } publishers { name } }
                  }
                  matches { property highlight }
                }
              }
            }
            """
        let payload: TranscriptsPayload = try await send(query: query, variables: TranscriptsVariables(first: first, filter: filter))
        return payload.transcripts.edges.map { edge in
            TranscriptHit(presentation: edge.node, highlights: (edge.matches ?? []).map(\.highlight))
        }
    }

    static func companyID(slug: String) async throws -> String? {
        if slug == SampleCompany.slug {
            return slug
        }
        let payload: CompanyIDPayload = try await send(query: "query($slug: String) { company(companySlug: $slug) { id } }", variables: CompanyIDVariables(slug: slug))
        return payload.company?.id
    }

    private struct TranscriptFilterInput: Encodable {
        struct Search: Encodable {
            let q: String
        }

        let companyId: [String]?
        let regions: [String]?
        let search: Search?
    }

    private struct TranscriptsVariables: Encodable {
        let first: Int
        let filter: TranscriptFilterInput
    }

    private struct TranscriptsPayload: Decodable {
        struct Connection: Decodable {
            struct Edge: Decodable {
                struct Match: Decodable {
                    let property: String
                    let highlight: String
                }

                let node: Presentation
                let matches: [Match]?
            }

            let edges: [Edge]
        }

        let transcripts: Connection
    }

    private struct CompanyIDVariables: Encodable {
        let slug: String
    }

    private struct CompanyIDPayload: Decodable {
        struct Company: Decodable {
            let id: String
        }

        let company: Company?
    }
}

@Generable
nonisolated struct QuotesDraft {
    @Guide(description: "Three to five short quotes copied word for word from the transcript that matter most to an investor: outlook, numbers, strategy, risks. Each at most 35 words.", .count(3...5))
    var quotes: [String]
}

@Generable
nonisolated struct ToneDraft {
    @Guide(description: "The management's tone about the outlook for the business in this call.", .anyOf(["confident", "neutral", "cautious"]))
    var tone: String
    @Guide(description: "One short sentence giving the reason, with a number from the text when there is one.")
    var reason: String
}

extension TranscriptAnalysis {
    private static func file(_ id: String, locale: Locale) -> URL {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "transcripts")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: id.replacingOccurrences(of: "/", with: "-") + "-" + (locale.language.languageCode?.identifier ?? "da") + ".json")
    }

    static func cached(_ id: String, locale: Locale) -> TranscriptInsight? {
        guard let data = try? Data(contentsOf: file(id, locale: locale)) else { return nil }
        return try? JSONDecoder().decode(TranscriptInsight.self, from: data)
    }

    static func insight(for presentation: Presentation, transcript: Transcript, locale: Locale, progress: ((TranscriptInsight) -> Void)? = nil) async -> TranscriptInsight {
        if let cached = cached(presentation.id, locale: locale) {
            return cached
        }
        var insight = TranscriptInsight()
        insight.exchanges = exchanges(in: transcript)
        progress?(insight)
        guard OnDeviceAI.isAvailable(locale: locale) else {
            return insight
        }
        let guidance = await EarningsWriter.guidance(from: transcript.text, locale: locale)
        insight.guidance = guidance ?? []
        progress?(insight)
        let picked = await quotes(in: transcript, title: presentation.title, locale: locale)
        insight.quotes = picked ?? []
        progress?(insight)
        let judged = await tone(of: transcript, locale: locale)
        if let judged {
            insight.tone = judged.tone
            insight.toneReason = judged.reason
        }
        guard !Task.isCancelled, guidance != nil, picked != nil, judged != nil else {
            return insight
        }
        save(insight, id: presentation.id, locale: locale)
        return insight
    }

    private static func save(_ insight: TranscriptInsight, id: String, locale: Locale) {
        try? JSONEncoder().encode(insight).write(to: file(id, locale: locale), options: .atomic)
    }

    private static func quotes(in transcript: Transcript, title: String, locale: Locale) async -> [TranscriptInsight.Quote]? {
        let danish = locale.language.languageCode?.identifier == "da"
        let body = String(transcript.text.prefix(9000))
        let instructions = "You read the transcript of a listed company's investor call and pick the quotes that matter most to an investor. Copy each quote word for word from the text, never rephrase, never translate, never add words. Prefer sentences with numbers, outlook, strategy or risks."
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
        let prompt = (danish ? "Titel: \(title)\nTransskription:\n" : "Title: \(title)\nTranscript:\n") + body + "\n\nPick the quotes."
        guard let response = try? await session.respond(to: prompt, generating: QuotesDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.1, maximumResponseTokens: 400)) else { return nil }
        return quotes(response.content.quotes, in: transcript)
    }

    private static func tone(of transcript: Transcript, locale: Locale) async -> (tone: String, reason: String)? {
        let body = String(transcript.text.prefix(6000))
        let danish = locale.language.languageCode?.identifier == "da"
        let instructions = danish
            ? "Du læser transskriptionen af en børsnoteret virksomheds investorpræsentation og vurderer ledelsens tone om udsigterne. Svar kort på dansk, uden markdown."
            : "You read the transcript of a listed company's investor call and judge the management's tone about the outlook. Answer briefly, no markdown."
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
        guard let response = try? await session.respond(to: (danish ? "Transskription:\n" : "Transcript:\n") + body + (danish ? "\n\nVurder tonen." : "\n\nJudge the tone."), generating: ToneDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.1, maximumResponseTokens: 120)) else { return nil }
        let reason = OnDeviceAI.clean(response.content.reason)
        guard (10...220).contains(reason.count) else { return (response.content.tone, "") }
        return (response.content.tone, reason)
    }

}
