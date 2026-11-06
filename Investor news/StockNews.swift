import Foundation

nonisolated enum StockNews {
    static func matches(title: String, topic: NewsTopic) -> Bool {
        switch topic {
        case .culture:
            return false
        case .announcements:
            return true
        default:
            break
        }
        let words = words(in: title)
        let lower = words.map { $0.lowercased() }
        if let company = company(in: words, lower: lower), !company.isGlobal || ![.denmark, .world, .politics].contains(topic) {
            return true
        }
        return mentionsMarket(lower)
    }

    private struct Company {
        let words: [String]
        let isGlobal: Bool
        let isCapitalized: Bool
    }

    private static func words(in text: String) -> [String] {
        var words: [String] = []
        var current = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if scalar.properties.isAlphabetic || ("0"..."9").contains(scalar) {
                current.append(scalar)
                continue
            }
            if !current.isEmpty {
                words.append(String(current))
                current = String.UnicodeScalarView()
            }
            if scalar == "&" || scalar == "+" {
                words.append(String(scalar))
            }
        }
        if !current.isEmpty {
            words.append(String(current))
        }
        return words
    }

    private static func company(in words: [String], lower: [String]) -> Company? {
        for start in lower.indices {
            let word = lower[start]
            var candidates = companies[word] ?? []
            if word.hasSuffix("s") {
                candidates += companies[String(word.dropLast())] ?? []
            }
            for company in candidates where start + company.words.count <= lower.count {
                let isMatch = company.words.indices.allSatisfy { offset in
                    let word = lower[start + offset]
                    return word == company.words[offset] || (offset == company.words.count - 1 && word == company.words[offset] + "s")
                }
                if isMatch, !company.isCapitalized || words[start].unicodeScalars.first?.properties.isUppercase == true {
                    return company
                }
            }
        }
        return nil
    }

    private static func mentionsMarket(_ words: [String]) -> Bool {
        let bytes = words.map { Array($0.utf8) }
        let joined = Array(words.joined(separator: " ").utf8)
        if phrases.contains(where: { has(joined, $0) }) {
            return true
        }
        for (index, word) in bytes.enumerated() {
            if marketWords.contains(words[index]) || parts.contains(where: { has(word, $0) }) || prefixes.contains(where: { begins(word, $0) }) {
                return true
            }
            if has(word, stock), !has(word, brush) {
                return true
            }
            if words[index] == "shares", index + 1 < bytes.count, moves.contains(where: { begins(bytes[index + 1], $0) }) {
                return true
            }
            if guidanceVerbs.contains(words[index]), bytes.dropFirst(index + 1).prefix(3).contains(where: { begins($0, expectation) || begins($0, forecast) }) {
                return true
            }
        }
        return false
    }

    private static func has(_ bytes: [UInt8], _ part: [UInt8]) -> Bool {
        guard !part.isEmpty, part.count <= bytes.count else { return false }
        var start = 0
        while start + part.count <= bytes.count {
            if begins(bytes, part, at: start) {
                return true
            }
            start += 1
        }
        return false
    }

    private static func begins(_ bytes: [UInt8], _ prefix: [UInt8], at start: Int = 0) -> Bool {
        guard start + prefix.count <= bytes.count else { return false }
        var offset = 0
        while offset < prefix.count {
            if bytes[start + offset] != prefix[offset] {
                return false
            }
            offset += 1
        }
        return true
    }

    private static let companies: [String: [Company]] = {
        var index: [String: [Company]] = [:]
        for (names, isGlobal) in [(danish, false), (global, true)] {
            for name in names {
                let parts = words(in: name).map { $0.lowercased() }
                guard let first = parts.first else { continue }
                index[first, default: []].append(Company(words: parts, isGlobal: isGlobal, isCapitalized: name.first?.isUppercase == true))
            }
        }
        return index
    }()

    private static let danish = [
        "Novo", "Nordea", "DSV", "Danske Bank", "Genmab", "Vestas", "Ørsted", "Mærsk", "Maersk", "A.P. Møller", "Sampo", "Novonesis", "Novozymes",
        "Coloplast", "Carlsberg", "Tryg", "Demant", "Pandora", "Jyske Bank", "Sydbank", "ALK", "ISS", "NKT", "Lundbeck", "Københavns Lufthavne",
        "Ringkjøbing Landbobank", "FLSmidth", "Alm. Brand", "Torm", "Rockwool", "Royal Unibrew", "Schouw", "Ambu", "Bavarian Nordic", "GN",
        "Zealand Pharma", "Netcompany", "Aarsleff", "ChemoMetec", "BioMar", "UIE", "Embla Medical", "Jeudan", "D/S Norden", "DFDS", "SJF Bank", "NTG",
        "Boozt", "Scandinavian Tobacco", "SP Group", "Gubra", "Lån & Spar", "Lån og Spar", "InstallatørGruppen", "Skjern Bank", "Tivoli",
        "Andelskassers Bank", "Djurslands Bank", "Matas", "Føroya Banki", "Better Collective", "Grønlandsbanken", "Parken Sport", "AO Johansen",
        "A&O Johansen", "cBrain", "MT Højgaard", "Trifork", "Kreditbanken", "H+H", "Bang & Olufsen", "B&O", "Fynske Bank", "NNIT", "North Media",
        "Lollands Bank", "Flügger", "Prime Office", "RTX", "FirstFarms", "Møns Bank", "TCM Group", "Harboe", "Gyldendal", "Investeringsselskabet Luxor",
        "HusCompagniet", "BioPorto", "Gabriel Holding", "Copenhagen Capital", "GreenMobility", "Trophy Games", "Donkey Republic", "EgnsINVEST",
        "Hvidbjerg Bank", "Papirfabrikken", "German High Street", "Swiss Properties", "Cemat", "Scandinavian Investment Group", "Dataproces",
        "Agat Ejendomme", "Glunz & Jensen", "Roblon", "Brødrene Klee", "Brdr. Klee", "Newcap", "BactiQuant", "WindowMaster", "Konsolidator", "Erria",
        "Pharma Equity", "Dantax", "Scandinavian Medical Solutions", "Ennogie", "Q-Interline", "Agillic", "Nexcom", "Virogates", "Østasiatisk Kompagni",
        "FastPassCorp", "Danish Aerospace", "Alefarm", "Rovsing", "Unlimit", "Stenocare", "Wirtek", "Mdundo", "Bar Djus", "Movinn", "Monsenso",
        "FOM Technologies", "Atlantic Petroleum",
    ]

    private static let global = [
        "Apple", "Microsoft", "Nvidia", "Tesla", "Amazon", "Alphabet", "Google", "Meta", "Netflix", "Intel", "AMD", "Broadcom", "Oracle", "Salesforce",
        "IBM", "Palantir", "Boeing", "Airbus", "JPMorgan", "Goldman Sachs", "Morgan Stanley", "Berkshire Hathaway", "BlackRock", "Walmart", "Coca-Cola",
        "PepsiCo", "McDonald's", "Disney", "Nike", "Starbucks", "Pfizer", "Eli Lilly", "Johnson & Johnson", "Merck", "AstraZeneca", "GSK", "Novartis",
        "Roche", "Sanofi", "Nestlé", "Unilever", "LVMH", "L'Oréal", "Shell", "BP", "ExxonMobil", "Exxon", "Chevron", "TotalEnergies", "Equinor", "SAP",
        "Siemens", "Volkswagen", "BMW", "Mercedes-Benz", "Stellantis", "ASML", "Philips", "Heineken", "Ericsson", "Nokia", "Volvo", "H&M", "Spotify",
        "Saab", "Toyota", "Sony", "Samsung", "TSMC", "Alibaba", "Tencent", "BYD", "Xiaomi", "HSBC", "Barclays", "UBS", "Deutsche Bank", "Santander",
        "Uber", "Airbnb", "Coinbase",
    ]

    private static let phrases = [
        "wall street", "s & p", "dow jones", "hang seng", "share price", "market cap", "bull market", "bear market", "market talk", "markets wrap",
        "hedge fund", "goes public", "piazza affari", "cac 40", "sell off",
    ].map { Array($0.utf8) }

    private static let marketWords: Set<String> = [
        "c25", "obx", "aex", "dax", "nasdaq", "nikkei", "ftse", "stoxx", "ipo", "futures", "guidance", "strateg", "strategen", "strateger", "investor",
        "investoren", "investorer", "investorerne", "investors", "stock", "stocks", "earnings", "buyback", "buybacks", "analyst", "analysts", "quarterly",
        "selloff", "profit", "profits", "q1", "q2", "q3", "q4", "merger", "mergers", "emissionen", "bourse", "borsa", "bolsa", "acciones", "ricavi", "azioni", "azionisti", "azionista",
    ]

    private static let parts = ["aktie", "aksje", "aktionær", "börs", "regnskab", "kvartal", "analytiker", "overtagelsestilbud", "dividend", "kapitalmarked"].map { Array($0.utf8) }

    private static let prefixes = [
        "kursfald", "kurshop", "kursstig", "kursmål", "kursraket", "kursdyk", "kursfest", "kursrekord", "kursrutsch", "kurssturz", "kursziel", "indeks",
        "udbytte", "utbytte", "utdelning", "omx", "nedjuster", "opjuster", "nedpræciser", "handelsdag", "købstilbud", "hedgefond", "shortsælger",
        "shortposition", "markedsværdi", "notering", "shareholder", "takeover", "anleger", "übernahme", "quartal", "actionnaire", "bénéfice", "trimestr",
        "ibex", "accionista", "cotiza", "aandeel", "aandelen", "beurs", "kwartaal", "overname",
    ].map { Array($0.utf8) }

    private static let moves = [
        "ris", "rose", "fall", "fell", "jump", "slump", "tumbl", "surg", "drop", "soar", "sink", "sank", "slid", "plung", "rall", "climb", "gain", "edg",
        "spik", "crash", "slip", "dip", "rebound", "hit", "extend",
    ].map { Array($0.utf8) }

    private static let guidanceVerbs: Set<String> = ["hæver", "sænker", "fastholder", "indfrier", "justerer", "indsnævrer", "løfter", "opdaterer", "skruer"]

    private static let stock = Array("børs".utf8)
    private static let brush = Array("børste".utf8)
    private static let expectation = Array("forventning".utf8)
    private static let forecast = Array("prognose".utf8)
}
