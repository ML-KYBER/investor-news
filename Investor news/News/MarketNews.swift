import SwiftUI
import Synchronization

nonisolated struct Headline: Identifiable, Codable {
    let source: String
    let title: String
    let url: URL
    let date: Date
    let imageURL: URL?
    let topic: NewsTopic
    var paywalled: Bool?
    var frontPage: Int?
    var story: Int?
    var score = 0.0
    var outlets: [String] = []
    var isStock = false
    var companies: [String] = []

    var id: URL { url }

    private enum CodingKeys: String, CodingKey {
        case source, title, url, date, imageURL, topic, paywalled
    }

    var key: String {
        title.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

nonisolated enum NewsAccess {
    case free, paid, mixed
}

nonisolated struct NewsFeed {
    let url: URL
    let topic: NewsTopic
}

nonisolated struct NewsSource: Identifiable {
    let name: String
    let feed: URL?
    let logo: String
    let color: Color
    let topic: NewsTopic
    var country = NewsCountry.denmark
    var language: String?
    var isTrade = false
    var sections: [NewsFeed] = []
    var frontPage: URL?
    var isDefault = true
    var access = NewsAccess.free

    var id: String { name }

    func isPaywalled(_ item: [String: String], link: URL) -> Bool {
        switch access {
        case .free:
            return false
        case .paid:
            return true
        case .mixed:
            if let access = item["acc:access"]?.trimmingCharacters(in: .whitespacesAndNewlines), !access.isEmpty {
                return access.caseInsensitiveCompare("Open") != .orderedSame
            }
            if let access = item["news:access"]?.trimmingCharacters(in: .whitespacesAndNewlines), !access.isEmpty {
                return true
            }
            if item["category"]?.contains("H_PLUS") == true || item["category"]?.split(separator: "\n").contains("Premium") == true {
                return true
            }
            if item["ekstra"]?.trimmingCharacters(in: .whitespacesAndNewlines) == "true" || item["content:encoded"]?.contains("pluss_loginform") == true {
                return true
            }
            if link.host()?.hasSuffix("ugebrev.dk") == true {
                return !link.path.hasPrefix("/flashnews/")
            }
            return link.path.contains("/pro/") || link.path.contains("/plus/")
        }
    }

    var feeds: [NewsFeed] {
        (feed.map { [NewsFeed(url: $0, topic: topic)] } ?? []) + sections
    }

    static let hiddenKey = "hiddenNewsSources"
    static let freeOnlyKey = "newsFreeOnly"
    static let stocksOnlyKey = "newsStocksOnly"

    static let hca = NewsSource(name: "HCA", feed: nil, logo: "NewsLogoHCA", color: .accentColor, topic: .economy)

    static let all: [NewsSource] = [
        hca,
        NewsSource(name: "Børsen", feed: URL(string: "https://borsen.dk/rss/investor"), logo: "NewsLogoBorsen", color: Color(red: 1, green: 0.314, blue: 0.451), topic: .economy, frontPage: URL(string: "https://borsen.dk/rss"), access: .paid),
        NewsSource(name: "Finans", feed: URL(string: "https://feeds.finans.dk/seneste"), logo: "NewsLogoFinans", color: Color(red: 0.937, green: 0.91, blue: 0.863), topic: .business, frontPage: URL(string: "https://feeds.finans.dk/topnyheder"), access: .mixed),
        NewsSource(name: "DR Penge", feed: URL(string: "https://www.dr.dk/nyheder/service/feeds/penge"), logo: "NewsLogoDR", color: .black, topic: .economy),
        NewsSource(name: "Euroinvestor", feed: URL(string: "https://www.euroinvestor.dk/news-sitemap.xml"), logo: "NewsLogoEuroinvestor", color: Color(red: 1, green: 0.863, blue: 0.592), topic: .economy, access: .mixed),
        NewsSource(name: "ProInvestor", feed: URL(string: "https://proinvestor.com/sitemap/news.xml"), logo: "NewsLogoProInvestor", color: Color(white: 0.95), topic: .economy),
        NewsSource(name: "NPinvestor", feed: URL(string: "https://npinvestor.dk/feed/"), logo: "NewsLogoNPinvestor", color: Color(red: 15 / 255, green: 38 / 255, blue: 67 / 255), topic: .economy),
        NewsSource(name: "Økonomisk Ugebrev", feed: URL(string: "https://ugebrev.dk/feed/"), logo: "NewsLogoUgebrev", color: Color(red: 195 / 255, green: 10 / 255, blue: 31 / 255), topic: .economy, access: .mixed),
        NewsSource(name: "Berlingske", feed: URL(string: "https://www.berlingske.dk/content/rss"), logo: "NewsLogoBerlingske", color: Color(red: 0.059, green: 0.165, blue: 0.278), topic: .denmark, access: .paid),
        NewsSource(name: "Jyllands-Posten", feed: URL(string: "https://feeds.jp.dk/jp/seneste"), logo: "NewsLogoJP", color: Color(red: 0.133, green: 0.149, blue: 0.169), topic: .denmark, frontPage: URL(string: "https://feeds.jp.dk/jp/topnyheder"), access: .mixed),
        NewsSource(name: "BT", feed: URL(string: "https://www.bt.dk/bt/seneste/rss"), logo: "NewsLogoBT", color: Color(red: 0.941, green: 0.196, blue: 0.157), topic: .denmark),
        NewsSource(name: "DR Nyheder", feed: URL(string: "https://www.dr.dk/nyheder/service/feeds/indland"), logo: "NewsLogoDR", color: .black, topic: .denmark, sections: [section("https://www.dr.dk/nyheder/service/feeds/udland", .world), section("https://www.dr.dk/nyheder/service/feeds/politik", .politics)]),
        NewsSource(name: "Politiken", feed: URL(string: "https://politiken.dk/rss/senestenyt.rss"), logo: "NewsLogoPolitiken", color: Color(white: 0.95), topic: .denmark, sections: [section("https://politiken.dk/rss/oekonomi.rss", .economy)], access: .paid),
        NewsSource(name: "TV 2", feed: URL(string: "https://feeds.services.tv2.dk/api/feeds/nyheder/rss"), logo: "NewsLogoTV2", color: Color(red: 1, green: 0, blue: 0), topic: .denmark, sections: [section("https://feeds.services.tv2.dk/api/feeds/business/rss", .business)]),
        NewsSource(name: "Ekstra Bladet", feed: URL(string: "https://ekstrabladet.dk/rssfeed/all/"), logo: "NewsLogoEkstraBladet", color: Color(red: 1, green: 0, blue: 0), topic: .denmark, access: .mixed),
        NewsSource(name: "Information", feed: URL(string: "https://www.information.dk/feed"), logo: "NewsLogoInformation", color: Color(white: 0.95), topic: .denmark, access: .paid),
        NewsSource(name: "The Copenhagen Post", feed: URL(string: "https://cphpost.dk/feed/"), logo: "NewsLogoCPHPost", color: Color(white: 0.95), topic: .denmark, access: .mixed),
        NewsSource(name: "The Local Denmark", feed: URL(string: "https://feeds.thelocal.com/rss/dk"), logo: "NewsLogoTheLocalDK", color: Color(white: 0.95), topic: .denmark, access: .paid),
        NewsSource(name: "ShippingWatch", feed: URL(string: "https://shippingwatch.dk/rss/seneste.rss"), logo: "NewsLogoShippingWatch", color: Color(white: 0.95), topic: .shipping, isTrade: true, access: .paid),
        NewsSource(name: "FinansWatch", feed: URL(string: "https://finanswatch.dk/rss/seneste.rss"), logo: "NewsLogoFinansWatch", color: Color(white: 0.95), topic: .banking, isTrade: true, access: .paid),
        NewsSource(name: "EnergiWatch", feed: URL(string: "https://energiwatch.dk/rss/seneste.rss"), logo: "NewsLogoEnergiWatch", color: Color(white: 0.95), topic: .energy, isTrade: true, access: .paid),
        NewsSource(name: "MedWatch", feed: URL(string: "https://medwatch.dk/rss/seneste.rss"), logo: "NewsLogoMedWatch", color: Color(white: 0.95), topic: .health, isTrade: true, access: .paid),
        NewsSource(name: "EjendomsWatch", feed: URL(string: "https://ejendomswatch.dk/rss/seneste.rss"), logo: "NewsLogoEjendomsWatch", color: Color(white: 0.95), topic: .realEstate, isTrade: true, access: .paid),
        NewsSource(name: "ITWatch", feed: URL(string: "https://itwatch.dk/rss/seneste.rss"), logo: "NewsLogoITWatch", color: Color(white: 0.95), topic: .tech, isTrade: true, access: .paid),
        NewsSource(name: "AMWatch", feed: URL(string: "https://amwatch.dk/rss/seneste.rss"), logo: "NewsLogoAMWatch", color: Color(white: 0.95), topic: .banking, isTrade: true, access: .paid),
        NewsSource(name: "KapitalWatch", feed: URL(string: "https://kapwatch.dk/rss/seneste.rss"), logo: "NewsLogoKapitalWatch", color: Color(white: 0.95), topic: .business, isTrade: true, access: .paid),
        NewsSource(name: "DetailWatch", feed: URL(string: "https://detailwatch.dk/rss/seneste.rss"), logo: "NewsLogoDetailWatch", color: Color(white: 0.95), topic: .business, isTrade: true, access: .paid),
        NewsSource(name: "FødevareWatch", feed: URL(string: "https://fodevarewatch.dk/rss/seneste.rss"), logo: "NewsLogoFodevareWatch", color: Color(white: 0.95), topic: .business, isTrade: true, access: .paid),
        NewsSource(name: "AgriWatch", feed: URL(string: "https://agriwatch.dk/rss/seneste.rss"), logo: "NewsLogoAgriWatch", color: Color(white: 0.95), topic: .business, isTrade: true, access: .paid),
        NewsSource(name: "MobilityWatch", feed: URL(string: "https://mobilitywatch.dk/rss/seneste.rss"), logo: "NewsLogoMobilityWatch", color: Color(white: 0.95), topic: .business, isTrade: true, access: .paid),
        NewsSource(name: "MediaWatch", feed: URL(string: "https://mediawatch.dk/rss/seneste.rss"), logo: "NewsLogoMediaWatch", color: Color(white: 0.95), topic: .business, isTrade: true, access: .paid),
        NewsSource(name: "AdvokatWatch", feed: URL(string: "https://advokatwatch.dk/rss/seneste.rss"), logo: "NewsLogoAdvokatWatch", color: Color(white: 0.95), topic: .business, isTrade: true, access: .paid),
        NewsSource(name: "PolicyWatch", feed: URL(string: "https://policywatch.dk/rss/seneste.rss"), logo: "NewsLogoPolicyWatch", color: Color(white: 0.95), topic: .politics, isTrade: true, access: .paid),
        NewsSource(name: "Altinget", feed: URL(string: "https://www.altinget.dk/rss"), logo: "NewsLogoAltinget", color: Color(red: 44 / 255, green: 44 / 255, blue: 164 / 255), topic: .politics, isTrade: true, access: .paid),
        NewsSource(name: "Kforum", feed: URL(string: "https://rss-feed-api.aws.jyllands-posten.dk/kforum.dk/latest"), logo: "NewsLogoKForum", color: Color(white: 0.95), topic: .business, isTrade: true, access: .paid),
        NewsSource(name: "Computerworld", feed: URL(string: "https://www.computerworld.dk/rss/all"), logo: "NewsLogoComputerworld", color: Color(red: 1 / 255, green: 47 / 255, blue: 71 / 255), topic: .tech, isTrade: true),
        NewsSource(name: "Maritime Danmark", feed: URL(string: "https://www.maritimedanmark.dk/feeds/articles"), logo: "NewsLogoMaritimeDanmark", color: Color(white: 0.95), topic: .shipping, isTrade: true),
        NewsSource(name: "Landbrugsavisen", feed: URL(string: "https://landbrugsavisen.dk/rss/articles/all"), logo: "NewsLogoLandbrugsavisen", color: Color(white: 0.95), topic: .business, isTrade: true, access: .paid),
        NewsSource(name: "CNBC", feed: URL(string: "https://www.cnbc.com/id/10000664/device/rss/rss.html"), logo: "NewsLogoCNBC", color: Color(red: 0, green: 0.333, blue: 0.58), topic: .economy, country: .us, access: .mixed),
        NewsSource(name: "BBC", feed: URL(string: "https://feeds.bbci.co.uk/news/business/rss.xml"), logo: "NewsLogoBBC", color: .black, topic: .business, country: .uk, frontPage: URL(string: "https://feeds.bbci.co.uk/news/business/rss.xml")),
        NewsSource(name: "Sky News", feed: URL(string: "https://feeds.skynews.com/feeds/rss/business.xml"), logo: "NewsLogoSkyNews", color: Color(white: 0.95), topic: .business, country: .uk),
        NewsSource(name: "Tagesschau", feed: URL(string: "https://www.tagesschau.de/wirtschaft/index~rss2.xml"), logo: "NewsLogoTagesschau", color: Color(red: 0 / 255, green: 90 / 255, blue: 180 / 255), topic: .economy, country: .germany, language: "de", frontPage: URL(string: "https://www.tagesschau.de/wirtschaft/index~rss2.xml")),
        NewsSource(name: "DW", feed: URL(string: "https://rss.dw.com/rdf/rss-en-bus"), logo: "NewsLogoDW", color: Color(red: 5 / 255, green: 178 / 255, blue: 252 / 255), topic: .economy, country: .germany),
        NewsSource(name: "Le Monde", feed: URL(string: "https://www.lemonde.fr/economie/rss_full.xml"), logo: "NewsLogoLeMonde", color: .black, topic: .economy, country: .france, language: "fr", access: .paid),
        NewsSource(name: "Le Figaro", feed: URL(string: "https://www.lefigaro.fr/rss/figaro_economie.xml"), logo: "NewsLogoLeFigaro", color: Color(white: 0.95), topic: .economy, country: .france, language: "fr", frontPage: URL(string: "https://www.lefigaro.fr/rss/figaro_economie.xml"), access: .paid),
        NewsSource(name: "ANSA", feed: URL(string: "https://www.ansa.it/sito/notizie/economia/economia_rss.xml"), logo: "NewsLogoANSA", color: Color(white: 0.95), topic: .economy, country: .italy, language: "it"),
        NewsSource(name: "ANSA English", feed: URL(string: "https://www.ansa.it/english/english_rss.xml"), logo: "NewsLogoANSA", color: Color(white: 0.95), topic: .world, country: .italy),
        NewsSource(name: "The Local Sweden", feed: URL(string: "https://feeds.thelocal.com/rss/se"), logo: "NewsLogoTheLocalSE", color: Color(white: 0.95), topic: .world, country: .sweden, access: .paid),
        NewsSource(name: "The Local Norway", feed: URL(string: "https://feeds.thelocal.com/rss/no"), logo: "NewsLogoTheLocalNO", color: Color(white: 0.95), topic: .world, country: .norway, access: .paid),
    ]

    private static func section(_ string: String, _ topic: NewsTopic) -> NewsFeed {
        NewsFeed(url: URL(string: string)!, topic: topic)
    }

    static let ranks = Dictionary(all.enumerated().map { ($1.name, $0) }, uniquingKeysWith: { first, _ in first })
    private static let byName = Dictionary(all.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })

    static func named(_ name: String) -> NewsSource? {
        byName[name]
    }

    static func hidden(in stored: String) -> Set<String> {
        let lines = Set(stored.split(separator: "\n").map(String.init))
        return Set(all.filter { $0.isDefault ? lines.contains($0.name) : !lines.contains("+" + $0.name) }.map(\.name))
    }

    static func storing(hidden: Set<String>) -> String {
        all.compactMap { source -> String? in
            if source.isDefault {
                return hidden.contains(source.name) ? source.name : nil
            }
            return hidden.contains(source.name) ? nil : "+" + source.name
        }
        .sorted()
        .joined(separator: "\n")
    }
}

nonisolated enum NewsCountry: String, CaseIterable, Identifiable {
    case denmark, us, uk, germany, france, italy, spain, netherlands, sweden, norway, china

    static let storageKey = "newsCountry"

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .denmark: "Denmark"
        case .us: "USA"
        case .uk: "UK"
        case .germany: "Germany"
        case .france: "France"
        case .italy: "Italy"
        case .spain: "Spain"
        case .netherlands: "Netherlands"
        case .sweden: "Sweden"
        case .norway: "Norway"
        case .china: "China"
        }
    }
}

