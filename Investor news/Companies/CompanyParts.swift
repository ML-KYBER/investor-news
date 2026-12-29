import SwiftUI

enum CompanyFormat {
    static func price(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.precision(.fractionLength(abs(value) < 10 ? 2...4 : 2...2)).locale(locale))
    }

    static func money(_ value: Double, currency: String, locale: Locale) -> String {
        value.formatted(.currency(code: currency).precision(.fractionLength(2)).locale(locale))
    }

    static func compact(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.notation(.compactName).precision(.significantDigits(3)).locale(locale))
    }

    static func compactMoney(_ value: Double, currency: String, locale: Locale) -> String {
        value.formatted(.currency(code: currency).notation(.compactName).precision(.significantDigits(3)).locale(locale))
    }

    static func percent(_ value: Double, locale: Locale, digits: Int = 1, signed: Bool = false) -> String {
        let style = FloatingPointFormatStyle<Double>.Percent(locale: locale).precision(.fractionLength(digits))
        return (value / 100).formatted(signed ? style.sign(strategy: .always()) : style)
    }

    static func ratio(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(locale))
    }

    static func when(_ date: Date, locale: Locale) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return date.formatted(.dateTime.hour().minute().locale(locale))
        }
        if calendar.isDate(date, equalTo: .now, toGranularity: .year) {
            return date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
        }
        return date.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
    }
}

struct ChangePill: View {
    let percent: Double
    @Environment(\.locale) private var locale

    var body: some View {
        Text(verbatim: CompanyFormat.percent(percent, locale: locale, digits: 2, signed: true))
            .font(.subheadline.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(percent >= 0 ? Color.green : Color.red, in: .capsule)
    }
}

struct RangeBar: View {
    let low: Double
    let high: Double
    let value: Double

    var body: some View {
        let ratio = high > low ? min(max((value - low) / (high - low), 0), 1) : 0.5
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.quaternary)
                    .frame(height: 6)
                Circle()
                    .fill(Color.primary)
                    .frame(width: 12, height: 12)
                    .offset(x: ratio * max(proxy.size.width - 12, 0))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

struct RangeFigure: View {
    let low: Double
    let high: Double
    let value: Double
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RangeBar(low: low, high: high, value: value)
                .padding(.top, 10)
            HStack {
                Text(verbatim: CompanyFormat.price(low, locale: locale))
                Spacer(minLength: 4)
                Text(verbatim: CompanyFormat.price(high, locale: locale))
            }
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
    }
}

struct ReturnTile: View {
    let title: LocalizedStringKey
    let value: Double
    let scale: Double
    @Environment(\.locale) private var locale

    var body: some View {
        let tint: Color = value >= 0 ? .green : .red
        let strength = min(abs(value) / scale, 1)
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(verbatim: CompanyFormat.percent(value, locale: locale, signed: true))
                .font(.system(.title3, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.05 + 0.2 * strength), in: .rect(cornerRadius: 18))
        .card(cornerRadius: 18)
    }
}

struct CompanyContextHeader: View {
    let company: Company

    var body: some View {
        HStack(spacing: 10) {
            CompanyAvatar(company: company, size: 32)
            Text(verbatim: company.name)
                .font(.headline)
                .lineLimit(1)
            if company.isSample {
                DemoBadge()
            }
        }
        .padding(.horizontal, 4)
    }
}

struct CompanyToolTile: View {
    let title: LocalizedStringKey
    let symbol: String
    var detail: Text?
    var isAI = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 42, height: 42)
                    .background(.tint.opacity(0.12), in: .rect(cornerRadius: 12))
                Spacer(minLength: 0)
                if isAI {
                    Image(systemName: "apple.intelligence")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tint)
                        .accessibilityLabel(Text("Uses Apple Intelligence"))
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                (detail ?? Text(verbatim: " "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .contentShape(.rect)
    }
}

struct AgendaItem: Identifiable {
    let id: String
    let day: Date
    let title: String
    var detail: Text?

