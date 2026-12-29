import SwiftUI

struct PresentationDetailView: View {
    @Environment(\.locale) private var locale
    let presentation: Presentation
    @State private var isPlaying = false
    @State private var playFrom: Double?
    @State private var hasStarted: Bool
    @State private var event: VideosyncEvent?
    @State private var isRegistering = false
    @State private var isRegistered = false
    @State private var isAddingToCalendar = false
    @State private var hasReminder = false
    @State private var hasLoadedEvent = false
    @State private var notice: ReminderNotice?
    @State private var isShowingNotificationsOff = false
    @State private var transcript: Transcript?

    init(presentation: Presentation) {
        self.presentation = presentation
        _hasStarted = State(initialValue: presentation.hasStarted)
        _isRegistered = State(initialValue: SignUps.shared.contains(presentation))
    }

    private var hasActionIcons: Bool {
        event != nil || !hasStarted || presentation.shareURL != nil
    }

    private var offersSignUp: Bool {
        if let event {
            return event.registration != nil
        }
        return presentation.videoEmbedUrl != nil && !hasLoadedEvent
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        if presentation.isLive == true {
                            LiveBadge()
                        } else if SignUps.shared.isUpcoming(presentation) {
                            SignedUpBadge()
                        }
                        Text(presentation.liveTime.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute().locale(locale)))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if presentation.isSample {
                            DemoBadge()
                        }
                    }
                    Text(presentation.title)
                        .font(.title2.weight(.semibold))
                }

                CompanyChips(companies: presentation.companies ?? [])

                if !hasStarted {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        waitingRoom(remaining: presentation.liveTime.timeIntervalSince(context.date))
                    }
                }

                if let transcript, !transcript.text.isEmpty {
                    TranscriptCard(presentation: presentation, transcript: transcript)
                }

                if let slides = event?.recording?.slides, slides.contains(where: { $0.title != nil }) {
                    chapters(slides)
                }

                if let text = presentation.htmlBody?.htmlPlainText, !text.isEmpty {
                    Text(text)
                }
            }
            .padding()
        }
        .background(Color(.canvas))
        .overlay(alignment: .top) {
            if let notice {
                ReminderToast(notice: notice)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .task(id: notice) {
            guard notice != nil else { return }
            try? await Task.sleep(for: .seconds(3.5))
            if !Task.isCancelled {
                withAnimation(.snappy) {
                    notice = nil
                }
            }
        }
        .alert("Notifications are off", isPresented: $isShowingNotificationsOff) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Turn on notifications for the app in Settings to get reminders.")
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !hasStarted, offersSignUp {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isRegistering = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isRegistered ? "checkmark" : "person.badge.plus")
                            Text(isRegistered ? LocalizedStringKey("Signed up") : LocalizedStringKey("Sign up"))
                        }
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(isRegistered)
                }
            }
            if hasStarted {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        playFrom = nil
                        isPlaying = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                            Text(presentation.isLiveOrUpcoming ? LocalizedStringKey("Watch live") : LocalizedStringKey("Play"))
                        }
                    }
                    .buttonStyle(.glassProminent)
                }
            }
            if (hasStarted || offersSignUp) && hasActionIcons {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let event {
                    NavigationLink {
                        StatisticsView(presentation: presentation, eventID: event.id)
                    } label: {
                        Image(systemName: "chart.bar.xaxis")
                    }
                    .accessibilityLabel("Statistics")
                }
                if !hasStarted {
                    Button {
                        isAddingToCalendar = true
                    } label: {
                        Image(systemName: "calendar.badge.plus")
                    }
                    .accessibilityLabel("Calendar")
                    Button {
                        toggleReminder()
                    } label: {
                        Image(systemName: hasReminder ? "bell.fill" : "bell")
                    }
                    .accessibilityLabel(hasReminder ? LocalizedStringKey("Reminder set") : LocalizedStringKey("Remind me"))
                }
                if let url = presentation.shareURL {
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Share")
                }
            }
        }
        .task(id: hasStarted) {
            guard !hasStarted else { return }
            try? await Task.sleep(for: .seconds(max(0, presentation.liveTime.timeIntervalSinceNow)))
            if !Task.isCancelled {
                withAnimation(.smooth) {
                    hasStarted = true
                }
            }
        }
        .task {
            await Reminders.reconcile(presentation, locale: locale)
            hasReminder = await Reminders.isScheduled(for: presentation)
            guard let url = presentation.videoEmbedUrl else { return }
            let loaded = try? await Videosync.event(from: url)
            withAnimation(.smooth) {
                hasLoadedEvent = true
                guard let loaded else { return }
                event = loaded
                if RegisteredEvents.contains(loaded.id) {
                    SignUps.shared.add(presentation)
                    isRegistered = true
                }
            }
        }
        .onAppear {
            RadarInbox.shared.markRead([RadarEvent.contentKey(presentation.id)])
        }
        .task(id: presentation.id) {
            guard presentation.hasStarted, transcript == nil else { return }
            transcript = try? await InderesAPI.transcript(id: presentation.id)
        }
        .sheet(isPresented: $isRegistering) {
            if let event, event.registration != nil {
                RegistrationView(event: event) {
                    SignUps.shared.add(presentation)
                    withAnimation(.smooth) {
                        isRegistered = true
                    }
                }
            } else if hasLoadedEvent {
                ContentUnavailableView {
                    Label("Sign-up isn't available here", systemImage: "person.badge.plus")
                } actions: {
                    if let url = presentation.videoEmbedUrl {
                        Link("Open event page", destination: Videosync.eventPage(url))
                    } else if let url = presentation.shareURL {
                        Link("Sign up on inderes.dk", destination: url)
                    }
                }
                .presentationDetents([.medium])
            } else {
                ProgressView()
                    .presentationDetents([.medium])
            }
        }
        .sheet(isPresented: $isAddingToCalendar) {
            CalendarEventEditor(
                title: presentation.title,
                start: presentation.liveTime,
                end: presentation.liveTime.addingTimeInterval(event?.duration ?? 3600),
                url: presentation.shareURL,
                notes: presentation.htmlBody?.htmlPlainText
            )
            .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $isPlaying) {
            PresentationPlayerView(presentation: presentation, startTime: playFrom)
        }
    }

    private func chapters(_ slides: [Recording.Slide]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Chapters")
                .font(.headline)
            ForEach(slides, id: \.time) { slide in
                Button {
                    playFrom = slide.time
                    isPlaying = true
                } label: {
                    HStack(spacing: 12) {
                        ContentImage(url: slide.thumbnailURL)
                            .frame(width: 72, height: 40.5)
                            .clipShape(.rect(cornerRadius: 6))
                        Text(verbatim: slide.title ?? "")
                            .font(.subheadline.weight(.semibold))
                        Spacer(minLength: 8)
                        Text(verbatim: TranscriptAnalysis.clock(slide.time))
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .panel()
    }

    @ViewBuilder
    private var header: some View {
        if hasStarted {
            Button {
                playFrom = nil
                isPlaying = true
            } label: {
                ContentImage(url: presentation.imgUrl)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 12))
                    .overlay {
                        Image(systemName: "play.fill")
                            .font(.title)
                            .foregroundStyle(.white)
                            .padding(22)
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
            }
            .buttonStyle(.plain)
        } else {
            ContentImage(url: presentation.imgUrl)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
        }
    }

    private func waitingRoom(remaining: TimeInterval) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Starts in")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Countdown(remaining: remaining)
        }
    }

    private func toggleReminder() {
        Task {
            if hasReminder {
                Reminders.cancel(for: presentation)
                withAnimation(.snappy) {
                    hasReminder = false
                    notice = .removed
                }
                return
            }
            switch await Reminders.schedule(for: presentation, locale: locale) {
            case .scheduled(let date, let beforeStart):
                withAnimation(.snappy) {
                    hasReminder = true
                    notice = .set(date, beforeStart: beforeStart)
                }
            case .denied:
                isShowingNotificationsOff = true
            case .tooLate:
                withAnimation(.snappy) {
                    notice = .tooLate
                }
            case .failed:
                break
            }
        }
    }
}

