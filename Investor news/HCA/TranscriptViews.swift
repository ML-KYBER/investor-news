import SwiftUI

struct TranscriptsTool: View {
    let company: Company
    @State private var hits: [TranscriptHit] = []
    @State private var hasLoaded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CompanyContextHeader(company: company)
                if hits.isEmpty {
                    if hasLoaded {
                        ContentUnavailableView("No transcripts yet", systemImage: "text.quote", description: Text("Inderes transcribes webcasts a day or two after they end. The company's next presentation will show up here."))
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 160)
                    }
                } else {
                    VStack(spacing: 14) {
                        ForEach(Array(hits.enumerated()), id: \.element.id) { index, hit in
                            if index > 0 {
                                Divider()
                            }
                            TranscriptRow(hit: hit, previous: index + 1 < hits.count ? hits[index + 1].presentation : nil, showsCompany: false)
                        }
                    }
                    .panel()
                    Text(company.isSample ? "The call and its transcript were written for this demo. Quotes are copied from the text; the tone and expectations are read from it on your iPhone." : "Transcripts by Inderes, machine written. Summaries, quotes and tone are written on your iPhone and checked against the text.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Transcripts"))
        .task {
            guard !hasLoaded, let slug = company.slug else { return }
            if let id = try? await InderesAPI.companyID(slug: slug) {
                hits = (try? await InderesAPI.transcripts(companyID: id)) ?? []
            }
            hasLoaded = true
        }
    }
}

struct TranscriptsPage: View {
    @State private var latest: [TranscriptHit] = []
    @State private var results: [TranscriptHit] = []
    @State private var query = ""
    @State private var hasLoaded = false
    @State private var isSearching = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search all transcripts", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit {
                            Task {
                                await search()
                            }
                        }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            results = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Color(.secondarySystemGroupedBackground), in: .capsule)
                if isSearching {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else if !query.isEmpty, !results.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Matches")
                        VStack(spacing: 14) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, hit in
                                if index > 0 {
                                    Divider()
                                }
                                TranscriptRow(hit: hit, previous: nil, showsCompany: true)
                            }
                        }
                        .panel()
                    }
                } else if !query.isEmpty, hasLoaded {
                    Text("No transcript mentions that.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                if !latest.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Latest transcripts")
                        VStack(spacing: 14) {
                            ForEach(Array(latest.enumerated()), id: \.element.id) { index, hit in
                                if index > 0 {
                                    Divider()
                                }
                                TranscriptRow(hit: hit, previous: nil, showsCompany: true)
                            }
                        }
                        .panel()
                    }
                } else if !hasLoaded {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 160)
                }
                Text("Danish webcasts transcribed by Inderes. Search finds the sentence inside the call.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Transcripts"))
        .task {
            guard !hasLoaded else { return }
            latest = ((try? await InderesAPI.transcripts()) ?? []).filter { $0.presentation.videoEmbedUrl != nil }
            hasLoaded = true
        }
    }

    private func search() async {
        let term = query.trimmingCharacters(in: .whitespaces)
        guard term.count >= 2 else { return }
        isSearching = true
        results = (try? await InderesAPI.transcripts(search: term)) ?? []
        isSearching = false
    }
}

