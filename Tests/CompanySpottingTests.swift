import Testing
@testable import InvestorNews

struct CompanySpottingTests {
    @Test("Companies are found in the ways a headline writes them", arguments: [
        ("Hvem ejer Novo Nordisk?", "Novo-Nordisk"),
        ("Novos generalforsamling begynder klokken 14", "Novo-Nordisk"),
        ("Mærsk-aktien fra 1990 til i dag", "A.P.-Moller-Maersk"),
        ("A.P. Møller holder kapitalmarkedsdag", "A.P.-Moller-Maersk"),
        ("Ørsteds historie i billeder", "Orsted"),
        ("DSV holder generalforsamling", "DSV"),
        ("Bang & Olufsen fylder 101 år", "Bang-and-Olufsen"),
        ("B&O fylder 101 år", "Bang-and-Olufsen"),
        ("H+H holder generalforsamling", "H+H-International"),
        ("D/S Norden holder generalforsamling", "DS-Norden"),
        ("AO Johansen holder generalforsamling", "Brodrene-AandO-Johansen"),
        ("Alm. Brand holder generalforsamling", "Alm.-Brand"),
        ("cBrain holder generalforsamling", "cBrain"),
    ])
    func finds(title: String, slug: String) {
        #expect(StockNews.analyze(title: title, topic: .business).companies == [slug])
    }

    @Test("Words that look like a company are left alone", arguments: [
        "Føl dig tryg i trafikken",
        "En storm rammer Vestkysten",
        "Norden samler sig om et fælles elnet",
        "Danske banker holder lukket på fredag",
        "Jyske landmænd høster tidligt i år",
        "Alkohol og energidrikke skiller vandene",
        "En ambulance kørte forkert",
        "Metaanalyse af 40 studier",
        "Is og vafler i solen",
    ])
    func ignores(title: String) {
        #expect(StockNews.analyze(title: title, topic: .business).companies.isEmpty)
    }

    @Test func aCompanyCountsOnceAndInTheOrderOfTheHeadline() {
        let analysis = StockNews.analyze(title: "Nordea, Danske Bank og Jyske Bank: se renten hos Danske Bank", topic: .banking)
        #expect(analysis.companies == ["Nordea", "Danske-Bank", "Jyske-Bank"])
    }

    @Test func cultureIsNeverStockNews() {
        let analysis = StockNews.analyze(title: "Carlsberg holder fest i Valby", topic: .culture)
        #expect(analysis.companies.isEmpty)
        #expect(!analysis.isStock)
    }

    @Test("Market words mark a headline as stock news", arguments: [
        "Indekset lukker højere", "Børsen åbner klokken 9", "Selskab opjusterer efter stærkt kvartal", "Shares fall in Copenhagen",
        "Bestyrelsen fastholder sine forventninger", "Wall Street holder lukket",
    ])
    func marketWords(title: String) {
        #expect(StockNews.analyze(title: title, topic: .denmark).isStock)
    }

    @Test("Everyday words are not market words", arguments: [
        "Børn skal børste tænder to gange om dagen", "Kursus i førstehjælp for alle", "She shares a flat with her brother", "Skolen fastholder sine regler",
    ])
    func everydayWords(title: String) {
        #expect(!StockNews.analyze(title: title, topic: .denmark).isStock)
    }

    @Test func aGlobalCompanyIsStockNewsOnlyInABusinessSection() {
        #expect(StockNews.analyze(title: "Sådan bruger du Google Maps på ferien", topic: .business).isStock)
        #expect(!StockNews.analyze(title: "Sådan bruger du Google Maps på ferien", topic: .denmark).isStock)
    }

    @Test("Known limit: a company name that starts an ordinary phrase", arguments: [
        "Pandoras æske er åbnet", "Tryg trafik for alle skolebørn", "Astronauter på vej hjem fra ISS",
    ])
    func knownLimits(title: String) {
        withKnownIssue {
            #expect(StockNews.analyze(title: title, topic: .denmark).companies.isEmpty)
        }
    }
}
