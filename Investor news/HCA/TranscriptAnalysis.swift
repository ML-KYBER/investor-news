import Foundation

enum TranscriptAnalysis {
    private static let operatorWords = ["operator", "moderator", "host", "ordstyrer"]
    private static let questionWords = ["question", "questions", "spørgsmål", "q&a", "q & a"]

    static func exchanges(in transcript: Transcript) -> [TranscriptInsight.Exchange] {
        let segments = transcript.segments.filter { !$0.sentences.isEmpty }
        guard segments.count >= 6, let end = segments.last?.sentences.last?.end, end > 0 else { return [] }
        func name(_ segment: Transcript.Segment) -> String? { transcript.name(of: segment) }
        func isOperator(_ segment: Transcript.Segment) -> Bool {
            guard let speaker = name(segment)?.lowercased() else { return false }
            return operatorWords.contains { speaker.contains($0) }
        }
        var management: Set<String> = []
        for segment in segments where (segment.sentences.first?.start ?? 0) < end * 0.25 && !isOperator(segment) {
            if let speaker = name(segment) {
                management.insert(speaker)
            }
        }
        let startIndex = segments.firstIndex { segment in
            let start = segment.sentences.first?.start ?? 0
            guard start > end * 0.2 else { return false }
            if isOperator(segment) { return true }
            let text = segment.sentences.map(\.text).joined(separator: " ").lowercased()
            return questionWords.contains { text.contains($0) } && text.contains("?") == false && (name(segment).map { management.contains($0) } ?? false)
        } ?? segments.firstIndex { segment in
            (segment.sentences.first?.start ?? 0) > end * 0.5 && !(name(segment).map { management.contains($0) } ?? true)
        }
        guard let startIndex else { return [] }
        var result: [TranscriptInsight.Exchange] = []
        var index = startIndex
        while index < segments.count && result.count < 12 {
            let segment = segments[index]
            let speaker = name(segment)
            let isManagement = speaker.map { management.contains($0) } ?? false
            let text = segment.sentences.map(\.text).joined(separator: " ")
            if !isManagement && !isOperator(segment) && text.contains("?") {
                var answerParts: [String] = []
                var answerer: String?
                var next = index + 1
                while next < segments.count {
                    let candidate = segments[next]
                    let candidateName = name(candidate)
                    let candidateText = candidate.sentences.map(\.text).joined(separator: " ")
                    if isOperator(candidate) || (!(candidateName.map { management.contains($0) } ?? false) && candidateText.contains("?")) {
                        break
                    }
                    if answerer == nil { answerer = candidateName }
                    answerParts.append(contentsOf: candidate.sentences.prefix(3).map(\.text))
                    if answerParts.count >= 3 { break }
                    next += 1
                }
                let question = segment.sentences.suffix(2).map(\.text).joined(separator: " ")
                if !answerParts.isEmpty {
                    result.append(TranscriptInsight.Exchange(asker: speaker, question: question, answerer: answerer, answer: answerParts.prefix(3).joined(separator: " "), start: segment.sentences.first?.start ?? 0))
                }
                index = max(next, index + 1)
            } else {
                index += 1
            }
        }
        return result
    }

    static func quotes(_ drafts: [String], in transcript: Transcript) -> [TranscriptInsight.Quote] {
        let sentences = transcript.segments.flatMap { segment in
            segment.sentences.map { (text: $0.text, normalized: normalize($0.text), speaker: transcript.name(of: segment), start: $0.start) }
        }
        let whole = sentences.map(\.normalized).joined(separator: " ")
        var quotes: [TranscriptInsight.Quote] = []
        for draft in drafts {
            let clean = OnDeviceAI.clean(draft).trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"“”"))
            let normalized = normalize(clean)
            guard normalized.count >= 20, whole.contains(normalized), !quotes.contains(where: { normalize($0.text) == normalized }) else { continue }
            let probe = String(normalized.prefix(40))
            let home = sentences.first { $0.normalized.contains(probe) }
            quotes.append(TranscriptInsight.Quote(text: clean, speaker: home?.speaker, start: home?.start))
        }
        return quotes
    }

    static func normalize(_ text: String) -> String {
        text.lowercased().components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func clock(_ seconds: Double) -> String {
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
