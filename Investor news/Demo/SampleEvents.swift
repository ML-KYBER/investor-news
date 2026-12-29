import AVFoundation
import Foundation

enum SampleEvents {
    static let recordingID = Demo.samplePrefix + "recording"
    static let upcomingID = Demo.samplePrefix + "upcoming"
    private static let liveKey = "sampleLive"
    private static let liveStart = Date(timeIntervalSince1970: (Date.now.timeIntervalSince1970 / 60).rounded(.down) * 60 - 12 * 60)

    static var all: [Presentation] {
        Demo.isOn ? [upcoming, recording] : []
    }

    static var isLive: Bool {
        UserDefaults.standard.bool(forKey: liveKey)
    }

    static var upcoming: Presentation {
        let start = isLive ? liveStart : nextCall(after: .now)
        let day = start.formatted(Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day())
        return presentation(
            id: upcomingID + "-" + day,
            title: "Meet the management",
            cover: "tindvik-call",
            start: start,
            isLive: isLive,
            text: "The chief executive and the chief financial officer answer questions about the third quarter, the order backlog and the raised outlook for 2026. Sign up to send your question in advance."
        )
    }

    static var recording: Presentation {
        presentation(
            id: recordingID,
            title: "Interim report Q3 2026",
            cover: "tindvik-report",
            start: calendar.date(from: DateComponents(year: 2026, month: 11, day: 12, hour: 10)) ?? .distantPast,
            isLive: false,
            text: "Tindvik Energi presents its interim report for the third quarter of 2026, with highlights, segments, the outlook and questions."
        )
    }

    static func presentation(_ id: String) -> Presentation? {
        guard Demo.isOn, id.hasPrefix(Demo.samplePrefix) else { return nil }
        if id == recordingID { return recording }
        return id.hasPrefix(upcomingID) ? upcoming : nil
    }

    static func transcript(_ id: String) -> Transcript? {
        Demo.isOn && id == recordingID ? SampleTranscript.transcript : nil
    }

    static func transcripts(_ companyID: String) -> [TranscriptHit]? {
        Demo.isOn && companyID == SampleCompany.slug ? [TranscriptHit(presentation: recording, highlights: [])] : nil
    }

    static func event(for page: URL) -> VideosyncEvent? {
        guard page.scheme == "sample", let presentation = presentation(page.lastPathComponent) else { return nil }
        let isRecording = presentation.id == recordingID
        let slides = zip(SampleTranscript.starts, SampleTranscript.chapters).enumerated().compactMap { index, entry -> Recording.Slide? in
            Demo.picture("tindvik-slide-\(index + 1)").map { Recording.Slide(time: entry.0, imageURL: $0, thumbnailURL: $0, title: entry.1.title) }
        }
        let isOnAir = !isRecording && presentation.isLive == true
        return VideosyncEvent(
            id: presentation.id,
            recording: isRecording ? Demo.clip("clip-studio").map { Recording(videoURL: $0, slides: slides) } : nil,
            liveStreamURL: isOnAir ? Demo.clip("clip-studio") : nil,
            liveSlideURL: isOnAir ? Demo.picture("tindvik-slide-5") : nil,
            duration: isRecording ? SampleTranscript.duration : 1800,
            registration: isRecording ? nil : registration,
            hasEnded: isRecording
        )
    }

    static func film(_ url: URL) async -> AVPlayerItem {
        let asset = AVURLAsset(url: url)
        let composition = AVMutableComposition()
        guard let length = try? await asset.load(.duration), length.seconds > 1,
              let source = try? await asset.loadTracks(withMediaType: .video).first,
              let track = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else {
            return AVPlayerItem(asset: asset)
        }
        let end = CMTime(seconds: SampleTranscript.duration, preferredTimescale: 600)
        while composition.duration < end {
            let range = CMTimeRange(start: .zero, duration: min(length, end - composition.duration))
            guard (try? track.insertTimeRange(range, of: source, at: composition.duration)) != nil else { break }
        }
        return AVPlayerItem(asset: composition)
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Copenhagen") ?? .current
        return calendar
    }()

    private static func nextCall(after date: Date) -> Date {
        calendar.nextDate(after: date.addingTimeInterval(86_400), matching: DateComponents(hour: 10, minute: 0, weekday: 2), matchingPolicy: .nextTime) ?? date.addingTimeInterval(3 * 86_400)
    }

    private static func presentation(id: String, title: String, cover: String, start: Date, isLive: Bool, text: String) -> Presentation {
        Presentation(
            id: id,
            title: SampleCompany.name + ": " + title,
            imgUrl: Demo.picture(cover),
            liveTime: start,
            isLive: isLive,
            videoEmbedUrl: URL(string: "sample://event/" + id),
            htmlBody: "<p>\(text)</p><p>The company, the people and every figure are invented for this demo.</p>",
            publishers: nil,
            companies: [SampleCompany.company],
            pageUrl: nil
        )
    }

    private static var registration: VideosyncRegistration {
        let language = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .preferred
        func text(_ key: String.LocalizationValue) -> String {
            String(localized: LocalizedStringResource(key, locale: language.locale))
        }
        func field(_ key: String, _ title: String.LocalizationValue, type: String = "text", required: Bool = true) -> VideosyncField {
            VideosyncField(key: key, title: text(title), type: type, required: required, values: nil, hideFieldTitle: nil, value: nil, choices: nil)
        }
        let kinds = [text("Private investor"), text("Professional investor"), text("Press")]
        var kind = field("KIND", "I am", type: "select")
        kind.value = kinds.first
        kind.choices = kinds.enumerated().map { VideosyncField.Choice(value: $0.element, selected: $0.offset == 0) }
        return VideosyncRegistration(
            fields: [
                field("FNAME", "First name"),
                field("LNAME", "Last name"),
                field("EMAIL", "Email", type: "email"),
                field("COMPANY", "Company", required: false),
                kind,
            ],
            privacyText: text("I accept the terms of this sample event"),
            privacyURL: nil,
            showsInParticipants: true
        )
    }
}
