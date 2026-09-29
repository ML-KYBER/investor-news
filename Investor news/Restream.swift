import Foundation
import Observation

enum RestreamError: LocalizedError {
    case notConfigured
    case notConnected
    case denied
    case failed(status: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            "Restream isn't set up in this build yet."
        case .notConnected:
            "Connect Restream in Settings."
        case .denied:
            "Restream login was cancelled."
        case .failed(let status, let message):
            "Restream · \(status) · \(message)"
        }
    }
}

@Observable
final class RestreamAccount {
    static let shared = RestreamAccount()
    static let redirectURI = "hca://restream"

    private(set) var accessToken: String?
    private(set) var refreshToken: String?
    private(set) var expiresAt: Date?
    private(set) var name: String?
    private var refreshing: Task<String, any Error>?

    var isConfigured: Bool {
        !Secrets.restreamClientID.isEmpty && !Secrets.restreamClientSecret.isEmpty
    }

    var isConnected: Bool {
        refreshToken != nil
    }

    private init() {
        accessToken = Keychain.string(for: Keys.access)
        refreshToken = Keychain.string(for: Keys.refresh)
        expiresAt = Keychain.string(for: Keys.expires).flatMap(Double.init).map { Date(timeIntervalSince1970: $0) }
        name = Keychain.string(for: Keys.name)
    }

