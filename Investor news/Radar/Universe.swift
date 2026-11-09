import SwiftUI

final class Universe {
    static let shared = Universe()

    private(set) var facts: [Fact] = []
    private(set) var builtAt: Date?
    private(set) var loadedAt: Date?
    private(set) var loadedKey = ""
    private(set) var calendar: [MarketEvent] = []
    private(set) var signUps: [String: Int] = [:]
    private(set) var isLoading = false
    private(set) var profile = RadarProfile.current
    private(set) var includesClients = RadarProfile.isStaff
    let reports = Feed(fetch: { cursor in try await InderesAPI.reports(after: cursor) })
    let morgenbors = Feed(fetch: { cursor in try await InderesAPI.morgenborsEpisodes(after: cursor) })
    private var index: [String: Fact] = [:]
    private var calendarAt: Date?
    private var signUpsAt: Date?

    func fact(_ id: String) -> Fact? {
        index[id]
    }

    func facts(for slug: String) -> [Fact] {
        facts.filter { $0.companies.contains(slug) }
    }

    func facts(in ring: FactRing) -> [Fact] {
        facts.filter { $0.ring == ring }
    }

    var sources: [String] {
        Array(Set(facts.map(\.ref.source))).sorted()
    }

    var snapshots: [FactSnapshot] {
        facts.map(\.snapshot)
    }

    func load(locale: Locale, profile: RadarProfile? = nil, force: Bool = false) async {
        let profile = profile ?? RadarProfile.current
        let language = locale.language.languageCode?.identifier ?? "da"
        let key = language + "\n" + profile.rawValue + (RadarProfile.isStaff ? "\nhca" : "") + "\n" + Watchlist.shared.companies.compactMap(\.slug).joined(separator: ",")
        if !force, loadedKey == key, let loadedAt, loadedAt.timeIntervalSinceNow > -300 {
            if facts.isEmpty { rebuild(locale: locale, profile: profile) }
            return
        }
        while isLoading {
            try? await Task.sleep(for: .milliseconds(150))
            if Task.isCancelled {
                return
            }
            if !force, loadedKey == key, let loadedAt, loadedAt.timeIntervalSinceNow > -300 {
                return
            }
        }
        isLoading = true
        defer { isLoading = false }
        let desk = MarketDesk.shared
        let news = NewsStore.shared
        let radar = RadarStore.shared
        let watchlist = Watchlist.shared
        let reports = reports
        let morgenbors = morgenbors
        async let deskLoad: Void = { @MainActor in
            if !desk.hasLoaded {
                await desk.load(language: language)
            } else if force {
                await desk.refreshLive(language: language)
            }
        }()
        async let newsLoad: Void = { @MainActor in
            if force {
                await news.refresh(country: .denmark, hiddenSources: UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? "")
            } else {
                await news.refreshIfStale()
            }
        }()
        async let radarLoad: Void = { @MainActor in
            if force {
                await radar.load(watchlist.slugs)
            } else {
                await radar.loadIfStale(watchlist.slugs)
            }
        }()
        async let reportsLoad: Void = { @MainActor in
            if force || !reports.hasLoaded {
                await reports.reload()
            }
        }()
        async let morgenborsLoad: Void = { @MainActor in
            if force || !morgenbors.hasLoaded {
                await morgenbors.reload()
            }
        }()
        async let calendarLoad: Void = loadCalendar(force: force)
        _ = await (deskLoad, newsLoad, radarLoad, reportsLoad, morgenborsLoad, calendarLoad)
        if RadarProfile.isStaff {
            await loadSignUps(desk.presentations, force: force)
        }
        await loadReactions(radar: radar, watchlist: watchlist)
        rebuild(locale: locale, profile: profile)
        guard !Task.isCancelled else { return }
        loadedAt = .now
        loadedKey = key
    }

    private func loadCalendar(force: Bool) async {
        if !force, let calendarAt, calendarAt.timeIntervalSinceNow > -600, !calendar.isEmpty {
            return
        }
        let today = Calendar.current.startOfDay(for: .now)
        let end = Calendar.current.date(byAdding: .day, value: 45, to: today) ?? today
        if let events = try? await InderesAPI.calendarEvents(from: today, through: end) {
            calendar = events
            calendarAt = .now
        }
    }

