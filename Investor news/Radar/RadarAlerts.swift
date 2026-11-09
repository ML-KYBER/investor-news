import BackgroundTasks
import SwiftUI
import UserNotifications

enum AlertKind: String, CaseIterable, Identifiable {
    case move, announcement, results, resultsEve, insider, short, hca, media, level, yearRange, clientMedia

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .move: "Moves of 5 % or more"
        case .announcement: "Company announcements"
        case .results: "Results day"
        case .resultsEve: "Results tomorrow"
        case .insider: "Insider trades"
        case .short: "Short interest changes"
        case .hca: "New from HCA"
        case .media: "Unusual media coverage"
        case .level: "Price levels"
        case .yearRange: "52-week high or low"
        case .clientMedia: "HCA clients in the media"
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .move: "When a followed stock moves 5 % or more in a day."
        case .announcement: "Every new stock exchange or press release."
        case .results: "On the day a company reports."
        case .resultsEve: "The day before a company reports."
        case .insider: "When managers or board members trade the share."
        case .short: "When the shorted share of the company changes by 0.5 percentage points or more."
        case .hca: "When HCA publishes a comment or research about the company."
        case .media: "When the media write about the company far more than usual. Checked while the app is open."
        case .level: "When the price crosses a level you set on a company page."
        case .yearRange: "When a followed stock sets a new 52-week high or low."
        case .clientMedia: "When an HCA client gets unusual media coverage. For HCA staff."
        }
    }

    var symbol: String {
        switch self {
        case .move: "arrow.up.arrow.down"
        case .announcement: "megaphone.fill"
        case .results: "chart.bar.doc.horizontal"
        case .resultsEve: "calendar.badge.clock"
        case .insider: "person.badge.key"
        case .short: "chart.line.downtrend.xyaxis"
        case .hca: "text.bubble"
        case .media: "flame"
        case .level: "target"
        case .yearRange: "arrow.up.and.down.circle"
        case .clientMedia: "building.2"
        }
    }
}

enum RadarAlerts {
    static let key = "radarAlerts"
    static let task = "io.github.ml-kyber.investornews.radar"
    private static let seenKey = "radarAlertsSeen"
    private static let kindsKey = "radarAlertKinds"
    private static let shortKey = "radarShortSeen"

    static var isOn: Bool {
        UserDefaults.standard.bool(forKey: key)
    }

    static var kinds: Set<AlertKind> {
        get {
            guard let stored = UserDefaults.standard.stringArray(forKey: kindsKey) else { return Set(AlertKind.allCases) }
            return Set(stored.compactMap(AlertKind.init(rawValue:)))
        }
        set {
            UserDefaults.standard.set(newValue.map(\.rawValue).sorted(), forKey: kindsKey)
        }
    }