    func authorizationURL(state: String) -> URL? {
        var components = URLComponents(string: "https://api.restream.io/login")
        components?.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: Secrets.restreamClientID),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "state", value: state),
        ]
        return components?.url
    }

    func completeSignIn(callback: URL, state: String) async throws {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard items.first(where: { $0.name == "state" })?.value == state,
              let code = items.first(where: { $0.name == "code" })?.value
        else { throw RestreamError.denied }
        try await requestToken(["grant_type": "authorization_code", "redirect_uri": Self.redirectURI, "code": code])
        if let accessToken, let name = try? await RestreamAPI.profileName(token: accessToken) {
            self.name = name
            Keychain.set(name, for: Keys.name)
        }
    }

    func validToken() async throws -> String {
        guard isConfigured else { throw RestreamError.notConfigured }
        guard refreshToken != nil else { throw RestreamError.notConnected }
        if let accessToken, let expiresAt, expiresAt > .now.addingTimeInterval(60) {
            return accessToken
        }
        if let refreshing {
            return try await refreshing.value
        }
        let task = Task { () throws -> String in
            guard let refreshToken else { throw RestreamError.notConnected }
            try await requestToken(["grant_type": "refresh_token", "refresh_token": refreshToken])
            guard let accessToken else { throw RestreamError.notConnected }
            return accessToken
        }
        refreshing = task
        defer { refreshing = nil }
        return try await task.value
    }

    func disconnect() {
        accessToken = nil
        refreshToken = nil
        expiresAt = nil
        name = nil
        for key in [Keys.access, Keys.refresh, Keys.expires, Keys.name] {
            Keychain.set(nil, for: key)
        }
    }

    private func requestToken(_ parameters: [String: String]) async throws {
        var request = URLRequest(url: URL(string: "https://api.restream.io/oauth/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let credentials = Data("\(Secrets.restreamClientID):\(Secrets.restreamClientSecret)".utf8).base64EncodedString()
        request.setValue("Basic " + credentials, forHTTPHeaderField: "Authorization")
        var body = URLComponents()
        body.queryItems = parameters.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpBody = Data((body.percentEncodedQuery ?? "").utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status), let token = try? JSONDecoder().decode(TokenResponse.self, from: data) else {
            if parameters["grant_type"] == "refresh_token", status == 400 || status == 401 {
                disconnect()
            }
            throw RestreamError.failed(status: status, message: RestreamAPI.message(in: data))
        }
        accessToken = token.access_token
        refreshToken = token.refresh_token
        expiresAt = Date(timeIntervalSinceNow: token.expires_in)
        Keychain.set(token.access_token, for: Keys.access)
        Keychain.set(token.refresh_token, for: Keys.refresh)
        Keychain.set(expiresAt.map { String($0.timeIntervalSince1970) }, for: Keys.expires)
    }

    private struct TokenResponse: Decodable {
        let access_token: String
        let refresh_token: String
        let expires_in: Double
    }

    private enum Keys {
        static let access = "restream.access"
        static let refresh = "restream.refresh"
        static let expires = "restream.expires"
        static let name = "restream.name"
    }
}

struct RestreamEvent: Decodable, Identifiable {
    let id: String
    let title: String?
    let scheduledFor: Double?
    let startedAt: Double?

    var start: Date? {
        (startedAt ?? scheduledFor).map { Date(timeIntervalSince1970: $0) }
    }
}

struct LiveAudience {
    struct Source: Identifiable {
        let id: String
        let platform: String
        let channel: String?
        let logo: URL?
        let views: Double
        let peak: Double
        let watchedTime: Double
        let messages: Double
    }

    struct Minute: Identifiable {
        let date: Date
        let viewers: Double

        var id: Date { date }
    }

    let event: RestreamEvent
    let views: Double
    let peak: Double
    let mean: Double
    let watchedTime: Double
    let messages: Double
    let chatters: Double
    let perMinute: [Minute]
    let sources: [Source]
}

enum RestreamAPI {
    static func audience(for presentation: Presentation, token: String) async throws -> LiveAudience? {
        guard let event = try await broadcast(for: presentation, token: token) else { return nil }
        let viewers: Viewers? = try await optional(try await get("/v2/user/events/\(event.id)/analytics/viewers", token: token))
        let messages: Messages? = try await optional(try await get("/v2/user/events/\(event.id)/analytics/messages", token: token))
        let channels = (try? await channels(token: token)) ?? []
        let platforms = (try? await platforms()) ?? []

        let sources = (viewers?.byChannel ?? [:]).map { channelID, metrics -> LiveAudience.Source in
            let channel = channels.first { String($0.id) == channelID }
            let platform = platforms.first { $0.id == channel?.platformId }
            return LiveAudience.Source(
                id: channelID,
                platform: displayName(of: platform?.name) ?? channel?.displayName ?? "Restream",
                channel: channel?.displayName,
                logo: platform?.image?.png.flatMap(URL.init(string:)),
                views: metrics.viewsTotal ?? 0,
                peak: metrics.max ?? 0,
                watchedTime: metrics.watchedTime ?? 0,
                messages: messages?.byChannel?[channelID]?.messagesTotal ?? 0
            )
        }
        .sorted { $0.views > $1.views }

        let total = viewers?.total
        return LiveAudience(
            event: event,
            views: total?.viewsTotal ?? 0,
            peak: total?.max ?? 0,
            mean: total?.mean ?? 0,
            watchedTime: total?.watchedTime ?? 0,
            messages: messages?.total?.messagesTotal ?? 0,
            chatters: messages?.total?.chattersTotal ?? 0,
            perMinute: (total?.viewersPerMinute ?? []).map { LiveAudience.Minute(date: Date(timeIntervalSince1970: $0.timestamp), viewers: $0.viewers) },
            sources: sources
        )
    }

    static func profileName(token: String) async throws -> String? {
        let profile: Profile = try await get("/v2/user/profile", token: token)
        return profile.username ?? profile.email
    }

    static func message(in data: Data) -> String {
        let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let error = object?["error"] as? [String: Any]
        return error?["message"] as? String ?? object?["error_description"] as? String ?? String(decoding: data.prefix(200), as: UTF8.self)
    }

    private static func broadcast(for presentation: Presentation, token: String) async throws -> RestreamEvent? {
        var candidates: [RestreamEvent] = []
        if let live: [RestreamEvent] = try? await get("/v2/user/events/in-progress", token: token) {
            candidates += live
        }
        let oldest = presentation.liveTime.addingTimeInterval(-2 * 86_400)
        for page in 1...5 {
            let history: History = try await get("/v2/user/events/history?page=\(page)&limit=50", token: token)
            candidates += history.items
            let reachedOlder = history.items.contains { ($0.start ?? .distantFuture) < oldest }
            if reachedOlder || page >= (history.pagination?.pages_total ?? 1) {
                break
            }
        }

        let words = significantWords(presentation.title)
        let nearby = candidates.filter { event in
            guard let start = event.start else { return false }
            return abs(start.timeIntervalSince(presentation.liveTime)) < 3 * 3600
        }
        return nearby.max { lhs, rhs in
            score(lhs, words: words, time: presentation.liveTime) < score(rhs, words: words, time: presentation.liveTime)
        }
    }

    private static func score(_ event: RestreamEvent, words: Set<String>, time: Date) -> Double {
        let overlap = Double(significantWords(event.title ?? "").intersection(words).count)
        let distance = abs((event.start ?? .distantPast).timeIntervalSince(time)) / 3600
        return overlap - distance
    }

    private static func significantWords(_ text: String) -> Set<String> {
        Set(text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count > 2 })
    }

    private static func displayName(of platform: String?) -> String? {
        switch platform?.lowercased() {
        case "youtube", "youtube stream now": "YouTube"
        case "twitter": "X"
        default: platform
        }
    }

    private static func channels(token: String) async throws -> [Channel] {
        if let wrapped: Channels = try? await get("/v2/user/channels", token: token) {
            return wrapped.channels
        }
        return try await get("/v2/user/channel/all", token: token)
    }

    private static func platforms() async throws -> [Platform] {
        let (data, _) = try await URLSession.shared.data(from: URL(string: "https://api.restream.io/v2/platform/all")!)
        return try JSONDecoder().decode([Platform].self, from: data)
    }

    private static func optional<Value>(_ load: @autoclosure () async throws -> Value) async throws -> Value? {
        do {
            return try await load()
        } catch RestreamError.failed(404, _) {
            return nil
        }
    }

    private static func get<Value: Decodable>(_ path: String, token: String) async throws -> Value {
        var request = URLRequest(url: URL(string: "https://api.restream.io" + path)!)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw RestreamError.failed(status: status, message: message(in: data))
        }
        return try JSONDecoder().decode(Value.self, from: data)
    }

    private struct Profile: Decodable {
        let username: String?
        let email: String?
    }

    private struct History: Decodable {
        struct Pagination: Decodable {
            let pages_total: Int?
        }

        let items: [RestreamEvent]
        let pagination: Pagination?
    }

    private struct Metrics: Decodable {
        struct Point: Decodable {
            let timestamp: Double
            let viewers: Double
        }

        let mean: Double?
        let max: Double?
        let viewsTotal: Double?
        let watchedTime: Double?
        let viewersPerMinute: [Point]?
    }

    private struct Viewers: Decodable {
        let total: Metrics?
        let byChannel: [String: Metrics]?
    }

    private struct MessageMetrics: Decodable {
        let messagesTotal: Double?
        let chattersTotal: Double?
    }

    private struct Messages: Decodable {
        let total: MessageMetrics?
        let byChannel: [String: MessageMetrics]?
    }

    private struct Channel: Decodable {
        let id: Int
        let platformId: Int?
        let displayName: String?
    }

    private struct Channels: Decodable {
        let channels: [Channel]
    }

    private struct Platform: Decodable {
        struct Image: Decodable {
            let png: String?
        }

        let id: Int
        let name: String
        let image: Image?
    }
}
