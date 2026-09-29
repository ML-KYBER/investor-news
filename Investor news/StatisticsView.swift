import Charts
import SwiftUI

struct StatisticsView: View {
    let presentation: Presentation
    let eventID: String
    let accountName: String?
    @Environment(VideosyncAccount.self) private var account
    @Environment(\.locale) private var locale
    @State private var report: RegistrationReport?
    @State private var errorMessage: String?
    @State private var needsLogin = false
    @State private var isLoggingIn = false
    @State private var audience: LiveAudience?
    @State private var audienceStatus = AudienceStatus.loading
    @State private var exports: StatisticsExport.Files?
    private let restream = RestreamAccount.shared

    private enum AudienceStatus: Equatable {
        case loading
        case loaded
        case notFound
        case failed(String)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                StatisticsHeader(presentation: presentation)

                if presentation.hasStarted {
                    if report != nil || audience != nil {
                        AllSourcesSummary(report: report, audience: audience)
                    }
                    audienceSection
                }

                if let report {
                    StatisticsSummary(report: report, presentation: presentation, isInteractive: true)
                    RegistrantList(report: report)
                } else if needsLogin {
                    ContentUnavailableView {
                        Label("Log in to Videosync", systemImage: "person.crop.circle.badge.exclamationmark")
                    } description: {
                        if let errorMessage {
                            Text(errorMessage)
                        } else {
                            Text("Registrations come from HCA's Videosync account.")
                        }
                    } actions: {
                        Button(errorMessage == nil ? LocalizedStringKey("Log in") : LocalizedStringKey("Log in again")) {
                            isLoggingIn = true
                        }
                        .buttonStyle(.glassProminent)
                    }
                } else if let errorMessage {
                    ContentUnavailableView("Couldn't load", systemImage: "exclamationmark.triangle", description: Text(errorMessage))
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding()
        }
        .background(Color(.canvas))
        .navigationTitle("Statistics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let exports {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ShareLink(item: exports.pdf) {
                            Label("Report (PDF)", systemImage: "doc.richtext")
                        }
                        if let csv = exports.csv {
                            ShareLink(item: csv) {
                                Label("Registrations (CSV)", systemImage: "tablecells")
                            }
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Share")
                }
            }
        }
        .sheet(isPresented: $isLoggingIn) {
            VideosyncLoginView(accountName: accountName ?? VideosyncAccount.homeAccount)
        }
        .task(id: account.token) {
            await load()
            updateExports()
        }
        .task(id: restream.isConnected) {
            await loadAudience()
            updateExports()
        }
    }

    @ViewBuilder
    private var audienceSection: some View {
        if let audience {
            LiveAudienceSection(audience: audience, isInteractive: true)
        } else if !restream.isConnected {
            VStack(alignment: .leading, spacing: 6) {
                Label("Social media viewers", systemImage: "dot.radiowaves.left.and.right")
                    .font(.headline)
                Text("Connect Restream in Settings to add live viewers from YouTube, Facebook and X.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .panel()
        } else {
            switch audienceStatus {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .panel()
            case .notFound:
                Text("No Restream broadcast found around this presentation's start time.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .panel()
            case .failed(let message):
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .panel()
            case .loaded:
                EmptyView()
            }
        }
    }

    private func loadAudience() async {
        guard restream.isConnected, presentation.hasStarted else { return }
        audienceStatus = .loading
        do {
            let token = try await restream.validToken()
            audience = try await RestreamAPI.audience(for: presentation, token: token)
            audienceStatus = audience == nil ? .notFound : .loaded
        } catch is CancellationError {
        } catch let error as URLError where error.code == .cancelled {
        } catch {
            audienceStatus = .failed(error.localizedDescription)
        }
    }

    private func updateExports() {
        guard report != nil || audience != nil else { return }
        exports = try? StatisticsExport.files(for: report, audience: audience, presentation: presentation, locale: locale)
    }

    private func load() async {
        guard account.isLoggedIn else {
            needsLogin = true
            return
        }
        needsLogin = false
        errorMessage = nil
        do {
            let report: RegistrationReport
            do {
                report = try await VideosyncAdmin.registrations(eventID: eventID, token: try await account.validToken(for: accountName))
            } catch VideosyncAdminError.failed(let procedure, 401, let message) {
                guard await account.refresh() else {
                    throw VideosyncAdminError.failed(procedure: procedure, status: 401, message: message)
                }
                report = try await VideosyncAdmin.registrations(eventID: eventID, token: try await account.validToken(for: accountName))
            }
            self.report = report
        } catch VideosyncAdminError.unauthorized {
            needsLogin = true
        } catch let error as VideosyncAdminError {
            errorMessage = [error.localizedDescription, account.summary].compactMap { $0 }.joined(separator: "\n")
            if case .failed(_, let status, _) = error, status != 401 && status != 403 {
                return
            }
            needsLogin = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct StatisticsSummary: View {
    let report: RegistrationReport
    let presentation: Presentation
    var isInteractive = false
    @Environment(\.locale) private var locale
    @State private var selectedDay: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("Registrations")
                .font(.title3.weight(.bold))

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                StatTile(value: report.registrants.count.formatted(.number.locale(locale)), label: "Registrations")
                StatTile(value: report.attendanceRate.formatted(.percent.precision(.fractionLength(0)).locale(locale)), label: "Attended")
                StatTile(value: report.watchedLive.formatted(.number.locale(locale)), label: "Watched live")
                StatTile(value: report.watchedRecording.formatted(.number.locale(locale)), label: "Watched recording")
            }

            if report.perDay.count > 1 {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Registrations per day")
                        .font(.headline)
                    Chart(report.perDay) { day in
                        BarMark(
                            x: .value("Day", day.day, unit: .day),
                            y: .value("Registrations", day.count)
                        )
                        .foregroundStyle(Color.accentColor)
                        .cornerRadius(4)
                        if isInteractive, let selectedDay, Calendar.current.isDate(selectedDay, inSameDayAs: day.day) {
                            RuleMark(x: .value("Day", day.day, unit: .day))
                                .foregroundStyle(.secondary.opacity(0.3))
                                .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                                    VStack(spacing: 2) {
                                        Text(day.count.formatted(.number.locale(locale)))
                                            .font(.headline)
                                        Text(day.day.formatted(.dateTime.day().month(.abbreviated).locale(locale)))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(8)
                                    .background(.regularMaterial, in: .rect(cornerRadius: 8))
                                }
                        }
                    }
                    .chartXSelection(value: $selectedDay)
                    .chartYAxis {
                        AxisMarks(position: .leading) { _ in
                            AxisGridLine().foregroundStyle(.secondary.opacity(0.2))
                            AxisValueLabel()
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                            AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(locale))
                        }
                    }
                    .frame(height: 200)
                }
            }

            if !report.companies.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Companies")
                        .font(.headline)
                    ForEach(report.companies.prefix(10), id: \.name) { company in
                        HStack {
                            Text(company.name)
                            Spacer()
                            Text(company.count.formatted(.number.locale(locale)))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                        Divider()
                    }
                }
            }
        }
    }
}

