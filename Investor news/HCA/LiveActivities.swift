import ActivityKit
import BackgroundTasks
import Foundation

enum LiveActivities {
    static let key = "liveActivities"
    static let task = "io.github.ml-kyber.investornews.live"
    private static let startedKey = "liveActivitiesStarted"
    private static let morgenborsKey = "liveActivitiesMorgenbors"
    private static let grace: TimeInterval = 20 * 60
    private static var isRefreshing = false

    static var isOn: Bool {
        UserDefaults.standard.bool(forKey: key)
    }

    static var isAllowed: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    static func disable() async {
        UserDefaults.standard.removeObject(forKey: startedKey)
        UserDefaults.standard.removeObject(forKey: morgenborsKey)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: task)
        for activity in Activity<LiveEventAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    static func schedule() {
        guard isOn, let first = Activity<LiveEventAttributes>.activities.filter({ $0.isShowing }).map(\.attributes.start).min() else { return }
        let request = BGAppRefreshTaskRequest(identifier: task)
        request.earliestBeginDate = max(first.addingTimeInterval(40 * 60), .now.addingTimeInterval(15 * 60))
        try? BGTaskScheduler.shared.submit(request)
    }

    static func runInBackground() async {
        guard Activity<LiveEventAttributes>.activities.contains(where: { $0.isShowing }) else { return }
        await refresh(canStart: false)
        schedule()
    }

    static func refresh(canStart: Bool = true) async {
        guard isOn, isAllowed, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        guard let schedule = try? await InderesAPI.liveSchedule() else { return }
        await MorgenborsLive.shared.refresh()
        let now = Date.now
        var live: [String: (presentation: Presentation, isMorgenbors: Bool)] = [:]
        for presentation in schedule.recent + schedule.upcoming + SampleEvents.all where presentation.isLive == true {
            live[presentation.id] = (presentation, false)
        }
        let morgenbors = schedule.morgenbors.first { $0.isLive == true } ?? MorgenborsLive.shared.episode
        if let morgenbors {
            live[morgenbors.id] = (morgenbors, true)
        }
        let scheduled = schedule.upcoming.filter { $0.isLive != true } + SampleEvents.all.filter { $0.isLive != true && $0.liveTime > now }
        var started = Set(UserDefaults.standard.stringArray(forKey: startedKey) ?? [])

        for activity in Activity<LiveEventAttributes>.activities where activity.isShowing {
            let event = activity.attributes
            if live[event.id] != nil || (event.isMorgenbors && morgenbors != nil && Calendar.current.isDateInToday(event.start)) {
                if (activity.content.staleDate ?? .distantPast) < now.addingTimeInterval(grace) {
                    await activity.update(ActivityContent(state: .init(), staleDate: now.addingTimeInterval(30 * 60), relevanceScore: event.start.timeIntervalSince1970))
                }
            } else if let presentation = scheduled.first(where: { $0.id == event.id }), presentation.liveTime > now {
                if abs(presentation.liveTime.timeIntervalSince(event.start)) > 1, canStart {
                    await activity.end(nil, dismissalPolicy: .immediate)
                    started.remove(event.id)
                }
            } else if (activity.activityState == .pending && event.start > now) || now.timeIntervalSince(event.start) > grace {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }

        if canStart {
            let language = UserDefaults.standard.string(forKey: "language") ?? AppLanguage.preferred.rawValue
            let showing = Set(Activity<LiveEventAttributes>.activities.filter { $0.isShowing }.map(\.attributes.id))
            for item in live.values where !started.contains(item.presentation.id) && !showing.contains(item.presentation.id) {
                if item.isMorgenbors, let last = UserDefaults.standard.object(forKey: morgenborsKey) as? Date, Calendar.current.isDateInToday(last) {
                    continue
                }
                if start(item.presentation, isMorgenbors: item.isMorgenbors, at: nil, language: language) {
                    started.insert(item.presentation.id)
                    if item.isMorgenbors {
                        UserDefaults.standard.set(now, forKey: morgenborsKey)
                    }
                }
            }
            let planned = scheduled.filter { $0.liveTime > now.addingTimeInterval(60) && $0.liveTime < now.addingTimeInterval(7 * 86_400) }.prefix(4)
            for presentation in planned where !started.contains(presentation.id) && !showing.contains(presentation.id) {
                guard start(presentation, isMorgenbors: false, at: presentation.liveTime, language: language) else { break }
                started.insert(presentation.id)
            }
        }
        UserDefaults.standard.set(Array(started.suffix(60)), forKey: startedKey)
    }

    private static func start(_ presentation: Presentation, isMorgenbors: Bool, at date: Date?, language: String) -> Bool {
        let begins = date ?? min(presentation.liveTime, .now)
        let attributes = LiveEventAttributes(
            id: presentation.id,
            title: presentation.title.trimmingCharacters(in: .whitespacesAndNewlines),
            company: presentation.company?.name,
            isMorgenbors: isMorgenbors,
            start: begins,
            language: language
        )
        let content = ActivityContent(state: LiveEventAttributes.ContentState(), staleDate: max(begins.addingTimeInterval(3600), .now.addingTimeInterval(30 * 60)), relevanceScore: begins.timeIntervalSince1970)
        do {
            if let date {
                let locale = (AppLanguage(rawValue: language) ?? .danish).locale
                let title = String(localized: LocalizedStringResource("Live now", locale: locale))
                let alert = AlertConfiguration(title: LocalizedStringResource(String.LocalizationValue(title)), body: LocalizedStringResource(String.LocalizationValue(attributes.title)), sound: .default)
                _ = try Activity.request(attributes: attributes, content: content, pushType: nil, style: .standard, alertConfiguration: alert, start: date)
            } else {
                _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
            }
            return true
        } catch {
            return false
        }
    }
}

private extension Activity where Attributes == LiveEventAttributes {
    nonisolated var isShowing: Bool {
        switch activityState {
        case .pending, .active, .stale: true
        default: false
        }
    }
}

extension InderesAPI {
    struct LiveSchedule: Decodable {
        let upcoming: [Presentation]
        let recent: [Presentation]
        let morgenbors: [Presentation]

        private enum CodingKeys: String, CodingKey {
            case upcoming, recent, morgenbors
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            upcoming = try container.decode(Connection<Presentation>.self, forKey: .upcoming).edges.map(\.node)
            recent = try container.decode(Connection<Presentation>.self, forKey: .recent).edges.map(\.node)
            morgenbors = try container.decode(Connection<Presentation>.self, forKey: .morgenbors).edges.map(\.node)
        }
    }

    static func liveSchedule() async throws -> LiveSchedule {
        let fields = "edges { node { ... on VideoInterface { id title liveTime isLive } ... on Content { companies { name slug squareLogoUrl } } } }"
        let query = """
            {
              upcoming: videos(first: 10, upcoming: true, order: {field: liveTime, direction: ASC}, publishers: ["HC Andersen Capital"], types: [WEBCAST]) { \(fields) }
              recent: videos(first: 5, upcoming: false, order: {field: liveTime, direction: DESC}, publishers: ["HC Andersen Capital"], types: [WEBCAST]) { \(fields) }
              morgenbors: videos(first: 3, upcoming: false, order: {field: liveTime, direction: DESC}, tag: "TAG:73", publishers: ["HC Andersen Capital"]) { \(fields) }
            }
            """
        return try await send(query: query, variables: LiveScheduleVariables())
    }

    private struct LiveScheduleVariables: Encodable {}
}
