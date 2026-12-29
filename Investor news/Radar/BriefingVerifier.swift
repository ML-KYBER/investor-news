import Foundation

enum BriefingVerifier {
    static func numbers(in text: String) -> [String] {
        text.matches(of: /[0-9]+(?:[.,][0-9]+)*/).map { normalized(String($0.output)) }
    }

    static func isConsistent(_ text: String, with facts: [String]) -> Bool {
        let known = Set(facts.flatMap { numbers(in: $0) })
        return numbers(in: text).allSatisfy(known.contains)
    }

    private static func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: ".", with: ",")
    }
}