nonisolated enum NewsTopic: String, CaseIterable, Identifiable, Codable {
    case economy, business, announcements, banking, shipping, energy, health, realEstate, tech, crypto, politics, denmark, world, culture

    static let hiddenKey = "hiddenNewsTopics"

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .economy: "Economy"
        case .business: "Business"
        case .announcements: "Company announcements"
        case .banking: "Banking and finance"
        case .shipping: "Shipping"
        case .energy: "Energy"
        case .health: "Pharma and biotech"
        case .realEstate: "Real estate"
        case .tech: "Tech"
        case .crypto: "Crypto"
        case .politics: "Politics"
        case .denmark: "Denmark"
        case .world: "World"
        case .culture: "Sport and culture"
        }
    }

    var symbol: String {
        switch self {
        case .economy: "chart.line.uptrend.xyaxis"
        case .business: "building.2"
        case .announcements: "megaphone"
        case .banking: "banknote"
        case .shipping: "ferry"
        case .energy: "bolt"
        case .health: "cross.vial"
        case .realEstate: "house"
        case .tech: "cpu"
        case .crypto: "bitcoinsign.circle"
        case .politics: "building.columns"
        case .denmark: "flag"
        case .world: "globe.europe.africa"
        case .culture: "theatermasks"
        }
    }

    private var keywords: Set<String> {
        switch self {
        case .economy: ["økonomi", "okonomi", "investor", "aktier", "finans", "penge", "markets", "markeder", "råvarer", "raavarer", "valuta", "privatøkonomi", "economy", "economics", "finanzen", "boerse", "börse", "konjunktur", "economie", "bourse", "marches", "economia", "finanza", "mercati", "mercados", "ekonomi", "borsen", "makro", "borsogfinans"]
        case .business: ["erhverv", "business", "virksomheder", "ledelse", "karriere", "companies", "unternehmen", "entreprises", "aziende", "empresas", "bedrijven", "naringsliv", "naeringsliv"]
        case .announcements: ["fondsboersmeddelelser", "fondsbørsmeddelelser", "selskabsmeddelelser"]
        case .banking: ["bank", "banker", "banking", "pension", "forsikring", "realkredit", "finanssektor", "kapitalforvaltning", "banken", "banques", "banche", "banca", "banken-versicherungen"]
        case .shipping: ["shipping", "søfart", "soefart", "rederier", "havne", "logistik", "transport", "maritime"]
        case .energy: ["energi", "energy", "klima", "olie", "gas", "vind", "climate", "oil", "forsyning", "energie", "energia"]
        case .health: ["medicinal", "pharma", "biotek", "biotech", "sundhed", "health", "lifescience", "life-science", "medico"]
        case .realEstate: ["ejendomme", "ejendom", "bolig", "boliger", "byggeri", "property", "real-estate", "immobilien", "immobilier", "immobili", "vivienda", "inmobiliario", "bostad", "eiendom"]
        case .tech: ["tech", "teknologi", "technology", "it", "ai", "digital", "software", "technik", "numerique", "tecnologia", "teknik"]
        case .crypto: ["krypto", "crypto", "bitcoin", "cryptocurrency"]
        case .politics: ["politik", "politics", "christiansborg", "valg", "politique", "politica", "politiek", "politikk"]
        case .denmark: ["indland", "danmark", "samfund", "krimi"]
        case .world: ["internationalt", "international", "udland", "world", "ausland", "esteri", "internacional", "buitenland", "utrikes", "utenriks"]
        case .culture: ["sport", "fodbold", "håndbold", "kultur", "litteratur", "underholdning", "danske kendte", "danske-kendte", "musik", "film", "livsstil"]
        }
    }

    static func of(categories: String?, url: URL, fallback: NewsTopic) -> NewsTopic {
        let words = Set((categories ?? "").split(separator: "\n").map { $0.lowercased() } + url.pathComponents.dropLast().map { $0.lowercased() })
        let order: [NewsTopic] = [.announcements, .crypto, .shipping, .energy, .health, .banking, .realEstate, .tech, .economy, .business, .culture, .politics, .world, .denmark]
        return order.first { !$0.keywords.isDisjoint(with: words) } ?? fallback
    }

    static func hidden(in stored: String) -> Set<NewsTopic> {
        Set(stored.split(separator: "\n").compactMap { NewsTopic(rawValue: String($0)) })
    }
}

