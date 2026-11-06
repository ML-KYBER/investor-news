import SwiftUI

struct PresentationDetailView: View {
    @Environment(\.locale) private var locale
    @Environment(VideosyncAccount.self) private var account
    let presentation: Presentation
    @State private var isPlaying = false
    @State private var hasStarted: Bool
    @State private var event: VideosyncEvent?
    @State private var isRegistering = false
    @State private var isRegistered = false
    @State private var isAddingToCalendar = false
    @State private var hasReminder = false
    @State private var hasLoadedEvent = false

    init(presentation: Presentation) {
        self.presentation = presentation
        _hasStarted = State(initialValue: presentation.hasStarted)
        _isRegistered = State(initialValue: SignUps.shared.contains(presentation))
    }

    private var showsStatistics: Bool {
        account.isLoggedIn || (RestreamAccount.shared.isConnected && hasStarted)
    }

    private var hasActionIcons: Bool {
        (showsStatistics && event != nil) || !hasStarted || presentation.shareURL != nil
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

                if let text = presentation.htmlBody?.htmlPlainText, !text.isEmpty {
                    Text(text)
                }
            }
            .padding()
        }
        .background(Color(.canvas))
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
                if showsStatistics, let event {
                    NavigationLink {
                        StatisticsView(presentation: presentation, eventID: event.id, accountName: event.accountName)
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
        .sheet(isPresented: $isRegistering) {
            if let event {
                RegistrationView(event: event) {
                    SignUps.shared.add(presentation)
                    withAnimation(.smooth) {
                        isRegistered = true
                    }
                }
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
            PresentationPlayerView(presentation: presentation)
        }
    }

    @ViewBuilder
    private var header: some View {
        if hasStarted {
            Button {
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
                hasReminder = false
            } else {
                hasReminder = await Reminders.schedule(for: presentation, locale: locale)
            }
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
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 16))
            }
        }
    }
}
