import Foundation
import Testing
@testable import InvestorNews

struct SummaryTests {
    @Test func aPointWithAnInventedNumberIsDropped() {
        let points = TextSummary.checked(["Revenue grew 18% to DKK 528 million.", "Revenue grew 8% in the quarter.", "The share price rose 28% on the news."], danish: false, source: "en", text: "Revenue grew 18% to DKK 528 million, and service grew 28%.")
        #expect(points == ["Revenue grew 18% to DKK 528 million.", "The share price rose 28% on the news."])
    }

    @Test func danishPointsFromEnglishTextsGetDanishNumbers() {
        let points = TextSummary.checked(["Omsætningen steg 7.4% til 28 billioner kroner."], danish: true, source: "en", text: "Revenue rose 7.4% to DKK 28 billion.")
        #expect(points == ["Omsætningen steg 7,4 % til 28 milliarder kroner."])
    }

    @Test func aThousandsPointIsNotTurnedIntoADecimalComma() {
        let points = TextSummary.checked(["Omsætningen blev 5.260 mio. kr."], danish: true, source: "en", text: "Revenue was DKK 5,260 million.")
        #expect(points == ["Omsætningen blev 5.260 mio. kr."])
    }

    @Test func dashesAndMarkdownAreCleanedAndTwinsAreDropped() {
        let points = TextSummary.checked(["- **Service** grew \u{2014} again", "Service grew, again", "Short"], danish: false, source: "en", text: "")
        #expect(points == ["Service grew, again"])
    }

    @Test func aLongTextIsCutBetweenParagraphsAndLosesNothing() {
        let paragraphs = (0..<40).map { "\($0) " + String(repeating: "word ", count: 60).trimmingCharacters(in: .whitespaces) }
        let chunks = TextSummary.split(paragraphs.joined(separator: "\n\n"))
        #expect(chunks.count > 1)
        #expect(chunks.allSatisfy { $0.count <= TextSummary.chunkSize })
        #expect(chunks.flatMap { $0.components(separatedBy: "\n") } == paragraphs)
        #expect(TextSummary.split(" \n \n").isEmpty)
    }

    @Test func webTextBecomesPlainText() {
        #expect("<p>Profit &amp; loss</p><ul><li>First</li><li>Second &#230;</li></ul>".htmlPlainText == "Profit & loss\n\n• First\n• Second æ")
        #expect("5 &lt; 10 &amp;lt; R&D &unknown; &#x41;".htmlPlainText == "5 < 10 &lt; R&D &unknown; A")
    }
}

struct TranscriptTests {
    private let transcript = SampleTranscript.transcript

    @Test func questionsAreTiedToTheRightAnswer() {
        let exchanges = TranscriptAnalysis.exchanges(in: transcript)
        #expect(exchanges.map(\.asker) == ["Karla Møllehave", "Viggo Norddal"])
        #expect(exchanges.map(\.answerer) == ["Runa Havnlund", "Ebbe Klintvang"])
        #expect(exchanges.first?.question.contains("order backlog") == true)
        #expect(exchanges.first?.answer.contains("a little more than half") == true)
        #expect(exchanges.allSatisfy { !$0.answer.contains("next question") })
    }

    @Test func aCallWithoutQuestionsGivesNone() {
        let opening = Transcript(speakers: transcript.speakers, segments: Array(transcript.segments.prefix(8)))
        #expect(TranscriptAnalysis.exchanges(in: opening).isEmpty)
        #expect(TranscriptAnalysis.exchanges(in: Transcript(speakers: nil, segments: [])).isEmpty)
    }

    @Test func aQuoteHasToBeWordForWord() {
        let quotes = TranscriptAnalysis.quotes([
            "\u{201C}All three segments grew.\u{201D}",
            "Digital grew fastest, by 39% to DKK 53 million",
            "Digital grew the fastest, by 39% to DKK 53 million.",
            "digital grew fastest by 39% to dkk 53 million",
            "It was strong.",
        ], in: transcript)
        #expect(quotes.map(\.text) == ["All three segments grew.", "Digital grew fastest, by 39% to DKK 53 million"])
        #expect(quotes.allSatisfy { $0.speaker == "Ebbe Klintvang" && ($0.start ?? 0) > 0 })
    }

    @Test func theClockCountsMinutesPastTheHour() {
        #expect(TranscriptAnalysis.clock(65.9) == "1:05")
        #expect(TranscriptAnalysis.clock(3725) == "62:05")
    }
}