nonisolated enum MarketNews {
    @concurrent static func latest(country: NewsCountry = .denmark) async -> (headlines: [Headline], stamp: Date) {
        let sources = enabledSources(for: country)
        let names = Set(sources.map(\.name))
        var merged: [Headline] = []
        var fronts: [[Headline]] = []
        var isUnchanged = true
        await withTaskGroup(of: (Bool, (items: [Headline], isCached: Bool)).self) { group in
            for source in sources {
                for feed in source.feeds {
                    group.addTask { (feed.url == source.frontPage, await headlines(from: feed.url, source: source, topic: feed.topic)) }
                }
                if let front = source.frontPage, !source.feeds.contains(where: { $0.url == front }) {
                    group.addTask { (true, await headlines(from: front, source: source, topic: source.topic)) }
                }
            }
            for await (isFront, result) in group {
                merged += result.items
                isUnchanged = isUnchanged && result.isCached
                if isFront {
                    fronts.append(result.items)
                }
            }
        }
        if isUnchanged, let previous = last.withLock({ $0[country] }), previous.sources == names {
            return (previous.headlines, previous.stamp)
        }
        var seen = Set<String>()
        merged = merged.filter { seen.insert($0.url.absoluteString).inserted && seen.insert($0.source + "\n" + $0.key).inserted }
        var positions: [String: Int] = [:]
        for list in fronts {
            for (position, headline) in list.enumerated() {
                let key = headline.source + "\n" + headline.key
                positions[key] = min(positions[key] ?? position, position)
            }
        }
        for index in merged.indices {
            merged[index].frontPage = positions[merged[index].source + "\n" + merged[index].key]
        }
        let result = analyzed(withArchive(merged, country: country, sources: names))
        let stamp = Date.now
        last.withLock { $0[country] = (names, result, stamp) }
        return (result, stamp)
    }

    @concurrent static func archived(country: NewsCountry) async -> [Headline] {
        let names = Set(enabledSources(for: country).map(\.name))
        let cutoff = Date.now.addingTimeInterval(-days * 86_400)
        let stored = (try? Data(contentsOf: archiveFile(country))).flatMap { try? JSONDecoder().decode([Headline].self, from: $0) } ?? []
        return analyzed(stored.filter { $0.date > cutoff && names.contains($0.source) })
    }

    private static let last = Mutex<[NewsCountry: (sources: Set<String>, headlines: [Headline], stamp: Date)]>([:])

    private static func enabledSources(for country: NewsCountry) -> [NewsSource] {
        let hidden = NewsSource.hidden(in: UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? "")
        return NewsSource.all.filter { $0.country == country && !hidden.contains($0.name) }
    }

    private static func archiveFile(_ country: NewsCountry) -> URL {
        URL.cachesDirectory.appending(path: "news-\(country.rawValue).json")
    }

    private static func analyzed(_ headlines: [Headline]) -> [Headline] {
        var merged = Stories.group(headlines)
        let analyses = merged.map { StockNews.analyze(title: $0.title, topic: $0.topic) }
        let stockStories = Set(merged.indices.compactMap { analyses[$0].isStock ? merged[$0].story : nil })
        for index in merged.indices {
            merged[index].isStock = analyses[index].isStock || merged[index].story.map(stockStories.contains) == true
            merged[index].companies = analyses[index].companies
        }
        let rank = NewsSource.ranks
        return merged.sorted { ($0.date, rank[$1.source] ?? 0) > ($1.date, rank[$0.source] ?? 0) }
    }

    private static let days = 7.0

    private static func withArchive(_ fresh: [Headline], country: NewsCountry, sources: Set<String>) -> [Headline] {
        let file = archiveFile(country)
        let cutoff = Date.now.addingTimeInterval(-days * 86_400)
        let stored = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Headline].self, from: $0) } ?? []
        var seen = Set(fresh.flatMap { [$0.url.absoluteString, $0.source + "\n" + $0.key] })
        let kept = stored.filter {
            $0.date > cutoff && sources.contains($0.source)
                && seen.insert($0.url.absoluteString).inserted && seen.insert($0.source + "\n" + $0.key).inserted
        }
        let all = fresh + kept
        if let data = try? JSONEncoder().encode(all) {
            try? data.write(to: file, options: .atomic)
        }
        return all
    }

    private struct Parsed {
        let fingerprint: Int
        let headlines: [Headline]
    }

    private static let parsed = Mutex<[URL: Parsed]>([:])

    private static func headlines(from url: URL, source: NewsSource, topic: NewsTopic) async -> (items: [Headline], isCached: Bool) {
        guard let data = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 10)).0 else { return ([], false) }
        let cutoff = Date.now.addingTimeInterval(-days * 86_400)
        var hasher = Hasher()
        data.withUnsafeBytes { hasher.combine(bytes: $0) }
        let fingerprint = hasher.finalize()
        if let cached = parsed.withLock({ $0[url] }), cached.fingerprint == fingerprint {
            return (cached.headlines.filter { $0.date > cutoff }, true)
        }
        let headlines = parse(data, source: source, topic: topic, cutoff: cutoff)
        parsed.withLock { $0[url] = Parsed(fingerprint: fingerprint, headlines: headlines) }
        return (headlines, false)
    }

    private static func parse(_ data: Data, source: NewsSource, topic: NewsTopic, cutoff: Date) -> [Headline] {
        items(in: data).compactMap { item in
            guard let title = (item["title"] ?? item["news:title"]).map({ $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }), !title.isEmpty,
                  let link = (item["link"] ?? item["loc"]).flatMap({ URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
                  let date = (item["pubDate"] ?? item["news:publication_date"] ?? item["dc:date"]).flatMap(date(from:)),
                  date > cutoff
            else {
                return nil
            }
            return Headline(
                source: source.name,
                title: title,
                url: link,
                date: date,
                imageURL: (item["image"] ?? item["image:loc"]).flatMap { URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines).replacing("{representation}", with: "fs_p1334")) },
                topic: NewsTopic.of(categories: item["category"], url: link, fallback: topic),
                paywalled: source.isPaywalled(item, link: link)
            )
        }
    }

    private static func items(in data: Data) -> [[String: String]] {
        let reader = RSSReader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        if parser.parse() {
            return reader.items
        }
        let cleaned = String(decoding: data, as: UTF8.self).replacing(#/<(description|content:encoded)>.*?</(description|content:encoded)>/#.dotMatchesNewlines(), with: "")
        let retry = RSSReader()
        let second = XMLParser(data: Data(cleaned.utf8))
        second.delegate = retry
        second.parse()
        return retry.items.count > reader.items.count ? retry.items : reader.items
    }

    private static func date(from string: String) -> Date? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        for formatter in dateFormatters {
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }
        return nil
    }

    private static let dateFormatters = ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz", "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX", "yyyy-MM-dd'T'HH:mm:ssXXXXX"].map { format in
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }
}

private nonisolated final class RSSReader: NSObject, XMLParserDelegate {
    private(set) var items: [[String: String]] = []
    private var item: [String: String]?
    private var itemElement: String?
    private var text = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if item == nil, elementName == "item" || elementName == "url" {
            item = [:]
            itemElement = elementName
        } else if ["media:thumbnail", "media:content", "enclosure"].contains(elementName),
                  item != nil,
                  let url = attributeDict["url"],
                  attributeDict["type"].map({ $0.hasPrefix("image") }) ?? true {
            let width = Int(attributeDict["width"] ?? "") ?? 0
            if item?["image"] == nil || width > Int(item?["imageWidth"] ?? "") ?? 0 {
                item?["image"] = url
                item?["imageWidth"] = String(width)
            }
        }
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        text += String(decoding: CDATABlock, as: UTF8.self)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == itemElement, let item {
            items.append(item)
            self.item = nil
            itemElement = nil
        } else if elementName == "category", item != nil {
            item?["category", default: ""] += text.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
        } else if item != nil, item?[elementName] == nil {
            item?[elementName] = text
        }
    }
}
