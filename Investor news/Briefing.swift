import AVFoundation
import FoundationModels
import SwiftUI

@Generable
struct BriefingDraft {
    @Guide(description: "A short, factual headline for the whole briefing. At most eight words.")
    var headline: String
    @Guide(description: "The most important points, the most important first.", .count(3...5))
    var points: [BriefingDraftPoint]
    @Guide(description: "One sentence on what to watch later today.")
    var watch: String
}

@Generable
struct BriefingDraftPoint {
    @Guide(description: "One to three words, for example the market, a company name or a topic.")
    var label: String
    @Guide(description: "One or two short sentences.")
    var text: String
}

struct Briefing: Codable, Equatable {
    struct Point: Codable, Equatable, Hashable {
        var label: String
        var text: String
    }

    struct Story: Codable, Equatable, Hashable, Identifiable {
        var source: String
        var title: String
        var url: URL
        var date: Date

        var id: URL {
            url
        }

        var headline: Headline {
            Headline(source: source, title: title, url: url, date: date, imageURL: nil, topic: .economy)
        }
    }

    var headline: String
    var points: [Point]
    var watch: String?
    var createdAt: Date
    var isWritten: Bool
    var language: String
    var stories: [Story]

    var spoken: String {
        ([headline] + points.map { "\($0.label). \($0.text)" } + [watch].compactMap { $0 }).joined(separator: "\n")
    }
}

@Observable
final class BriefingStore {
    static let shared = BriefingStore()
    private static let storageKey = "briefing"

    enum Phase: Equatable {
        case idle, gathering, writing
    }

    private(set) var briefing: Briefing?
    private(set) var draft: Briefing?
    private(set) var phase = Phase.idle
    private(set) var note: LocalizedStringResource?

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey) {
            briefing = try? JSONDecoder().decode(Briefing.self, from: data)
        }
    }

    func start(locale: Locale, force: Bool) {
        guard phase == .idle, force || needsRefresh(locale: locale) else { return }
        phase = .gathering
        Task {
            await refresh(locale: locale)
        }
    }

    private func needsRefresh(locale: Locale) -> Bool {
        guard let briefing, briefing.language == (locale.language.languageCode?.identifier ?? "da"), Calendar.current.isDateInToday(briefing.createdAt) else { return true }
        let age = -briefing.createdAt.timeIntervalSinceNow
        return briefing.isWritten ? age > 3 * 3600 : age > 15 * 60
    }

    private func refresh(locale: Locale) async {
        let language = locale.language.languageCode?.identifier ?? "da"
        let desk = MarketDesk.shared
        let news = NewsStore.shared
        if !desk.hasLoaded {
            await desk.load(language: language)
        }
        await news.refreshIfStale()
        let context = BriefingContext(news: news, desk: desk, watchlist: .shared, locale: locale)
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available where model.supportsLocale(locale):
            phase = .writing
            if let written = await write(context) {
                note = nil
                save(written)
            } else {
                note = "The briefing couldn't be written this time, so it is put together from the data."
                save(context.fallback)
            }
        case .available:
            note = "Apple Intelligence can't write in this language yet, so the briefing is put together from the data."
            save(context.fallback)
        case .unavailable(.appleIntelligenceNotEnabled):
            note = "Turn on Apple Intelligence in Settings to have the briefing written for you."
            save(context.fallback)
        case .unavailable(.modelNotReady):
            note = "Apple Intelligence is still getting ready. Until then the briefing is put together from the data."
            save(context.fallback)
        case .unavailable:
            note = "This iPhone can't run Apple Intelligence, so the briefing is put together from the data."
            save(context.fallback)
        }
        draft = nil
        phase = .idle
    }

    private func write(_ context: BriefingContext) async -> Briefing? {
        let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: context.instructions)
        let stream = session.streamResponse(to: context.prompt, generating: BriefingDraft.self, includeSchemaInPrompt: true, options: GenerationOptions(temperature: 0.3))
        var latest: BriefingDraft.PartiallyGenerated?
        do {
            for try await snapshot in stream {
                latest = snapshot.content
                draft = Self.briefing(from: snapshot.content, context: context)
            }
        } catch {
            return nil
        }
        guard let latest, let result = Self.briefing(from: latest, context: context), result.points.count >= 2 else { return nil }
        return result
    }

    private static func briefing(from partial: BriefingDraft.PartiallyGenerated, context: BriefingContext) -> Briefing? {
        guard let headline = partial.headline, !headline.isEmpty else { return nil }
        let points = (partial.points ?? []).compactMap { point -> Briefing.Point? in
            guard let label = point.label, let text = point.text, !text.isEmpty else { return nil }
            return Briefing.Point(label: OnDeviceAI.clean(label), text: OnDeviceAI.clean(text))
        }
        return Briefing(headline: OnDeviceAI.clean(headline), points: points, watch: partial.watch.map(OnDeviceAI.clean), createdAt: .now, isWritten: true, language: context.language, stories: context.stories)
    }

    private func save(_ briefing: Briefing) {
        self.briefing = briefing
        UserDefaults.standard.set(try? JSONEncoder().encode(briefing), forKey: Self.storageKey)
    }
}

