import FoundationModels
import SwiftUI

enum BriefingHarness {
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-briefingDump")
    }

    static func runIfRequested() async {
        guard isRequested else { return }
        try? await Task.sleep(for: .seconds(2))
        let arguments = ProcessInfo.processInfo.arguments
        let original = UserDefaults.standard.string(forKey: RadarProfile.key)
        var locales = [Locale(identifier: "da_DK")]
        if arguments.contains("-english") {
            locales.append(Locale(identifier: "en_GB"))
        }
        let profiles = RadarProfile.allCases.filter { arguments.contains("-only-\($0.rawValue)") || !arguments.contains(where: { $0.hasPrefix("-only-") }) }
        let production = arguments.contains("-production")
        emit(["type": "start", "time": Date.now.ISO8601Format(), "availability": "\(SystemLanguageModel.default.availability)"])
        for locale in locales {
            for profile in profiles {
                UserDefaults.standard.set(profile.rawValue, forKey: RadarProfile.key)
                emit(["type": "check", "stage": "before", "current": RadarProfile.current.rawValue, "clients": MarketDesk.shared.clients.count, "stocks": MarketDesk.shared.stocks.count])
                let started = Date.now
                let probe = Task { @MainActor in
                    var last = RadarProfile.current.rawValue
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .milliseconds(100))
                        let now = RadarProfile.current.rawValue
                        if now != last {
                            emit(["type": "flip", "from": last, "to": now, "after": -started.timeIntervalSinceNow, "raw": UserDefaults.standard.object(forKey: RadarProfile.key).map { "\($0)" } ?? "nil", "argumentDomain": (UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain).keys.sorted())])
                            last = now
                        }
                    }
                }
                await Universe.shared.load(locale: locale, force: true)
                probe.cancel()
                let loadTime = -started.timeIntervalSinceNow
                let universe = Universe.shared
                emit(["type": "check", "stage": "after", "current": RadarProfile.current.rawValue, "clients": MarketDesk.shared.clients.count, "stocks": MarketDesk.shared.stocks.count, "rings": Dictionary(grouping: universe.facts, by: { $0.ring.rawValue }).mapValues(\.count)])
                if arguments.contains("-factsOnly") {
                    continue
                }
                emit(["type": "facts", "locale": locale.identifier, "profile": profile.rawValue, "loadSeconds": loadTime, "facts": universe.facts.map(describe)])
                let plan = BriefingPlanner(universe: universe, locale: locale, now: .now, profile: profile).plan()
                emit(["type": "plan", "locale": locale.identifier, "profile": profile.rawValue, "variant": plan.variant.rawValue, "base": plan.base, "frame": plan.frame, "tone": plan.tone, "statusInstructions": plan.statusInstructions, "overviewInstructions": plan.overviewInstructions, "sections": plan.sections.map { section in
                    [
                        "kind": section.kind.rawValue,
                        "title": section.title,
                        "instructions": plan.instructions(for: section),
                        "prompt": plan.prompt(for: section),
                        "lines": section.lines,
                        "names": section.names,
                        "companies": section.companies.map { company in
                            ["name": company.company.name, "slug": company.slug, "hasNews": company.hasNews, "prompt": plan.statusPrompt(company), "lines": company.facts.map(\.line)] as [String: Any]
                        },
                    ] as [String: Any]
                }])
                if production {
                    let begun = Date.now
                    BriefingStore.shared.start(locale: locale, force: true)
                    try? await Task.sleep(for: .milliseconds(300))
                    while BriefingStore.shared.phase != .idle {
                        try? await Task.sleep(for: .milliseconds(250))
                    }
                    let seconds = -begun.timeIntervalSinceNow
                    if let briefing = BriefingStore.shared.briefing, let data = try? JSONEncoder().encode(briefing), let object = try? JSONSerialization.jsonObject(with: data) {
                        emit(["type": "briefing", "locale": locale.identifier, "profile": profile.rawValue, "seconds": seconds, "note": BriefingStore.shared.note.map { String(localized: $0) } ?? "", "briefing": object])
                    }
                } else {
                    await raw(plan: plan, profile: profile, locale: locale)
                }
            }
        }
        if let original {
            UserDefaults.standard.set(original, forKey: RadarProfile.key)
        } else {
            UserDefaults.standard.removeObject(forKey: RadarProfile.key)
        }
        emit(["type": "done"])
        exit(0)
    }

    private static func raw(plan: BriefingPlan, profile: RadarProfile, locale: Locale) async {
        for section in plan.sections {
            if section.companies.isEmpty {
                let result = await generate(instructions: plan.instructions(for: section), prompt: plan.prompt(for: section), lines: section.lines, names: section.names)
                emit(["type": "summary", "profile": profile.rawValue, "locale": locale.identifier, "section": section.kind.rawValue] + result)
            } else {
                for company in section.companies.filter(\.hasNews).prefix(6) {
                    let result = await generate(instructions: plan.statusInstructions, prompt: plan.statusPrompt(company), lines: company.facts.map(\.line), names: [company.company.name] + company.facts.flatMap(\.names))
                    emit(["type": "status", "profile": profile.rawValue, "locale": locale.identifier, "section": section.kind.rawValue, "company": company.company.name] + result)
                }
            }
        }
    }

    private static func generate(instructions: String, prompt: String, lines: [String], names: [String]) async -> [String: Any] {
        let started = Date.now
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: instructions)
        do {
            let response = try await session.respond(to: prompt, generating: SummaryDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 220))
            let text = OnDeviceAI.clean(response.content.text)
            return ["raw": text, "consistent": BriefingVerifier.isConsistent(text, with: lines), "substantive": BriefingVerifier.isSubstantive(text, lines: lines, names: names), "seconds": -started.timeIntervalSinceNow]
        } catch {
            return ["error": "\(error)", "seconds": -started.timeIntervalSinceNow]
        }
    }

    private static func describe(_ fact: Fact) -> [String: Any] {
        [
            "id": fact.id,
            "kind": fact.ref.kind.rawValue,
            "ring": fact.ring.rawValue,
            "line": fact.line,
            "names": fact.names,
            "companies": fact.companies,
            "source": fact.ref.source,
            "date": fact.ref.date.ISO8601Format(),
            "weight": fact.weight,
            "detail": fact.detail ?? "",
            "value": fact.value ?? "",
        ]
    }

    private static func emit(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), let text = String(data: data, encoding: .utf8) else { return }
        print("HARNESS " + text)
        fflush(stdout)
    }
}

private func + (left: [String: Any], right: [String: Any]) -> [String: Any] {
    left.merging(right) { _, new in new }
}