struct TranscriptRow: View {
    let hit: TranscriptHit
    let previous: Presentation?
    let showsCompany: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            TranscriptDetail(presentation: hit.presentation, previous: previous)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                if showsCompany, let company = hit.presentation.company {
                    CompanyAvatar(company: company, size: 40)
                } else {
                    Image(systemName: "text.quote")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.tint)
                        .frame(width: 40, height: 40)
                        .background(.tint.opacity(0.12), in: .rect(cornerRadius: 10))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: hit.presentation.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(verbatim: Browse.day(hit.presentation.liveTime, locale: locale))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(Array(hit.highlights.prefix(2).enumerated()), id: \.offset) { _, highlight in
                        Text(Self.attributed(highlight))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private static func attributed(_ highlight: String) -> AttributedString {
        var text = highlight.replacingOccurrences(of: "<span class=\"search-hl\">", with: "**").replacingOccurrences(of: "</span>", with: "**")
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        return (try? AttributedString(markdown: text, options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
}

struct TranscriptDetail: View {
    let presentation: Presentation
    let previous: Presentation?
    @State private var transcript: Transcript?
    @State private var insight: TranscriptInsight?
    @State private var previousTone: String?
    @State private var isWriting = false
    @State private var writingStep = 0
    @State private var hasLoaded = false
    @State private var query = ""
    @State private var playFrom: Double?
    @State private var isPlaying = false
    @Environment(\.locale) private var locale

    init(presentation: Presentation, previous: Presentation?, transcript: Transcript? = nil) {
        self.presentation = presentation
        self.previous = previous
        _transcript = State(initialValue: transcript)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    if let company = presentation.company {
                        CompanyContextHeader(company: company)
                    }
                    Text(verbatim: presentation.title)
                        .font(.title3.weight(.bold))
                    HStack(spacing: 8) {
                        Text(verbatim: Browse.day(presentation.liveTime, locale: locale))
                        if let transcript {
                            Text("\(transcript.minutes) minutes")
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    if let transcript, !transcript.names.isEmpty {
                        Text(verbatim: transcript.names.prefix(4).joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 4)
                HStack(spacing: 10) {
                    Button {
                        playFrom = nil
                        isPlaying = true
                    } label: {
                        Label("Play", systemImage: "play.fill")
                            .font(.body.weight(.semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    if let transcript {
                        NavigationLink {
                            TranscriptPage(presentation: presentation, transcript: transcript)
                        } label: {
                            Label("Full text", systemImage: "text.quote")
                                .font(.body.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                    }
                }
                if let transcript {
                    SummaryCard(id: "transcript-" + presentation.id, title: presentation.title, text: transcript.text, heading: "The call in short")
                    if let insight {
                        if let tone = insight.tone {
                            ToneCard(tone: tone, reason: insight.toneReason, previous: previousTone)
                        }
                        if !insight.guidance.isEmpty {
                            section("Expectations", symbol: "scope") {
                                ForEach(Array(insight.guidance.enumerated()), id: \.offset) { _, line in
                                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                                        Text(verbatim: line.metric)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .frame(width: 96, alignment: .leading)
                                        Text(verbatim: line.figure)
                                            .font(.subheadline.weight(.semibold))
                                        Spacer(minLength: 0)
                                        statusTag(line.status)
                                    }
                                }
                            }
                        }
                        if !insight.quotes.isEmpty {
                            section("Key quotes", symbol: "quote.opening") {
                                ForEach(insight.quotes) { quote in
                                    QuoteRow(quote: quote) {
                                        if let start = quote.start {
                                            playFrom = start
                                            isPlaying = true
                                        }
                                    }
                                }
                            }
                        }
                        if !insight.exchanges.isEmpty {
                            section("Questions and answers", symbol: "bubble.left.and.bubble.right") {
                                ForEach(insight.exchanges) { exchange in
                                    ExchangeRow(exchange: exchange) {
                                        playFrom = exchange.start
                                        isPlaying = true
                                    }
                                }
                            }
                        }
                    }
                    if isWriting {
                        AIProgress(step: writingStep, steps: 3, label: "Reading the call", pace: 10)
                            .font(.subheadline)
                            .padding(.horizontal, 4)
                    }
                    searchSection(transcript)
                    Text(presentation.isSample ? "The call and its transcript were written for this demo. Quotes are copied from the text; the tone and expectations are read from it on your iPhone." : "Transcript by Inderes, machine written and possibly with errors. Quotes are copied from the text; the tone and expectations are read from it on your iPhone. Check the recording before you act on it.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                } else if hasLoaded {
                    ContentUnavailableView("No transcript yet", systemImage: "text.quote", description: Text("Inderes transcribes webcasts a day or two after they end."))
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 160)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Transcript"))
        .fullScreenCover(isPresented: $isPlaying) {
            PresentationPlayerView(presentation: presentation, startTime: playFrom)
        }
        .task {
            guard !hasLoaded else { return }
            if transcript == nil {
                transcript = try? await InderesAPI.transcript(id: presentation.id)
            }
            hasLoaded = true
            guard let transcript, !transcript.segments.isEmpty else { return }
            if let cached = TranscriptAnalysis.cached(presentation.id, locale: locale) {
                insight = cached
            } else {
                isWriting = true
                writingStep = 0
                insight = await TranscriptAnalysis.insight(for: presentation, transcript: transcript, locale: locale) { partial in
                    insight = partial
                    writingStep += 1
                }
                isWriting = false
            }
            var previous = self.previous
            if previous == nil {
                previous = await Self.previousCall(before: presentation)
            }
            if let previous {
                if let cached = TranscriptAnalysis.cached(previous.id, locale: locale) {
                    previousTone = cached.tone
                } else if let older = try? await InderesAPI.transcript(id: previous.id), !older.segments.isEmpty {
                    previousTone = await TranscriptAnalysis.insight(for: previous, transcript: older, locale: locale).tone
                }
            }
        }
    }

    private static func previousCall(before presentation: Presentation) async -> Presentation? {
        guard let slug = presentation.company?.slug, let id = try? await InderesAPI.companyID(slug: slug) else { return nil }
        let calls = (try? await InderesAPI.transcripts(companyID: id, first: 20)) ?? []
        return calls.map(\.presentation).filter { $0.liveTime < presentation.liveTime }.max { $0.liveTime < $1.liveTime }
    }

    private func section<Content: View>(_ title: LocalizedStringKey, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .foregroundStyle(.tint)
                Text(title)
                    .font(.title3.weight(.bold))
            }
            .padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 14) {
                content()
            }
            .panel()
        }
    }

    private func statusTag(_ status: String) -> some View {
        let title: LocalizedStringKey = switch status {
        case "raised": "raised"
        case "lowered": "lowered"
        case "kept": "kept"
        default: "new"
        }
        let tint: Color = switch status {
        case "raised": .green
        case "lowered": .red
        default: .secondary
        }
        return Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.12), in: .capsule)
    }

    @ViewBuilder
    private func searchSection(_ transcript: Transcript) -> some View {
        let term = query.trimmingCharacters(in: .whitespaces)
        let hits = term.count >= 2 ? transcript.segments.flatMap { segment in
            segment.sentences.filter { $0.text.localizedCaseInsensitiveContains(term) }.map { (sentence: $0, speaker: transcript.name(of: segment)) }
        } : []
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.tint)
                Text("Search the call")
                    .font(.title3.weight(.bold))
            }
            .padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 14) {
                TextField("A word or a number", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(.canvas), in: .capsule)
                if term.count >= 2 {
                    if hits.isEmpty {
                        Text("Not mentioned in the call.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(hits.prefix(12).enumerated()), id: \.offset) { index, hit in
                            if index > 0 {
                                Divider()
                            }
                            Button {
                                playFrom = hit.sentence.start
                                isPlaying = true
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Text(verbatim: TranscriptAnalysis.clock(hit.sentence.start))
                                        .font(.caption.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(.tint)
                                        .frame(width: 44, alignment: .leading)
                                    VStack(alignment: .leading, spacing: 2) {
                                        if let speaker = hit.speaker {
                                            Text(verbatim: speaker)
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(verbatim: hit.sentence.text)
                                            .font(.subheadline)
                                            .multilineTextAlignment(.leading)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                        if hits.count > 12 {
                            Text("\(hits.count) mentions, the first 12 shown.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .panel()
        }
    }
}

private struct ToneCard: View {
    let tone: String
    let reason: String?
    let previous: String?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.12), in: .circle)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("Tone")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Image(systemName: "apple.intelligence")
                        .font(.caption2)
                        .foregroundStyle(.tint)
                }
                Text(title(tone))
                    .font(.headline)
                if let reason, !reason.isEmpty {
                    Text(verbatim: reason)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let previous, previous != tone {
                    Text("Last call: \(Text(title(previous)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if previous != nil {
                    Text("Same tone as the last call.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .panel()
    }

    private var symbol: String {
        switch tone {
        case "confident": "arrow.up.right.circle.fill"
        case "cautious": "exclamationmark.triangle.fill"
        default: "minus.circle.fill"
        }
    }

    private var tint: Color {
        switch tone {
        case "confident": .green
        case "cautious": .orange
        default: .secondary
        }
    }

    private func title(_ tone: String) -> LocalizedStringKey {
        switch tone {
        case "confident": "Confident"
        case "cautious": "Cautious"
        default: "Neutral"
        }
    }
}

private struct QuoteRow: View {
    let quote: TranscriptInsight.Quote
    let play: () -> Void

    var body: some View {
        Button(action: play) {
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(.tint)
                    .frame(width: 3)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: "\u{201C}" + quote.text + "\u{201D}")
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 6) {
                        if let speaker = quote.speaker {
                            Text(verbatim: speaker)
                        }
                        if let start = quote.start {
                            Text(verbatim: TranscriptAnalysis.clock(start))
                                .monospacedDigit()
                            Image(systemName: "play.circle")
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
                }
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(quote.start == nil)
    }
}

private struct ExchangeRow: View {
    let exchange: TranscriptInsight.Exchange
    let play: () -> Void
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy) {
                    isOpen.toggle()
                }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "questionmark.circle.fill")
                        .foregroundStyle(.tint)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        if let asker = exchange.asker {
                            Text(verbatim: asker)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        Text(verbatim: exchange.question)
                            .font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.leading)
                            .lineLimit(isOpen ? nil : 2)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if isOpen {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "arrow.turn.down.right")
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 4) {
                        if let answerer = exchange.answerer {
                            Text(verbatim: answerer)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        Text(verbatim: exchange.answer)
                            .font(.subheadline)
                        Button(action: play) {
                            Label(TranscriptAnalysis.clock(exchange.start), systemImage: "play.circle")
                                .font(.caption.weight(.semibold))
                        }
                    }
                }
            }
        }
    }
}