struct BriefingContext {
    let language: String
    let instructions: String
    let prompt: String
    let fallback: Briefing
    let stories: [Briefing.Story]

    init(news: NewsStore, desk: MarketDesk, watchlist: Watchlist, locale: Locale, now: Date = .now) {
        let language = locale.language.languageCode?.identifier ?? "da"
        let danish = language == "da"
        func text(_ value: String.LocalizationValue) -> String {
            String(localized: LocalizedStringResource(value, locale: locale))
        }
        func signed(_ percent: Double) -> String {
            MoveExplanation.signed(percent, locale: locale)
        }

        let hidden = UserDefaults.standard.string(forKey: NewsSource.hiddenKey) ?? ""
        let general = NewsItem.visible(news.items(for: .denmark), hiddenSources: hidden, hiddenTopics: "")
        let stock = NewsItem.visible(news.items(for: .denmark), hiddenSources: hidden, hiddenTopics: "", stocksOnly: true).filter { !$0.isHCA }
        var seen = Set<String>()
        let top = (NewsItem.topStories(general, count: 6) + NewsItem.topStories(stock, count: 4)).filter { seen.insert($0.id).inserted }
        let headlines = top.compactMap { item -> Headline? in
            if case .external(let headline) = item { return headline }
            return nil
        }
        let stories = headlines.map { Briefing.Story(source: $0.source, title: $0.title, url: $0.url, date: $0.date) }

        let index = desk.indexes.first { $0.symbol == "OMXC25" }?.priceData?.diff1dprc
        let liquid = desk.stocks.filter { ($0.priceData?.dailyTurnover ?? 0) >= 1_000_000 && $0.priceData?.diff1dPercentage != nil }
        let changes = desk.stocks.compactMap { $0.priceData?.diff1dPercentage }
        let up = changes.filter { $0 > 0 }.count
        let down = changes.filter { $0 < 0 }.count
        let gainers = liquid.sorted { ($0.priceData?.diff1dPercentage ?? 0) > ($1.priceData?.diff1dPercentage ?? 0) }.prefix(3)
        let losers = liquid.sorted { ($0.priceData?.diff1dPercentage ?? 0) < ($1.priceData?.diff1dPercentage ?? 0) }.prefix(3)
        func mover(_ stock: DanishStock) -> String {
            var line = "\(stock.title) \(signed(stock.priceData?.diff1dPercentage ?? 0))"
            if let reason = MoveExplanation.reason(for: stock, desk: desk, news: news) {
                line += " (\(String(localized: Self.resource(reason.text, locale: locale))))"
            }
            return line
        }
        let events = desk.dayEvents.clientsFirst.prefix(8).compactMap { event -> String? in
            guard let name = event.company?.name else { return nil }
            return "\(name): \(event.event.title(locale: locale))"
        }
        let posts = news.comments.items.filter { Calendar.current.isDate($0.createdAt, inSameDayAs: now) }.prefix(3).map(\.title)
        let stocks = MediaBarometer.stocks(desk.stocks)
        let followed = watchlist.companies.compactMap { company -> String? in
            guard let slug = company.slug, let stock = stocks[slug], let change = stock.priceData?.diff1dPercentage else { return nil }
            var line = "\(company.name) \(signed(change))"
            if let reason = MoveExplanation.reason(for: stock, desk: desk, news: news) {
                line += " (\(String(localized: Self.resource(reason.text, locale: locale))))"
            }
            return line
        }

        var lines: [String] = []
        lines.append(text("Time: \(now.formatted(.dateTime.weekday(.wide).day().month(.wide).year().hour().minute().locale(locale)))"))
        if let index {
            lines.append(text("C25 on the latest trading day: \(signed(index)). \(up) stocks up and \(down) down."))
        }
        if !gainers.isEmpty {
            lines.append(text("Biggest gains: \(gainers.map(mover).joined(separator: "; "))"))
        }
        if !losers.isEmpty {
            lines.append(text("Biggest falls: \(losers.map(mover).joined(separator: "; "))"))
        }
        if !headlines.isEmpty {
            lines.append(text("Top stories:"))
            for headline in headlines {
                let outlets = max(headline.outlets.count, 1)
                lines.append("- \(headline.source): \(headline.title)" + (outlets > 1 ? " " + text("(\(outlets) outlets)") : ""))
            }
        }
        if !events.isEmpty {
            lines.append(text("Reports and events today: \(events.joined(separator: "; "))"))
        }
        if !posts.isEmpty {
            lines.append(text("HC Andersen Capital today: \(posts.joined(separator: "; "))"))
        }
        if !followed.isEmpty {
            lines.append(text("The reader's stocks: \(followed.joined(separator: "; "))"))
        }

        self.language = language
        self.stories = stories
        self.prompt = lines.joined(separator: "\n") + "\n\n" + text("Write the briefing.")
        self.instructions = danish
            ? "Du skriver en kort briefing til en travl dansk investor i appen Investor news. Brug kun oplysningerne i data. Opfind ingen tal, navne, årsager eller begivenheder. Skriv kort, konkret og neutralt på dansk med danske decimaltegn. Begynd med det vigtigste for aktiemarkedet, og nævn læserens aktier, hvis der er nyt om dem. Brug ikke tankestreger."
            : "You write a short briefing for a busy investor in the Investor news app. Use only the information in the data. Do not invent numbers, names, causes or events. Write briefly, concretely and neutrally in English. Start with what matters most for the stock market, and mention the reader's stocks if there is news about them. Do not use dashes."

        var points: [Briefing.Point] = []
        if let index {
            points.append(Briefing.Point(label: text("The market"), text: text("C25 \(signed(index)) on the latest trading day. \(up) stocks up and \(down) down.")))
        }
        for headline in headlines.prefix(3) {
            points.append(Briefing.Point(label: headline.source, text: headline.title))
        }
        if !followed.isEmpty {
            points.append(Briefing.Point(label: text("Your stocks"), text: followed.prefix(3).joined(separator: ". ")))
        }
        if !events.isEmpty {
            points.append(Briefing.Point(label: text("Today"), text: events.prefix(3).joined(separator: ". ")))
        }
        self.fallback = Briefing(
            headline: headlines.first?.title ?? text("Today's market"),
            points: points,
            watch: nil,
            createdAt: now,
            isWritten: false,
            language: language,
            stories: stories
        )
    }

