import Foundation

enum TextSummary {
    static let chunkSize = 4500

    static func checked(_ points: [String], danish: Bool, source: String, text: String) -> [String] {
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

    static func split(_ text: String) -> [String] {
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