struct StatTile: View {
    let value: String
    let label: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.title.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 16))
    }
}

private struct RegistrantList: View {
    let report: RegistrationReport
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Registrants")
                .font(.headline)
            if report.registrants.isEmpty {
                Text("No registrations yet")
                    .foregroundStyle(.secondary)
            }
            ForEach(report.registrants) { registrant in
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(report.name(of: registrant))
                            .font(.subheadline.weight(.semibold))
                        if let detail = [report.companyTitle, report.emailTitle].compactMap({ $0.flatMap { registrant.answers[$0] } }).first(where: { !$0.isEmpty }) {
                            Text(detail)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        if registrant.watchedLive {
                            Tag(title: "Live")
                        }
                        if registrant.watchedRecording {
                            Tag(title: "Recording")
                        }
                    }
                }
                Divider()
            }
        }
    }
}

private struct Tag: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(.quaternary, in: .capsule)
    }
}

enum StatisticsExport {
    struct Files {
        let pdf: URL
        let csv: URL?
    }

    static func files(for report: RegistrationReport?, audience: LiveAudience?, presentation: Presentation, locale: Locale) throws -> Files {
        let base = presentation.title
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .prefix(6)
            .joined(separator: "-")
        let directory = FileManager.default.temporaryDirectory
        let pdf = directory.appendingPathComponent(base + ".pdf")
        let csv = directory.appendingPathComponent(base + ".csv")
        try writePDF(report: report, audience: audience, presentation: presentation, locale: locale, to: pdf)
        guard let report else { return Files(pdf: pdf, csv: nil) }
        try Data(csvText(report: report, locale: locale).utf8).write(to: csv)
        return Files(pdf: pdf, csv: csv)
    }

    private static func writePDF(report: RegistrationReport?, audience: LiveAudience?, presentation: Presentation, locale: Locale, to url: URL) throws {
        let content = VStack(alignment: .leading, spacing: 24) {
            Text(verbatim: "HC Andersen Capital")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            StatisticsHeader(presentation: presentation)
            if presentation.hasStarted {
                AllSourcesSummary(report: report, audience: audience)
            }
            if let audience {
                LiveAudienceSection(audience: audience)
            }
            if let report {
                StatisticsSummary(report: report, presentation: presentation)
            }
        }
        .padding(40)
        .frame(width: 595)
        .background(.white)
        .environment(\.colorScheme, .light)
        .environment(\.locale, locale)

        let renderer = ImageRenderer(content: content)
        var failed = false
        renderer.render { size, render in
            var box = CGRect(origin: .zero, size: size)
            guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else {
                failed = true
                return
            }
            context.beginPDFPage(nil)
            render(context)
            context.endPDFPage()
            context.closePDF()
        }
        if failed {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    private static func csvText(report: RegistrationReport, locale: Locale) -> String {
        func escape(_ value: String) -> String {
            "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let yes = String(localized: LocalizedStringResource("Yes", locale: locale))
        let header = report.fieldTitles + [
            String(localized: LocalizedStringResource("Registered at", locale: locale)),
            String(localized: LocalizedStringResource("Watched live", locale: locale)),
            String(localized: LocalizedStringResource("Watched recording", locale: locale)),
        ]
        let rows = report.registrants.map { registrant in
            report.fieldTitles.map { registrant.answers[$0] ?? "" } + [
                registrant.registeredAt?.formatted(.dateTime.day().month().year().hour().minute().locale(locale)) ?? "",
                registrant.watchedLive ? yes : "",
                registrant.watchedRecording ? yes : "",
            ]
        }
        return "\u{FEFF}" + ([header] + rows).map { $0.map(escape).joined(separator: ";") }.joined(separator: "\n")
    }
}
