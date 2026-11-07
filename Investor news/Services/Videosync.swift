import Foundation

struct Recording {
    struct Slide {
        let time: Double
        let imageURL: URL
        let thumbnailURL: URL
    }

    let videoURL: URL
    let slides: [Slide]
}

struct VideosyncEvent {
    let id: String
    let accountName: String?
    let host: String
    let recording: Recording?
    let liveStreamURL: URL?
    let liveSlideURL: URL?
    let duration: TimeInterval?
    let registration: VideosyncRegistration?
    let hasEnded: Bool
}

struct VideosyncRegistration {
    var fields: [VideosyncField]
    let privacyText: String?
    let privacyURL: URL?
    let showsInParticipants: Bool
}

struct VideosyncField: Codable, Identifiable {
    struct Choice: Codable, Hashable {
        let value: String
        var selected: Bool
    }

    let key: String
    let title: String
    let type: String
    let required: Bool
    let values: String?
    let hideFieldTitle: Bool?
    var value: String?
    var choices: [Choice]?

    var id: String { key }
}

enum Videosync {
    static func event(from pageURL: URL) async throws -> VideosyncEvent {
        let (data, _) = try await URLSession.shared.data(from: eventPage(pageURL))
        let html = String(decoding: data, as: UTF8.self)
        guard let start = html.range(of: "var _eventData = "),
              let line = html[start.upperBound...].split(separator: "\n", maxSplits: 1).first
        else {
            throw URLError(.cannotParseResponse)
        }
        let json = line.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: ";"))
        let event = try JSONDecoder().decode(Event.self, from: Data(json.utf8))
        let sets = event.slides?.sets ?? []

        func image(_ cue: Event.Sync.Cue) -> Event.Slides.SlideSet.Image? {
            guard sets.indices.contains(cue.slideSet), sets[cue.slideSet].images.indices.contains(cue.slide) else { return nil }
            return sets[cue.slideSet].images[cue.slide]
        }

        var recording: Recording?
        if let videoURL = streamURL(event.streams?.hls) {
            let slides = (event.sync?.slides ?? [])
                .sorted { $0.time < $1.time }
                .compactMap { cue -> Recording.Slide? in
                    guard let image = image(cue),
                          let full = URL(string: cdn + image.full),
                          let thumbnail = URL(string: cdn + (image.thumbnail ?? image.full))
                    else {
                        return nil
                    }
                    return Recording.Slide(time: cue.time, imageURL: full, thumbnailURL: thumbnail)
                }
            recording = Recording(videoURL: videoURL, slides: slides)
        }

        let liveCue = event.liveToolData?.sessions.reversed().lazy.compactMap { $0.sync?.slides.last }.first
        let liveSlideURL = liveCue.flatMap(image).flatMap { URL(string: cdn + $0.full) }

        var registration: VideosyncRegistration?
        if let config = event.registration, config.enabled, config.formEnabled != false, !config.fields.isEmpty {
            let fields = config.fields.map { field -> VideosyncField in
                var field = field
                if ["checkbox", "radio", "select"].contains(field.type) {
                    field.choices = (field.values ?? "").split(separator: "\n").map { .init(value: String($0), selected: false) }
                    if field.type != "checkbox", let first = field.choices?.first {
                        field.choices?[0].selected = true
                        field.value = first.value
                    }
                }
                return field
            }
            let privacyRequired = event.gdprmodifications?.privacyPolicyCheckDisabled != true
            registration = VideosyncRegistration(
                fields: fields,
                privacyText: privacyRequired ? event.gdprmodifications?.acceptPrivacyText : nil,
                privacyURL: event.gdprmodifications?.privacyPolicyUrl.flatMap(URL.init(string:)),
                showsInParticipants: config.onlineUsers?.enabled ?? false
            )
        }

        return VideosyncEvent(
            id: event.id,
            accountName: event.account?.urlName,
            host: pageURL.host() ?? "hca.videosync.fi",
            recording: recording,
            liveStreamURL: streamURL(event.streams?.live?.hls),
            liveSlideURL: liveSlideURL,
            duration: event.estimatedDuration,
            registration: registration,
            hasEnded: event.state == 2
        )
    }

    nonisolated static func eventPage(_ url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.path.hasSuffix("/register")
        else {
            return url
        }
        components.path = String(components.path.dropLast("/register".count))
        return components.url ?? url
    }

    private static let cdn = "https://cdn.videosync.fi"

    private static func streamURL(_ string: String?) -> URL? {
        guard let string, !string.isEmpty else { return nil }
        return URL(string: string.hasPrefix("//") ? "https:" + string : string)
    }

    private struct Event: Decodable {
        struct Streams: Decodable {
            struct Live: Decodable {
                let hls: String?
            }

            let hls: String?
            let live: Live?
        }

        struct Slides: Decodable {
            struct SlideSet: Decodable {
                struct Image: Decodable {
                    let full: String
                    let thumbnail: String?
                }

                let images: [Image]
            }

            let sets: [SlideSet]

            enum CodingKeys: String, CodingKey {
                case sets = "set"
            }
        }

        struct Sync: Decodable {
            struct Cue: Decodable {
                let slideSet: Int
                let slide: Int
                let time: Double
            }

            let slides: [Cue]
        }

        struct LiveToolData: Decodable {
            struct Session: Decodable {
                let sync: Sync?
            }

            let sessions: [Session]
        }

        struct Registration: Decodable {
            struct OnlineUsers: Decodable {
                let enabled: Bool
            }

            let enabled: Bool
            let formEnabled: Bool?
            let fields: [VideosyncField]
            let onlineUsers: OnlineUsers?
        }

        struct Account: Decodable {
            let urlName: String?
        }

        struct GDPR: Decodable {
            let privacyPolicyUrl: String?
            let privacyPolicyCheckDisabled: Bool?
            let acceptPrivacyText: String?
        }

        let id: String
        let state: Int?
        let account: Account?
        let streams: Streams?
        let slides: Slides?
        let sync: Sync?
        let liveToolData: LiveToolData?
        let estimatedDuration: TimeInterval?
        let registration: Registration?
        let gdprmodifications: GDPR?

        enum CodingKeys: String, CodingKey {
            case id = "_id"
            case state, account, streams, slides, sync, liveToolData, estimatedDuration, registration, gdprmodifications
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            state = try? container.decodeIfPresent(Int.self, forKey: .state)
            account = try? container.decodeIfPresent(Account.self, forKey: .account)
            streams = try? container.decodeIfPresent(Streams.self, forKey: .streams)
            slides = try? container.decodeIfPresent(Slides.self, forKey: .slides)
            sync = try? container.decodeIfPresent(Sync.self, forKey: .sync)
            liveToolData = try? container.decodeIfPresent(LiveToolData.self, forKey: .liveToolData)
            estimatedDuration = try? container.decodeIfPresent(TimeInterval.self, forKey: .estimatedDuration)
            registration = try? container.decodeIfPresent(Registration.self, forKey: .registration)
            gdprmodifications = try? container.decodeIfPresent(GDPR.self, forKey: .gdprmodifications)
        }
    }
}
