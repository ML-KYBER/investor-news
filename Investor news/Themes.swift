import SwiftUI

enum Theme: String, CaseIterable {
    case earnings, rates, inflation, ai, energy, pharma, shipping, trade, property, defence, crypto, deals, jobs

    var title: LocalizedStringResource {
        switch self {
        case .earnings: "Earnings"
        case .rates: "Interest rates"
        case .inflation: "Inflation"
        case .ai: "AI and tech"
        case .energy: "Energy"
        case .pharma: "Pharma"
        case .shipping: "Shipping and freight"
        case .trade: "Tariffs and trade"
        case .property: "Housing and property"
        case .defence: "Defence"
        case .crypto: "Crypto"
        case .deals: "Deals"
        case .jobs: "Jobs and layoffs"
        }
    }

    var symbol: String {
        switch self {
        case .earnings: "doc.text.magnifyingglass"
        case .rates: "percent"
        case .inflation: "cart"
        case .ai: "cpu"
        case .energy: "bolt"
        case .pharma: "cross.vial"
        case .shipping: "ferry"
        case .trade: "globe.europe.africa"
        case .property: "house"
        case .defence: "shield"
        case .crypto: "bitcoinsign.circle"
        case .deals: "arrow.triangle.merge"
        case .jobs: "person.2"
        }
    }

    private var words: Set<String> {
        switch self {
        case .earnings: ["q1", "q2", "q3", "q4", "eps"]
        case .rates: ["ecb", "fed"]
        case .inflation: []
        case .ai: ["ai", "chip", "chips"]
        case .energy: ["gas", "olie", "el", "opec"]
        case .pharma: ["glp", "fda"]
        case .shipping: []
        case .trade: ["told"]
        case .property: []
        case .defence: ["nato"]
        case .crypto: []
        case .deals: ["bud"]
        case .jobs: []
        }
    }

    private var stems: [String] {
        switch self {
        case .earnings: ["regnskab", "kvartalsregnskab", "kvartalsrapport", "delårsrapport", "årsrapport", "halvårsrapport", "earnings", "opjuster", "nedjuster", "overskud", "underskud", "indtjening"]
        case .rates: ["rente", "boligrente", "nationalbank", "centralbank", "obligation", "statsobligation", "realkredit"]
        case .inflation: ["inflation", "forbrugerpris", "prisstigning", "prisindeks", "deflation"]
        case .ai: ["kunstig", "nvidia", "openai", "chatgpt", "datacenter", "halvleder", "software", "techaktie", "techselskab", "techgigant"]
        case .energy: ["oliepris", "gaspris", "elpris", "strømpris", "energi", "vindmølle", "havvind", "solcelle", "atomkraft", "brent"]
        case .pharma: ["medicin", "lægemiddel", "fedme", "vægttab", "wegovy", "ozempic", "semaglutid", "biotek", "pharma", "vaccine"]
        case .shipping: ["fragt", "container", "rederi", "shipping", "skibsfart", "tankskib", "tankrederi"]
        case .trade: ["toldsats", "toldmur", "tarif", "handelskrig", "handelsaftale", "importtold", "frihandel"]
        case .property: ["bolig", "huspris", "ejendom", "byggeri", "lejlighed", "andelsbolig"]
        case .defence: ["forsvar", "militær", "oprustning", "våben", "kampfly", "ammunition"]
        case .crypto: ["krypto", "bitcoin", "ethereum", "stablecoin"]
        case .deals: ["opkøb", "overtagelse", "fusion", "frasalg", "milliardsalg", "milliardopkøb", "købstilbud", "takeover", "acquisition", "merger"]
        case .jobs: ["fyring", "fyrer", "nedskæring", "afskedig", "massefyring", "arbejdsløs", "ledighed", "layoff"]
        }
    }

    func matches(_ tokens: [String]) -> Bool {
        tokens.contains { token in
            words.contains(token) || stems.contains { token.hasPrefix($0) }
        }
    }
}

struct ThemeCount: Identifiable {
    let theme: Theme
    let headlines: [Headline]

    var id: String { theme.rawValue }

    var count: Int { headlines.count }
}

enum Themes {
    private static let topics: Set<NewsTopic> = [.economy, .business, .announcements, .banking, .shipping, .energy, .health, .realEstate, .tech, .crypto]

    static func tokens(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    static func count(_ headlines: [Headline], since start: Date) -> [ThemeCount] {
        var stories = Set<Int>()
        var grouped: [Theme: [Headline]] = [:]
        let candidates = headlines
            .filter { $0.date > start && (topics.contains($0.topic) || $0.isStock) }
            .sorted { ($0.outlets.count, $0.date) > ($1.outlets.count, $1.date) }
        for headline in candidates {
            if let story = headline.story, !stories.insert(story).inserted {
                continue
            }
            let words = tokens(headline.title)
            for theme in Theme.allCases where theme.matches(words) {
                grouped[theme, default: []].append(headline)
            }
        }
        return grouped.map { ThemeCount(theme: $0.key, headlines: $0.value) }
            .sorted { ($0.count, $1.theme.rawValue) > ($1.count, $0.theme.rawValue) }
    }
}

struct ThemeHeadlinesPage: View {
    let title: String
    let headlines: [Headline]
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                (BriefingVariant.current() == .weekend ? Text("\(headlines.count) articles in your Danish news sources since Friday's close.") : Text("\(headlines.count) articles in your Danish news sources in the last 24 hours."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                DividedRows(items: headlines) { headline in
                    MentionRow(headline: headline)
                }
                .panel()
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text(verbatim: title))
    }
}