private enum ReminderNotice: Equatable {
    case set(Date, beforeStart: Bool)
    case removed
    case tooLate
}

private struct ReminderToast: View {
    let notice: ReminderNotice
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(.tint, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.subheadline.weight(.semibold))
                if let detail {
                    detail
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var symbol: String {
        switch notice {
        case .set: "bell.badge.fill"
        case .removed: "bell.slash.fill"
        case .tooLate: "clock.fill"
        }
    }

    private var title: Text {
        switch notice {
        case .set: Text("Reminder set")
        case .removed: Text("Reminder removed")
        case .tooLate: Text("Starting any moment")
        }
    }

    private var detail: Text? {
        switch notice {
        case .set(let date, let beforeStart):
            let time = date.formatted(.dateTime.hour().minute().locale(locale))
            return beforeStart ? Text("You'll get a notification at \(time), 5 minutes before the start.") : Text("You'll get a notification at \(time), when it starts.")
        case .removed:
            return Text("You won't get a notification for this presentation.")
        case .tooLate:
            return nil
        }
    }
}

private struct Countdown: View {
    let remaining: TimeInterval

    var body: some View {
        let total = max(0, Int(remaining))
        let units: [(value: Int, label: LocalizedStringKey)] = [
            (total / 86_400, "Days"),
            (total % 86_400 / 3_600, "Hours"),
            (total % 3_600 / 60, "Minutes"),
            (total % 60, "Seconds"),
        ]
        HStack(spacing: 10) {
            ForEach(units.indices, id: \.self) { index in
                VStack(spacing: 4) {
                    Text(String(format: "%02d", units[index].value))
                        .font(.title.weight(.semibold))
                        .monospacedDigit()
                    Text(units[index].label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 16))
            }
        }
    }
}