    private static func resource(_ resource: LocalizedStringResource, locale: Locale) -> LocalizedStringResource {
        var resource = resource
        resource.locale = locale
        return resource
    }
}

@Observable
final class BriefingSpeaker {
    static let shared = BriefingSpeaker()

    private(set) var isSpeaking = false
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let delegate = SpeechDelegate()

    init() {
        synthesizer.delegate = delegate
        delegate.onFinish = { [weak self] in
            self?.finish()
        }
    }

    func toggle(_ text: String, locale: Locale) {
        if isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            finish()
            return
        }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: locale.language.languageCode?.identifier == "da" ? "da-DK" : "en-GB")
        synthesizer.speak(utterance)
        isSpeaking = true
    }

    private func finish() {
        guard isSpeaking else { return }
        isSpeaking = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

private final class SpeechDelegate: NSObject, AVSpeechSynthesizerDelegate {
    var onFinish: (() -> Void)?

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.onFinish?()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.onFinish?()
        }
    }
}

struct BriefingCard: View {
    @State private var store = BriefingStore.shared
    @State private var speaker = BriefingSpeaker.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let shown = store.draft ?? store.briefing
        let isWorking = store.phase != .idle
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(Self.title(for: shown?.createdAt ?? .now))
                        .font(.title2.weight(.bold))
                    Text(verbatim: dateLine(shown?.createdAt ?? .now))
                        .font(.subheadline)
                        .opacity(0.75)
                }
                Spacer(minLength: 12)
                if shown?.isWritten == true || store.phase == .writing {
                    Image(systemName: "apple.intelligence")
                        .font(.title3)
                        .symbolEffect(.pulse, isActive: store.phase == .writing)
                        .accessibilityLabel(Text("Written by Apple Intelligence on your iPhone"))
                }
            }
            if let shown {
                VStack(alignment: .leading, spacing: 16) {
                    Text(verbatim: shown.headline)
                        .font(.title3.weight(.semibold))
                    ForEach(shown.points, id: \.self) { point in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: point.label)
                                .font(.caption.weight(.bold))
                                .opacity(0.7)
                            Text(verbatim: point.text)
                                .font(.subheadline)
                        }
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    if let watch = shown.watch, !watch.isEmpty {
                        Label {
                            Text(verbatim: watch)
                        } icon: {
                            Image(systemName: "eye")
                        }
                        .font(.subheadline.weight(.medium))
                    }
                }
                .animation(.smooth, value: shown)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(0..<4, id: \.self) { line in
                        RoundedRectangle(cornerRadius: 6)
                            .fill(.white.opacity(0.18))
                            .frame(height: 14)
                            .frame(maxWidth: line == 0 ? 220 : .infinity, alignment: .leading)
                    }
                }
                .phaseAnimator([0.5, 1]) { content, opacity in
                    content.opacity(opacity)
                }
            }
            if let note = store.note, !isWorking {
                Text(note)
                    .font(.caption)
                    .opacity(0.75)
            }
            HStack(spacing: 12) {
                if let briefing = store.briefing, !isWorking {
                    let listen: LocalizedStringKey = speaker.isSpeaking ? "Stop" : "Listen"
                    Button {
                        speaker.toggle(briefing.spoken, locale: locale)
                    } label: {
                        Label(listen, systemImage: speaker.isSpeaking ? "stop.fill" : "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .foregroundStyle(Color.accentColor)
                            .background(.white, in: .capsule)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
                if let briefing = store.briefing, !briefing.stories.isEmpty, !isWorking {
                    NavigationLink {
                        BriefingSourcesPage(stories: briefing.stories)
                    } label: {
                        HStack(spacing: 8) {
                            OutletLogos(names: Array(Set(briefing.stories.map(\.source))).sorted())
                            Text("Sources")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    store.start(locale: locale, force: true)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.16), in: .circle)
                        .rotationEffect(.degrees(isWorking ? 360 : 0))
                        .animation(isWorking ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: isWorking)
                }
                .buttonStyle(.plain)
                .disabled(isWorking)
                .accessibilityLabel(Text("New briefing"))
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color.accentColor, Color.accentColor.mix(with: .blue, by: 0.3)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: .rect(cornerRadius: 28)
        )
        .onAppear {
            store.start(locale: locale, force: false)
        }
    }

    static func title(for date: Date) -> LocalizedStringKey {
        let hour = Calendar.current.component(.hour, from: date)
        if hour < 12 {
            return "Morning briefing"
        }
        return hour < 17 ? "Midday briefing" : "Evening briefing"
    }

    private func dateLine(_ date: Date) -> String {
        let day = date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
        let time = date.formatted(.dateTime.hour().minute().locale(locale))
        return Browse.sentence(day, locale: locale) + ", " + time
    }
}

private struct BriefingSourcesPage: View {
    let stories: [Briefing.Story]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("The briefing is built from these stories and today's market data.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                DividedRows(items: stories) { story in
                    MentionRow(headline: story.headline)
                }
                .panel()
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Sources"))
    }
}
