import Foundation

enum EarningsWriter {
    private static let keys = ["forventning", "forventer", "outlook", "guidance", "expect", "helår", "full year", "full-year", "fastholder", "opjusterer", "nedjusterer", "raises", "lowers", "maintains", "upgrade", "downgrade"]

    private static let forward = ["expect", "forvent", "outlook", "guidance", "målsætning", "target", "anticipat", "forecast", "prognos", "ambition"]

    static func guidanceText(from html: String) -> String? {
        let lines = html.htmlPlainText.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var picked: [String] = []
        var total = 0
        var carry = 0
        for line in lines {
            let matches = line.count > 30 && keys.contains { line.localizedCaseInsensitiveContains($0) }
            guard matches || (carry > 0 && line.count >= 8 && line.count <= 300) else {
                carry = 0
                continue
            }
            guard total + line.count <= 2500 else { break }
            picked.append(line)
            total += line.count
            carry = line.hasSuffix(":") ? 5 : max(0, carry - 1)
        }
        return picked.isEmpty ? nil : picked.joined(separator: "\n")
    }

    static func forwardSentences(in text: String) -> [String] {
        var sentences: [String] = []
        var header: String?
        for line in text.components(separatedBy: "\n") {
            let parts = line.split(separator: /[.!?]\s+(?=[A-ZÆØÅ0-9])/).map(String.init)
            for part in parts {
                let sentence = header.map { $0 + " " + part } ?? part
                if forward.contains(where: { sentence.localizedCaseInsensitiveContains($0) }) {
                    sentences.append(sentence)
                }
            }
            header = line.hasSuffix(":") ? line : (line.count > 200 ? nil : header)
        }
        return sentences
    }

    static func guidanceLines(_ drafts: [(metric: String, figure: String, status: String)], text: String) -> [GuidanceLine] {
        let sentences = forwardSentences(in: text)
        var lines: [GuidanceLine] = []
        for draft in drafts {
            let metric = OnDeviceAI.clean(draft.metric)
            let figure = OnDeviceAI.clean(draft.figure)
            guard (2...40).contains(metric.count), (1...80).contains(figure.count), figure.contains(where: \.isNumber), sentences.contains(where: { BriefingVerifier.isConsistent(figure, with: [$0]) }), !lines.contains(where: { $0.metric.lowercased() == metric.lowercased() }) else { continue }
            lines.append(GuidanceLine(metric: metric, figure: figure, status: ["raised", "lowered", "kept"].contains(draft.status) ? draft.status : "new"))
        }
        return lines
    }

    static func figures(_ drafts: [(metric: String, figure: String, change: String)], text: String) -> [ResultsFigure] {
        var figures: [ResultsFigure] = []
        for draft in drafts {
            let metric = OnDeviceAI.clean(draft.metric)
            let figure = OnDeviceAI.clean(draft.figure)
            let change = OnDeviceAI.clean(draft.change)
            guard (2...40).contains(metric.count), (1...80).contains(figure.count), figure.contains(where: \.isNumber), BriefingVerifier.isConsistent(figure, with: [text]), !figures.contains(where: { $0.metric.lowercased() == metric.lowercased() }) else { continue }
            let checkedChange = change.count > 1 && change.count <= 60 && BriefingVerifier.isConsistent(change, with: [text]) ? change : nil
            figures.append(ResultsFigure(metric: metric, figure: figure, change: checkedChange))
        }
        return figures
    }
}