    static func items(for profile: CompanyProfile, locale: Locale, holding: Holding? = nil) -> [AgendaItem] {
        let meetings = profile.upcomingMeetings
        let meetingDays = meetings.compactMap(\.agmDate).map { Calendar.current.startOfDay(for: $0) }
        var items: [AgendaItem] = []
        for event in profile.upcomingEvents {
            guard let day = event.day else { continue }
            let isMeeting = event.type == "GENERAL_MEETING" || event.type == "EXTRAORDINARY_GENERAL_MEETING"
            if isMeeting && meetingDays.contains(Calendar.current.startOfDay(for: day)) { continue }
            var detail: Text?
            if event.isDividend, let amount = event.dividend, amount > 0 {
                let money = CompanyFormat.money(amount, currency: profile.currency, locale: locale)
                if let payment = event.payment {
                    detail = Text("\(money) per share, paid \(payment.formatted(.dateTime.day().month(.abbreviated).locale(locale)))")
                } else {
                    detail = Text("\(money) per share")
                }
                if let holding {
                    let payout = CompanyFormat.money(amount * holding.shares, currency: profile.currency, locale: locale)
                    let shares = holding.shares.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
                    let payoutText = Text("\(payout) for your \(shares) shares")
                    detail = detail.map { Text("\($0). \(payoutText)") } ?? payoutText
                }
            }
            items.append(AgendaItem(id: event.id, day: day, title: event.title(locale: locale), detail: detail))
        }
        for meeting in meetings {
            guard let date = meeting.agmDate else { continue }
            var kind: LocalizedStringResource = meeting.isExtra == true ? "Extraordinary general meeting" : "Annual general meeting"
            kind.locale = locale
            let place = meeting.locationCity.map { [meeting.locationVenue, $0].compactMap { $0 }.joined(separator: ", ") }
            let deadline = meeting.registrationDeadline.flatMap { $0 >= Calendar.current.startOfDay(for: .now) ? $0 : nil }
                .map { $0.formatted(.dateTime.day().month(.abbreviated).locale(locale)) }
            var detail: Text?
            switch (place, deadline) {
            case let (place?, deadline?): detail = Text("\(place), register by \(deadline)")
            case let (place?, nil): detail = Text(verbatim: place)
            case let (nil, deadline?): detail = Text("Register by \(deadline)")
            default: detail = nil
            }
            items.append(AgendaItem(id: "meeting-\(date.timeIntervalSince1970)", day: date, title: String(localized: kind), detail: detail))
        }
        return items.sorted { $0.day < $1.day }
    }
}

struct AgendaList: View {
    let items: [AgendaItem]
    let companyName: String
    @State private var adding: AgendaItem?

    var body: some View {
        DividedRows(items: items) { item in
            AgendaRow(item: item) {
                adding = item
            }
        }
        .panel()
        .sheet(item: $adding) { item in
            CalendarEventEditor(
                title: companyName + ": " + item.title,
                start: item.day,
                end: item.day,
                url: nil,
                notes: nil,
                isAllDay: true
            )
            .ignoresSafeArea()
        }
    }
}

private struct AgendaRow: View {
    let item: AgendaItem
    let add: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 14) {
            DateTile(date: item.day, showsMonth: true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: item.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Text(verbatim: Browse.day(item.day, locale: locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let detail = item.detail {
                    detail
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            Button(action: add) {
                Image(systemName: "calendar.badge.plus")
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel(Text("Add to calendar"))
        }
    }
}

struct OwnerBars: View {
    let owners: [CompanyProfile.Owner]
    @Environment(\.locale) private var locale

    var body: some View {
        let top = owners.compactMap(\.capitalPercent).max() ?? 1
        BarRows(items: owners) { owner in
            let capital = owner.capitalPercent ?? 0
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: owner.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if let votes = owner.votingPowerPercent, abs(votes - capital) >= 0.1 {
                        Text("Votes \(CompanyFormat.percent(votes, locale: locale))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Text(verbatim: CompanyFormat.percent(capital, locale: locale))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            .modifier(DataBar(ratio: top > 0 ? capital / top : 0, color: .accentColor))
        }
    }
}

struct NewsLine: View {
    let report: Report

    var body: some View {
        NavigationLink {
            ReportDetailView(report: report, showsImage: false)
        } label: {
            HStack(alignment: .top, spacing: 14) {
                DateTile(date: report.createdAt, showsMonth: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: report.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if let excerpt = Self.excerpt(report), !excerpt.isEmpty {
                        Text(verbatim: excerpt)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    static func excerpt(_ report: Report) -> String? {
        guard let html = report.htmlBody else { return nil }
        let text = String(html.prefix(1500)).htmlPlainText
        let paragraphs = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count > 40 }
        return paragraphs.first { $0 != report.title }
    }
}

struct CompanyAnnouncementLine: View {
    let announcement: Announcement
    var showsDay = true
    @Environment(\.locale) private var locale

    var body: some View {
        let report = announcement.report
        NavigationLink {
            ReportDetailView(report: report, showsImage: false)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: showsDay ? CompanyFormat.when(report.createdAt, locale: locale) : report.createdAt.formatted(.dateTime.hour().minute().locale(locale)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(verbatim: report.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                if let kind = announcement.kind {
                    KindTag(kind: kind)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
