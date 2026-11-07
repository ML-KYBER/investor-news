import Foundation

nonisolated enum StockNews {
    struct Analysis {
        var isStock = false
        var companies: [String] = []
    }

    static func analyze(title: String, topic: NewsTopic) -> Analysis {
        guard topic != .culture else { return Analysis() }
        let words = words(in: title)
        let lower = words.map { $0.lowercased() }
        var analysis = Analysis()
        var namesGlobal = false
        for company in companies(in: words, lower: lower) {
            if let slug = company.slug {
                if !analysis.companies.contains(slug) {
                    analysis.companies.append(slug)
                }
            } else {
                namesGlobal = true
            }
        }
        analysis.isStock = topic == .announcements
            || !analysis.companies.isEmpty
            || (namesGlobal && ![.denmark, .world, .politics].contains(topic))
            || mentionsMarket(lower)
        return analysis
    }

    private struct Company {
        let words: [String]
        let slug: String?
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

    private static func companies(in words: [String], lower: [String]) -> [Company] {
        var found: [Company] = []
        for start in lower.indices {
            let word = lower[start]
            var candidates = index[word] ?? []
            if word.hasSuffix("s") {
                candidates += index[String(word.dropLast())] ?? []
            }
            for company in candidates where start + company.words.count <= lower.count {
                let isMatch = company.words.indices.allSatisfy { offset in
                    let word = lower[start + offset]
                    return word == company.words[offset] || (offset == company.words.count - 1 && word == company.words[offset] + "s")
                }
                if isMatch, !company.isCapitalized || words[start].unicodeScalars.first?.properties.isUppercase == true {
                    found.append(company)
                }
            }
        }
        return found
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

    private static let index: [String: [Company]] = {
        var index: [String: [Company]] = [:]
        func add(_ name: String, slug: String?) {
            let parts = words(in: name).map { $0.lowercased() }
            guard let first = parts.first else { return }
            index[first, default: []].append(Company(words: parts, slug: slug, isCapitalized: name.first?.isUppercase == true))
        }
        for (slug, names) in danish {
            for name in names {
                add(name, slug: slug)
            }
        }
        for name in global {
            add(name, slug: nil)
        }
        return index
    }()

    private static let danish: [(slug: String, names: [String])] = [
        ("Novo-Nordisk", ["Novo"]), ("Nordea", ["Nordea"]), ("DSV", ["DSV"]), ("Danske-Bank", ["Danske Bank"]), ("Genmab", ["Genmab"]),
        ("Vestas-Wind-Systems", ["Vestas"]), ("Orsted", ["Ørsted"]), ("A.P.-Moller-Maersk", ["Mærsk", "Maersk", "A.P. Møller"]), ("Sampo", ["Sampo"]),
        ("Novonesis", ["Novonesis", "Novozymes"]), ("Coloplast", ["Coloplast"]), ("Carlsberg", ["Carlsberg"]), ("Tryg", ["Tryg"]), ("Demant", ["Demant"]),
        ("Pandora", ["Pandora"]), ("Jyske-Bank", ["Jyske Bank"]), ("AL-Sydbank", ["Sydbank"]), ("ALK-Abello", ["ALK"]), ("ISS", ["ISS"]), ("NKT", ["NKT"]),
        ("Lundbeck", ["Lundbeck"]), ("Kobenhavns-Lufthavne", ["Københavns Lufthavne"]), ("Ringkjobing-Landbobank", ["Ringkjøbing Landbobank"]),
        ("FLSmidth-and-Co.", ["FLSmidth"]), ("Alm.-Brand", ["Alm. Brand"]), ("Torm", ["Torm"]), ("Rockwool", ["Rockwool"]), ("Royal-Unibrew", ["Royal Unibrew"]),
        ("Schouw-and-Co", ["Schouw"]), ("Ambu", ["Ambu"]), ("Bavarian-Nordic", ["Bavarian Nordic"]), ("GN-Store-Nord", ["GN"]), ("Zealand-Pharma", ["Zealand Pharma"]),
        ("Netcompany-Group", ["Netcompany"]), ("Per-Aarsleff-Holding", ["Aarsleff"]), ("ChemoMetec", ["ChemoMetec"]), ("BioMar-Group", ["BioMar"]), ("UIE", ["UIE"]),
        ("Embla-Medical", ["Embla Medical"]), ("Jeudan", ["Jeudan"]), ("DS-Norden", ["D/S Norden"]), ("DFDS", ["DFDS"]), ("SJF-Bank", ["SJF Bank"]),
        ("NTG-Nordic-Transport-Group", ["NTG"]), ("Boozt", ["Boozt"]), ("Scandinavian-Tobacco-Group", ["Scandinavian Tobacco"]), ("SP-Group", ["SP Group"]),
        ("Gubra", ["Gubra"]), ("Lan-og-Spar-Bank", ["Lån & Spar", "Lån og Spar"]), ("InstallatorGruppen", ["InstallatørGruppen"]), ("Skjern-Bank", ["Skjern Bank"]),
        ("Tivoli", ["Tivoli"]), ("Danske-Andelskassers-Bank", ["Andelskassers Bank"]), ("Djurslands-Bank", ["Djurslands Bank"]), ("Matas", ["Matas"]),
        ("Foroya-Banki", ["Føroya Banki"]), ("Better-Collective", ["Better Collective"]), ("Gronlandsbanken", ["Grønlandsbanken"]),
        ("Parken-Sport-and-Entertainment", ["Parken Sport"]), ("Brodrene-AandO-Johansen", ["AO Johansen", "A&O Johansen"]), ("cBrain", ["cBrain"]),
        ("MT-Hojgaard-Holding", ["MT Højgaard"]), ("Trifork-Group", ["Trifork"]), ("Kreditbanken", ["Kreditbanken"]), ("H+H-International", ["H+H"]),
        ("Bang-and-Olufsen", ["Bang & Olufsen", "B&O"]), ("Fynske-Bank", ["Fynske Bank"]), ("NNIT", ["NNIT"]), ("North-Media", ["North Media"]),
        ("Lollands-Bank", ["Lollands Bank"]), ("Flugger-Group", ["Flügger"]), ("Prime-Office", ["Prime Office"]), ("RTX", ["RTX"]), ("FirstFarms", ["FirstFarms"]),
        ("Mons-Bank", ["Møns Bank"]), ("TCM-Group", ["TCM Group"]), ("Harboes-Bryggeri", ["Harboe"]), ("Gyldendalske-Boghandel", ["Gyldendal"]),
        ("Luxor", ["Investeringsselskabet Luxor"]), ("HusCompagniet", ["HusCompagniet"]), ("BioPorto", ["BioPorto"]), ("Gabriel-Holding", ["Gabriel Holding"]),
        ("Copenhagen-Capital", ["Copenhagen Capital"]), ("GreenMobility", ["GreenMobility"]), ("Trophy-Games-Development", ["Trophy Games"]),
        ("Donkey-Republic", ["Donkey Republic"]), ("EgnsINVEST-Ejendomme-Tyskland", ["EgnsINVEST"]), ("Hvidbjerg-Bank", ["Hvidbjerg Bank"]),
        ("Papirfabrikken-Invest", ["Papirfabrikken"]), ("German-High-Street-Properties", ["German High Street"]), ("Swiss-Properties-Invest", ["Swiss Properties"]),
        ("Cemat", ["Cemat"]), ("Scandinavian-Investment-Group", ["Scandinavian Investment Group"]), ("Dataproces-Group", ["Dataproces"]),
        ("Agat-Ejendomme", ["Agat Ejendomme"]), ("Glunz-and-Jensen-Holding", ["Glunz & Jensen"]), ("Roblon", ["Roblon"]), ("Brodrene-Klee", ["Brødrene Klee", "Brdr. Klee"]),
        ("Newcap-Holding", ["Newcap"]), ("BactiQuant", ["BactiQuant"]), ("WindowMaster-International", ["WindowMaster"]), ("Konsolidator", ["Konsolidator"]),
        ("Erria", ["Erria"]), ("Pharma-Equity-Group", ["Pharma Equity"]), ("Dantax", ["Dantax"]), ("Scandinavian-Medical-Solutions", ["Scandinavian Medical Solutions"]),
        ("Ennogie-Solar-Group", ["Ennogie"]), ("Q-Interline", ["Q-Interline"]), ("Agillic", ["Agillic"]), ("Nexcom", ["Nexcom"]), ("Virogates", ["Virogates"]),
        ("Ostasiatiske-Kompagni", ["Østasiatisk Kompagni"]), ("FastPassCorp", ["FastPassCorp"]), ("Danish-Aerospace-and-Defence-Company", ["Danish Aerospace"]),
        ("Alefarm-Brewing", ["Alefarm"]), ("Rovsing", ["Rovsing"]), ("Unlimit-Group", ["Unlimit"]), ("Stenocare", ["Stenocare"]), ("Wirtek", ["Wirtek"]),
        ("Mdundo.com", ["Mdundo"]), ("Bar-Djus", ["Bar Djus"]), ("Movinn", ["Movinn"]), ("Monsenso", ["Monsenso"]), ("FOM-Technologies", ["FOM Technologies"]),
        ("Atlantic-Petroleum", ["Atlantic Petroleum"]),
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