    private func loadReactions(radar: RadarStore, watchlist: Watchlist) async {
        let today = Calendar.current.startOfDay(for: .now)
        let soon = today.addingTimeInterval(14 * 86_400)
        let due = Set(calendar.filter { event in
            guard event.type?.hasSuffix("REPORT") == true, let day = event.event.day else { return false }
            return day >= today && day < soon
        }.compactMap { $0.company?.slug })
        await withTaskGroup(of: Void.self) { group in
            for slug in watchlist.slugs where due.contains(slug) {
                guard let instrument = radar.details[slug]?.defaultInstrument?.instrumentInsref else { continue }
                group.addTask { @MainActor in
                    _ = await ReactionStore.shared.load(slug: slug, instrument: instrument)
                }
            }
        }
    }

    private func loadSignUps(_ presentations: [Presentation], force: Bool) async {
        let account = VideosyncAccount.shared
        guard account.isLoggedIn else {
            signUps = [:]
            return
        }
        if !force, let signUpsAt, signUpsAt.timeIntervalSinceNow > -900 {
            return
        }
        let horizon = Date.now.addingTimeInterval(7 * 86_400)
        let upcoming = presentations.filter { $0.isLiveOrUpcoming && $0.liveTime < horizon && $0.videoEmbedUrl != nil }.prefix(6)
        var counts: [String: Int] = [:]
        await withTaskGroup(of: (String, Int)?.self) { group in
            for presentation in upcoming {
                group.addTask { @MainActor in
                    guard let url = presentation.videoEmbedUrl,
                          let event = try? await Videosync.event(from: url),
                          let token = try? await account.validToken(for: event.accountName),
                          let report = try? await VideosyncAdmin.registrations(eventID: event.id, token: token)
                    else { return nil }
                    return (presentation.id, report.registrants.count)
                }
            }
            for await result in group {
                if let (id, count) = result {
                    counts[id] = count
                }
            }
        }
        signUps = counts
        signUpsAt = .now
    }

    func rebuild(locale: Locale, profile: RadarProfile = RadarProfile.current, now: Date = .now) {
        self.profile = profile
        includesClients = RadarProfile.isStaff
        facts = builder(locale: locale, profile: profile, now: now).build()
        index = Dictionary(facts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        builtAt = now
    }

    func facts(for company: Company, locale: Locale) -> [Fact] {
        guard let slug = company.slug else { return [] }
        let existing = facts(for: slug)
        if existing.contains(where: { $0.ring != .market }) {
            return existing
        }
        let stock = MediaBarometer.stocks(MarketDesk.shared.stocks)[slug]
        let built = builder(locale: locale, profile: profile, now: .now).companyFacts(company, stock: stock, ring: .market)
        for fact in built where index[fact.id] == nil {
            index[fact.id] = fact
        }
        var seen = Set<String>()
        return (built + existing).filter { seen.insert($0.id).inserted }.sorted { $0.weight > $1.weight }
    }

    private func builder(locale: Locale, profile: RadarProfile, now: Date) -> UniverseBuilder {
        UniverseBuilder(
            locale: locale,
            now: now,
            profile: profile,
            staff: includesClients,
            desk: MarketDesk.shared,
            news: NewsStore.shared,
            radar: RadarStore.shared,
            watchlist: Watchlist.shared,
            calendar: calendar,
            reactions: ReactionStore.shared.reactions,
            reports: reports.items,
            morgenbors: morgenbors.items,
            signUps: signUps,
            themes: Themes.count(NewsStore.shared.danish, since: TradingDay.newsStart(now: now))
        )
    }
}

extension Announcement {
    var isTelling: Bool {
        kind.map { [.results, .raised, .lowered, .guidance].contains($0) } == true
    }

    var isRoutine: Bool {
        if let kind, [.buyback, .managers, .shareholder, .meeting].contains(kind) {
            return true
        }
        let title = report.title.lowercased()
        return ["invitation", "telekonference", "conference call", "finanskalender", "financial calendar", "webcast", "audiocast", "indkaldelse", "notice of", "transaktioner i uge", "aktietilbagekøb", "share buy-back", "share buyback", "ledende medarbejderes", "managers' transactions", "managers’ transactions"].contains { title.contains($0) }
    }
}

extension Report {
    var isRoundup: Bool {
        let title = title.lowercased()
        return title.hasPrefix("dagens aktienyheder") || title.hasPrefix("today's equity news") || title.hasPrefix("today’s equity news")
    }
}
