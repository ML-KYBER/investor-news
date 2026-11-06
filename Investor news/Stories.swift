import Foundation

nonisolated enum Stories {
    private struct Title {
        var tokens: Set<String> = []
        var names: Set<String> = []
    }

    private static let threshold = 0.5
    private static let window: TimeInterval = 36 * 3600

    private static let stopWords = Set("""
    og i at det en den til er som på de med han af for ikke der var mig sig men et har om vi min havde ham hun nu over da fra du ud sin dem os op man hans hvor eller hvad skal selv her alle vil blev kunne ind når være dog noget ville jo deres efter ned skulle denne end dette mit også under have dig anden hende mine alt meget sit sine vor mod disse hvis din nogle hos blive mange ad bliver hendes været sådan får nye nyt kan siger sagde mere flere ny første går gør giver mens igen stor store hele
    the a an and or of to in on at for with by from as is are was were be been has have had will would can could not no but its it this that these those after before over under into about amid against new says said say more than up down out off how why what who when where your you we they their our his her he she just still also now first may might should
    der die das und mit für von auf den dem des ein eine einen einem einer ist sich nach bei aus wie nicht auch mehr über vor zum zur wird werden hat haben sind war im am es sie er ich so noch nur schon um bis gegen ohne durch neue neuen
    le la les des une un du de et en dans pour sur par avec qui que est pas plus aux son sa ses ces après sont leur au ce cette il elle ne se
    el los las del por para con una uno que sus más tras como sobre entre al lo se su
    il della delle degli per con una che sono nel nella alla dal dei gli ed alle anche dopo
    het van een voor met niet zijn naar bij ook dat wordt worden over door
    och att som för inte till från ett efter på är av om har kan ska vill nya
    ikke til fra etter som har skal vil blir nye på av om er kan
    """.split(whereSeparator: \.isWhitespace).map { fold(String($0)) })

    static func group(_ headlines: [Headline], now: Date = .now) -> [Headline] {
        let words = headlines.map { $0.title.split { !$0.isLetter && !$0.isNumber }.map(String.init) }
        let lowercase = Set(words.joined().filter { $0.first?.isLowercase == true }.map(fold))
        let titles = words.map { parse($0, lowercase: lowercase) }
        var frequency: [String: Int] = [:]
        for title in titles {
            for token in title.tokens {
                frequency[token, default: 0] += 1
            }
        }
        let count = Double(headlines.count)
        let weight = frequency.mapValues { log((count + 1) / (Double($0) + 0.5)) }

        let order = headlines.indices.sorted {
            (headlines[$0].frontPage ?? .max, headlines[$1].date) < (headlines[$1].frontPage ?? .max, headlines[$0].date)
        }
        var clusters: [[Int]] = []
        var index: [String: [Int]] = [:]
        for item in order {
            var best: (cluster: Int, similarity: Double)?
            for cluster in Set(titles[item].tokens.flatMap { index[$0] ?? [] }) {
                let members = clusters[cluster]
                guard !members.contains(where: { headlines[$0].source == headlines[item].source }) else { continue }
                for member in members where abs(headlines[member].date.timeIntervalSince(headlines[item].date)) < window {
                    let value = similarity(titles[item], titles[member], weight: weight)
                    if value >= threshold, value > best?.similarity ?? 0 {
                        best = (cluster, value)
                    }
                }
            }
            let cluster = best?.cluster ?? clusters.count
            if best == nil {
                clusters.append([item])
            } else {
                clusters[cluster].append(item)
            }
            for token in titles[item].tokens where index[token]?.last != cluster {
                index[token, default: []].append(cluster)
            }
        }

        var result = headlines
        for (story, members) in clusters.enumerated() {
            let outlets = members.sorted {
                let a = headlines[$0], b = headlines[$1]
                return (a.imageURL == nil ? 1 : 0, a.frontPage ?? .max, a.date) < (b.imageURL == nil ? 1 : 0, b.frontPage ?? .max, b.date)
            }
            .map { headlines[$0].source }
            let score = members.reduce(0.0) { total, member in
                let headline = headlines[member]
                let age = now.timeIntervalSince(headline.date) / 3600
                var value = age < 24 ? 0.5 * pow(0.5, age / 18) : 0
                if let position = headline.frontPage {
                    value += 1 / (1 + Double(position) / 4)
                }
                return total + value * importance(of: headline.topic)
            }
            for member in members {
                result[member].story = story
                result[member].score = score
                result[member].outlets = outlets
            }
        }
        return result
    }

    private static func importance(of topic: NewsTopic) -> Double {
        switch topic {
        case .politics, .denmark, .world: 0.7
        case .culture: 0.3
        default: 1
        }
    }

    private static func parse(_ words: [String], lowercase: Set<String>) -> Title {
        var title = Title()
        for word in words {
            let folded = fold(word)
            if word.allSatisfy(\.isNumber) {
                if word.count >= 2 {
                    title.tokens.insert(folded)
                    title.names.insert(folded)
                }
                continue
            }
            let isAcronym = word.count >= 2 && word == word.uppercased()
            guard !stopWords.contains(folded), folded.count >= 3 || isAcronym else { continue }
            let token = String(folded.prefix(5))
            title.tokens.insert(token)
            if word.first?.isUppercase == true, !lowercase.contains(folded) {
                title.names.insert(token)
            }
        }
        return title
    }

    private static func similarity(_ a: Title, _ b: Title, weight: [String: Double]) -> Double {
        let shared = a.tokens.intersection(b.tokens)
        guard shared.count >= 2, !shared.isDisjoint(with: a.names.union(b.names)) else { return 0 }
        func total(_ tokens: Set<String>) -> Double {
            tokens.reduce(0) { $0 + (weight[$1] ?? 0) }
        }
        return total(shared) / min(total(a.tokens), total(b.tokens))
    }

    private static func fold(_ word: String) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