    static func enable() async -> Bool {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .denied:
            return false
        case .notDetermined:
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        default:
            break
        }
        UserDefaults.standard.set(true, forKey: key)
        await check(notify: false)
        schedule()
        return true
    }

    static func disable() {
        UserDefaults.standard.set(false, forKey: key)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: task)
    }

    static func schedule() {
        guard isOn else { return }
        let request = BGAppRefreshTaskRequest(identifier: task)
        request.earliestBeginDate = .now.addingTimeInterval(20 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func runInBackground() async {
        schedule()
        await check()
    }

    static func check(notify: Bool = true) async {
        guard isOn else { return }
        let followedCompanies = Watchlist.stored()
        let followed = Set(followedCompanies.compactMap(\.slug))
        let levels = notify ? PriceLevels.shared.levels.filter { $0.hitAt == nil } : []
        var companies = followedCompanies
        for level in levels where !followed.contains(level.slug) && !companies.contains(where: { $0.slug == level.slug }) {
            companies.append(Company(name: level.companyName, slug: level.slug, squareLogoUrl: nil))
        }
        let slugs = companies.compactMap(\.slug)
        guard !slugs.isEmpty else { return }
        let kinds = kinds
        let language = UserDefaults.standard.string(forKey: "language") ?? AppLanguage.preferred.rawValue
        let locale = (AppLanguage(rawValue: language) ?? .danish).locale
        func text(_ value: String.LocalizationValue) -> String {
            String(localized: LocalizedStringResource(value, locale: locale))
        }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        async let found = try? InderesAPI.radar(slugs)
        async let events = try? InderesAPI.calendarEvents(from: today, through: tomorrow)
        async let fresh = kinds.contains(.hca) ? await hcaItems() : []
        let details = await found ?? [:]
        let stamp = today.formatted(.iso8601.year().month().day())
        var shorts = UserDefaults.standard.dictionary(forKey: shortKey) as? [String: Double] ?? [:]

        var alerts: [RadarAlert] = []
        for company in companies {
            guard let slug = company.slug, let detail = details[slug] else { continue }
            let isFollowed = followed.contains(slug)
            let data = detail.defaultInstrument?.priceData
            let tradedToday = !calendar.isDateInWeekend(.now) && (data?.updatedAt.map { calendar.isDateInToday($0) } ?? true)
            if kinds.contains(.level), let current = data?.livePrice ?? data?.lastPrice {
                for level in levels where level.slug == slug && ((level.isAbove && current >= level.price) || (!level.isAbove && current <= level.price)) {
                    let shown = CompanyFormat.price(current, locale: locale)
                    let target = CompanyFormat.price(level.price, locale: locale)
                    alerts.append(RadarAlert(id: "level-\(level.id)", company: company, subtitle: text("Price alert"), body: level.isAbove ? text("Now \(shown), above your level \(target)") : text("Now \(shown), below your level \(target)")))
                    PriceLevels.shared.markHit(level.id)
                }
            }
            if isFollowed, tradedToday, kinds.contains(.yearRange), let data, let current = data.livePrice ?? data.lastPrice {
                if let high = data.yearHighPrice, (data.dayHighPrice ?? current) >= high {
                    alerts.append(RadarAlert(id: "yearhigh-\(slug)-\(stamp)", company: company, subtitle: text("52-week high"), body: text("New 52-week high at \(CompanyFormat.price(data.dayHighPrice ?? current, locale: locale))")))
                }
                if let low = data.yearLowPrice, (data.dayLowPrice ?? current) <= low {
                    alerts.append(RadarAlert(id: "yearlow-\(slug)-\(stamp)", company: company, subtitle: text("52-week low"), body: text("New 52-week low at \(CompanyFormat.price(data.dayLowPrice ?? current, locale: locale))")))
                }
            }
            if isFollowed, tradedToday, kinds.contains(.move), let change = detail.defaultInstrument?.priceData?.diff1dPercentage, abs(change) >= 5 {
                let value = (abs(change) / 100).formatted(.percent.precision(.fractionLength(1)).locale(locale))
                alerts.append(RadarAlert(id: "move-\(slug)-\(stamp)-\(change > 0 ? "up" : "down")", company: company, subtitle: nil, body: change > 0 ? text("Up \(value) today") : text("Down \(value) today")))
            }
            if isFollowed, kinds.contains(.announcement) {
                for announcement in detail.announcements.preferring(language) where announcement.report.createdAt.timeIntervalSinceNow > -86_400 {
                    alerts.append(RadarAlert(id: "announcement-\(announcement.id)", company: company, subtitle: text("Company announcement"), body: announcement.report.title))
                }
            }
            if isFollowed, kinds.contains(.insider) {
                for trade in detail.insiderTrades where (trade.day ?? .distantPast) >= yesterday {
                    alerts.append(RadarAlert(id: "insider-\(trade.id)", company: company, subtitle: text("Insider trade"), body: insiderLine(trade, locale: locale, text: text)))
                }
            }
            if isFollowed, let short = detail.defaultInstrument?.shortInterest {
                if let previous = shorts[slug] {
                    if abs(short - previous) >= 0.5 {
                        if kinds.contains(.short) {
                            alerts.append(RadarAlert(id: "short-\(slug)-\(stamp)", company: company, subtitle: text("Short positions"), body: text("Shorted share now \(MarketFormat.percent(short, locale: locale)), before \(MarketFormat.percent(previous, locale: locale))")))
                        }
                        shorts[slug] = short
                    }
                } else {
                    shorts[slug] = short
                }
            }
        }
        for event in await events ?? [] where event.type?.hasSuffix("REPORT") == true {
            guard let slug = event.company?.slug, let company = followedCompanies.first(where: { $0.slug == slug }), let day = CalendarEvent.day(from: event.date) else { continue }
            if day == today, kinds.contains(.results) {
                alerts.append(RadarAlert(id: "event-\(event.id)", company: company, subtitle: nil, body: text("\(event.event.title(locale: locale)) today")))
            } else if day == tomorrow, kinds.contains(.resultsEve) {
                alerts.append(RadarAlert(id: "eve-\(slug)-\(event.date)", company: company, subtitle: nil, body: text("\(event.event.title(locale: locale)) tomorrow")))
            }
        }
        for report in await fresh where report.createdAt.timeIntervalSinceNow > -86_400 {
            for slug in (report.companies ?? []).compactMap(\.slug) {
                guard let company = followedCompanies.first(where: { $0.slug == slug }) else { continue }
                alerts.append(RadarAlert(id: "hca-\(report.id)-\(slug)", company: company, subtitle: text("New from HCA"), body: report.title))
            }
        }
        if kinds.contains(.media) {
            for buzz in MediaBarometer.buzz(NewsStore.shared.danish) where buzz.isUnusual {
                guard let company = followedCompanies.first(where: { $0.slug == buzz.slug }) else { continue }
                alerts.append(RadarAlert(id: "media-\(buzz.slug)-\(stamp)", company: company, subtitle: text("Media"), body: text("Mentioned in \(buzz.recent.count) articles today")))
            }
        }

        if kinds.contains(.clientMedia), RadarProfile.current == .hca {
            let stocks = (try? await InderesAPI.danishStocks()) ?? []
            let clientSlugs = Set(stocks.filter { $0.company?.isCoveredBy?.contains(InderesAPI.publisher) == true }.compactMap { $0.company?.slug })
            for buzz in MediaBarometer.buzz(NewsStore.shared.danish) where buzz.isUnusual && clientSlugs.contains(buzz.slug) && !followed.contains(buzz.slug) {
                let name = stocks.first { $0.company?.slug == buzz.slug }?.company?.name ?? buzz.slug
                alerts.append(RadarAlert(id: "client-media-\(buzz.slug)-\(stamp)", company: Company(name: name, slug: buzz.slug, squareLogoUrl: nil), subtitle: text("HCA client in the media"), body: text("Mentioned in \(buzz.recent.count) articles today")))
            }
        }

        var seen = UserDefaults.standard.dictionary(forKey: seenKey) as? [String: Date] ?? [:]
        seen = seen.filter { $0.value.timeIntervalSinceNow > -8 * 86_400 }
        for alert in alerts where seen[alert.id] == nil {
            seen[alert.id] = .now
            if notify {
                await post(alert)
            }
        }
        UserDefaults.standard.set(seen, forKey: seenKey)
        UserDefaults.standard.set(shorts, forKey: shortKey)
    }

    private static func hcaItems() async -> [Report] {
        async let comments = try? InderesAPI.comments(after: nil)
        async let reports = try? InderesAPI.reports(after: nil)
        return (await comments?.items ?? []) + (await reports?.items ?? [])
    }

    private static func insiderLine(_ trade: InsiderTrade, locale: Locale, text: (String.LocalizationValue) -> String) -> String {
        let who = [trade.insider, trade.position].compactMap { $0 }.joined(separator: ", ")
        guard let volume = trade.volume else { return who }
        let shares = volume.formatted(.number.precision(.fractionLength(0)).locale(locale))
        if trade.isBuy {
            return text("\(who) bought \(shares) shares")
        }
        if trade.isSell {
            return text("\(who) sold \(shares) shares")
        }
        return who
    }

    private struct RadarAlert {
        let id: String
        let company: Company
        let subtitle: String?
        let body: String
    }

    private static func post(_ alert: RadarAlert) async {
        let content = UNMutableNotificationContent()
        content.title = alert.company.name
        if let subtitle = alert.subtitle {
            content.subtitle = subtitle
        }
        content.body = alert.body
        content.sound = .default
        content.threadIdentifier = alert.company.slug ?? "radar"
        content.userInfo = ["radarSlug": alert.company.slug ?? ""]
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: alert.id, content: content, trigger: nil))
    }
}
