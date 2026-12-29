import Foundation

enum SampleTranscript {
    struct Chapter {
        let title: String
        let turns: [Turn]
    }

    struct Turn {
        let speaker: String
        let text: String
    }

    private static let host = "Moderator"
    private static let chief = "Runa Havnlund"
    private static let finance = "Ebbe Klintvang"
    private static let wordsPerSecond = 2.4

    static let chapters = [
        Chapter(title: "Welcome", turns: [
            Turn(speaker: host, text: "Good morning and welcome to this sample presentation of Tindvik Energi's interim report for the third quarter of 2026. The company and every figure in it are invented."),
            Turn(speaker: chief, text: "Good morning, and thank you for joining. My name is Runa Havnlund and I am the chief executive. With me is our chief financial officer, Ebbe Klintvang."),
            Turn(speaker: finance, text: "Good morning from me as well."),
        ]),
        Chapter(title: "Highlights", turns: [
            Turn(speaker: chief, text: "It was a strong quarter. Revenue rose 18% to DKK 528 million, and the EBITDA margin widened by 2.2 points to 16.3%. Order intake was DKK 612 million, which is more than we delivered, so the book-to-bill ratio was 1.16. The order backlog now stands at DKK 2,340 million, up 16% on a year ago. Three things drove the quarter. Service grew 19% as more turbines came under long contracts. Digital passed 10% of revenue for the first time. And we have raised our outlook for 2026 on both revenue and margin."),
        ]),
        Chapter(title: "Revenue", turns: [
            Turn(speaker: finance, text: "Thank you, Runa. Quarterly revenue reached DKK 528 million, against DKK 446 million in the same quarter last year. That is the fourth quarter in a row with growth of 18% or more. For the first nine months revenue was DKK 1,503 million, up 18%. EBITDA was DKK 86 million in the quarter, compared with DKK 63 million a year ago. The margin improved because the factory ran closer to full capacity and because service and software carry higher margins than new systems. We do not expect every quarter to improve at this pace, as deliveries move between quarters."),
        ]),
        Chapter(title: "Segments", turns: [
            Turn(speaker: finance, text: "All three segments grew. Turbine systems is still the largest with revenue of DKK 301 million, up 15%, or 57% of the group. Service came in at DKK 174 million, up 19%, and makes up 33%. Digital grew fastest, by 39% to DKK 53 million. The software is sold by subscription, so most of that revenue repeats next year."),
        ]),
        Chapter(title: "Outlook", turns: [
            Turn(speaker: chief, text: "That brings me to the outlook. We now expect revenue of DKK 2,020 to 2,080 million in 2026. Before, we expected DKK 1,950 to 2,050 million. We expect an EBITDA margin of 15.5 to 16.5%, up from 15 to 16% before. The backlog covers all of the fourth quarter and a good part of next year. The main risk is timing. If a customer postpones an installation because of weather at sea, revenue moves with it. We publish the annual report on 25 February 2027."),
        ]),
        Chapter(title: "Questions", turns: [
            Turn(speaker: host, text: "Thank you. We will now take your questions, and the first one comes from Karla Møllehave."),
            Turn(speaker: "Karla Møllehave", text: "Good morning, and congratulations on the quarter. Book-to-bill was 1.16. How much of the order backlog do you expect to deliver in 2027?"),
            Turn(speaker: chief, text: "We expect to deliver a little more than half of it in 2027. The rest is mostly service contracts that run for several years. That gives us good visibility, but it also means the backlog does not turn into revenue all at once."),
            Turn(speaker: host, text: "Thank you. The next question comes from Viggo Norddal."),
            Turn(speaker: "Viggo Norddal", text: "Thank you. The margin rose by more than two points. How much of that is lasting, and how much is a favourable mix?"),
            Turn(speaker: finance, text: "Roughly half of it is mix. The other half comes from better use of the factory, and we expect to keep that part. That is also why we raised the margin range by only half a point."),
            Turn(speaker: host, text: "That was the last question. I hand back to Runa Havnlund for a final word."),
            Turn(speaker: chief, text: "Thank you for the good questions, and thank you to our colleagues for a strong quarter. We look forward to meeting you again in February."),
        ]),
    ]

    private static let built: (transcript: Transcript, starts: [Double], duration: Double) = {
        var clock = 0.0
        var starts: [Double] = []
        var segments: [Transcript.Segment] = []
        for chapter in chapters {
            starts.append(clock)
            for turn in chapter.turns {
                var sentences: [Transcript.Sentence] = []
                turn.text.enumerateSubstrings(in: turn.text.startIndex..., options: .bySentences) { sentence, _, _, _ in
                    guard let sentence = sentence?.trimmingCharacters(in: .whitespaces), !sentence.isEmpty else { return }
                    let end = clock + Double(sentence.split(separator: " ").count) / wordsPerSecond
                    sentences.append(Transcript.Sentence(start: clock, end: end, text: sentence))
                    clock = end + 0.4
                }
                segments.append(Transcript.Segment(speakerId: turn.speaker, sentences: sentences))
                clock += 0.6
            }
        }
        var names: [String] = []
        for turn in chapters.flatMap(\.turns) where !names.contains(turn.speaker) {
            names.append(turn.speaker)
        }
        let speakers = names.map { Transcript.Speaker(speakerId: $0, name: $0) }
        return (Transcript(speakers: speakers, segments: segments), starts, clock)
    }()

    static var transcript: Transcript { built.transcript }
    static var starts: [Double] { built.starts }
    static var duration: Double { built.duration }
}
