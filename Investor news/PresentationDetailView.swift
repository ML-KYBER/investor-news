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
    @State private var showsActions = false

    init(presentation: Presentation) {
        self.presentation = presentation
        _hasStarted = State(initialValue: presentation.hasStarted)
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
            if showsActions {
                if account.isLoggedIn || (RestreamAccount.shared.isConnected && hasStarted), let event {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            StatisticsView(presentation: presentation, eventID: event.id, accountName: event.accountName)
                        } label: {
                            Image(systemName: "chart.bar.xaxis")
                        }
                        .accessibilityLabel("Statistics")
                    }
                    if hasStarted || event.registration != nil {
                        ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    }
                }
                if !hasStarted, event?.registration != nil {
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
            isRegistered = SignUps.shared.contains(presentation)
            hasReminder = await Reminders.isScheduled(for: presentation)
            guard let url = presentation.videoEmbedUrl,
                  let event = try? await Videosync.event(from: url)
            else { return }
            withAnimation(.smooth) {
                self.event = event
                if RegisteredEvents.contains(event.id) {
                    SignUps.shared.add(presentation)
                    isRegistered = true
                }
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.smooth) {
                showsActions = true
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
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Starts in")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Countdown(remaining: remaining)
            }

            HStack(spacing: 12) {
                Button {
                    isAddingToCalendar = true
                } label: {
                    ActionLabel(title: "Calendar", systemImage: "calendar.badge.plus")
                }
                Button {
                    toggleReminder()
                } label: {
                    ActionLabel(title: hasReminder ? "Reminder set" : "Remind me", systemImage: hasReminder ? "bell.fill" : "bell")
                }
                if let url = presentation.shareURL {
                    ShareLink(item: url) {
                        ActionLabel(title: "Share", systemImage: "square.and.arrow.up")
                    }
                }
            }
            .buttonStyle(.glass)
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

private struct ActionLabel: View {
    let title: LocalizedStringKey
    let systemImage: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.title3)
            Text(title)
                .font(.caption.weight(.medium))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }
}
