import FoundationModels
import SwiftUI

nonisolated enum Theme: String, CaseIterable, Codable, Sendable {
    case interestRates = "interest rates"
    case inflation
    case energy
    case healthCare = "health care"
    case shipping
    case consumer
    case technology
    case realEstate = "real estate"
    case geopolitics
    case defense
    case danishEconomy = "danish economy"
    case crypto
    case labour = "labour market"

    static let names = allCases.map(\.rawValue)

    var title: LocalizedStringResource {
        switch self {
        case .interestRates: "Interest rates"
        case .inflation: "Inflation"
        case .energy: "Energy"
        case .healthCare: "Health care"
        case .shipping: "Shipping"
        case .consumer: "Consumers"
        case .technology: "Tech"
        case .realEstate: "Real estate"
        case .geopolitics: "Geopolitics"
        case .defense: "Defence"
        case .danishEconomy: "Danish economy"
        case .crypto: "Crypto"
        case .labour: "Labour market"
        }
    }

    var sectors: [String] {
        switch self {
        case .interestRates: ["Financials", "Real Estate"]
        case .inflation: ["Consumer Goods & Services", "Financials"]
        case .energy: ["Energy", "Industrials"]
        case .healthCare: ["Health Care"]
        case .shipping: ["Industrials"]
        case .consumer: ["Consumer Goods & Services"]
        case .technology: ["Technology"]
        case .realEstate: ["Real Estate"]
        case .geopolitics: ["Industrials", "Energy"]
        case .defense: ["Industrials"]
        case .danishEconomy: ["Financials", "Consumer Goods & Services", "Real Estate"]
        case .crypto: []
        case .labour: ["Industrials", "Consumer Goods & Services"]
        }
    }
}

struct ThemeCount: Identifiable {
    let theme: Theme
    let count: Int
    let example: Headline?

    var id: String { theme.rawValue }
}

@Generable
nonisolated struct ThemeTags {
    @Guide(description: "The theme that fits the headline best.", .anyOf(Theme.names + ["none"]))
    var primary: String
    @Guide(description: "A second theme that also fits, or none.", .anyOf(Theme.names + ["none"]))
    var secondary: String
}

@Observable
final class ThemeTagger {
    static let shared = ThemeTagger()
    private static let storageKey = "themeTags"
    private static let perLoad = 24

    private struct Entry: Codable {
        let date: Date
        let themes: [String]
    }

    private(set) var tags: [String: [Theme]] = [:]
    private var entries: [String: Entry] = [:]
    private var isTagging = false

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey), let stored = try? JSONDecoder().decode([String: Entry].self, from: data) {
            let cutoff = Date.now.addingTimeInterval(-2 * 86_400)
            entries = stored.filter { $0.value.date > cutoff }
            tags = entries.mapValues { $0.themes.compactMap(Theme.init(rawValue:)) }
        }
    }

    func themes(in headlines: [Headline], now: Date = .now) -> [ThemeCount] {
        let dayAgo = now.addingTimeInterval(-86_400)
        var counts: [Theme: Int] = [:]
        var examples: [Theme: Headline] = [:]
        var stories = Set<Int>()
        for headline in headlines where headline.date > dayAgo {
            if let story = headline.story, !stories.insert(story).inserted {
                continue
            }
            for theme in tags[headline.url.absoluteString] ?? [] {
                counts[theme, default: 0] += 1
                if let current = examples[theme], current.outlets.count >= headline.outlets.count {
                    continue
                }
                examples[theme] = headline
            }
        }
        return counts.map { ThemeCount(theme: $0.key, count: $0.value, example: examples[$0.key]) }
            .sorted { ($0.count, $1.theme.rawValue) > ($1.count, $0.theme.rawValue) }
    }

    func tag(_ headlines: [Headline], locale: Locale, now: Date = .now) async {
        guard !isTagging, OnDeviceAI.isAvailable(locale: locale) else { return }
        isTagging = true
        defer { isTagging = false }
        let dayAgo = now.addingTimeInterval(-86_400)
        var stories = Set<Int>()
        let candidates = headlines
            .filter { $0.date > dayAgo && $0.topic != .culture && tags[$0.url.absoluteString] == nil }
            .sorted { ($0.outlets.count, $0.score, $0.date) > ($1.outlets.count, $1.score, $1.date) }
            .filter { headline in
                guard let story = headline.story else { return true }
                return stories.insert(story).inserted
            }
            .prefix(Self.perLoad)
        guard !candidates.isEmpty else { return }
        let danish = locale.language.languageCode?.identifier == "da"
        let instructions = danish
            ? "Du tildeler en nyhedsoverskrift fra dansk erhvervspresse et eller to temaer fra listen. Vælg none, hvis intet tema passer."
            : "You assign one or two themes from the list to a headline from the Danish business press. Choose none if no theme fits."
        let session = LanguageModelSession(model: SystemLanguageModel(useCase: .contentTagging), instructions: instructions)
        for headline in candidates {
            guard let response = try? await session.respond(to: headline.title, generating: ThemeTags.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0)) else { continue }
            let themes = [response.content.primary, response.content.secondary].compactMap(Theme.init(rawValue:))
            var unique: [Theme] = []
            for theme in themes where !unique.contains(theme) {
                unique.append(theme)
            }
            tags[headline.url.absoluteString] = unique
            entries[headline.url.absoluteString] = Entry(date: headline.date, themes: unique.map(\.rawValue))
            if Task.isCancelled {
                break
            }
        }
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
