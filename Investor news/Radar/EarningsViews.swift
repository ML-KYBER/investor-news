import Charts
import SwiftUI

struct EarningsPanel: View {
    let section: Briefing.Section
    @State private var earnings = EarningsStore.shared

    var body: some View {
        let slugs = section.facts.compactMap(\.slug).uniqued()
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(slugs.enumerated()), id: \.element) { index, slug in
                if index > 0 {
                    Divider()
                }
                if let report = earnings.report(for: slug) {
                    EarningsCard(report: report)
                } else if let ref = section.facts.first(where: { $0.slug == slug }) {
                    FactLine(ref: ref)
                }
            }
        }
        .panel()
    }
}

struct EarningsCard: View {
    let report: EarningsReport
    var showsCompany = true
    @State private var earnings = EarningsStore.shared
    @State private var desk = MarketDesk.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let phase = report.phase() ?? .preview
        VStack(alignment: .leading, spacing: 12) {
            header(phase)
            if phase == .scorecard {
                scorecard
            } else {
                preview
            }
        }
    }

    private func header(_ phase: EarningsReport.Phase) -> some View {
        let subtitle: String = {
            let period = report.period ?? ""
            switch phase {
            case .preview:
                guard let date = report.nextDate else { return period }
                let day = Calendar.current.isDateInToday(date) ? String(localized: "today", locale: locale) : (Calendar.current.isDateInTomorrow(date) ? String(localized: "tomorrow", locale: locale) : date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)))
                return String(localized: "\(period), reports \(day)", locale: locale)
            case .scorecard:
                guard let date = report.results?.report.createdAt else { return period }
                let day = Calendar.current.isDateInToday(date) ? String(localized: "today", locale: locale) : date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
                return String(localized: "\(period), out \(day)", locale: locale)
            }
        }()
        return Group {
            if showsCompany {
                NavigationLink {
                    CompanyView(company: report.company)
                } label: {
                    headerRow(subtitle)
                }
                .buttonStyle(.plain)
            } else {
                headerRow(subtitle)
            }
        }
    }

    private func headerRow(_ subtitle: String) -> some View {
        HStack(spacing: 12) {
            if showsCompany {
                CompanyAvatar(company: report.company, size: 40)
            } else {
                Image(systemName: "chart.bar.doc.horizontal")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 40, height: 40)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: showsCompany ? report.name : String(localized: "Earnings", locale: locale))
                    .font(.headline)
                    .lineLimit(1)
                Text(verbatim: subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            if earnings.writing.contains(report.slug) {
                Image(systemName: "apple.intelligence")
                    .foregroundStyle(.tint)
                    .symbolEffect(.pulse)
            } else if report.phase() == .scorecard, let change = reaction {
                PercentChange(percent: change)
                    .font(.subheadline)
            }
        }
        .contentShape(.rect)
    }

    private var reaction: Double? {
        guard let date = report.results?.report.createdAt else { return nil }
        if Calendar.current.isDateInToday(date) {
            return desk.stocks.first { $0.company?.slug == report.slug }?.dayChange
        }
        if let last = report.lastReportDate, Calendar.current.isDate(last, inSameDayAs: date) {
            return report.lastReaction
        }
        return nil
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 12) {
            if report.quarters.count >= 2 {
                QuarterChart(quarters: Array(report.quarters.suffix(8)), highlight: report.sameQuarterLastYear?.id, caption: Text("Revenue per quarter, \(unit) million"))
            } else if report.years.count >= 2 {
                QuarterChart(quarters: Array(report.years.suffix(5)), highlight: nil, caption: Text("Revenue per year, \(unit) million"))
            }
            if let same = report.sameQuarterLastYear {
                line("calendar", Text("Same quarter last year, \(same.label): \(figures(same))"))
            }
            if !report.guidance.isEmpty, let source = report.guidanceSource {
                GuidanceLines(lines: report.guidance, source: source)
            }
            if let reactions = report.pastReactions, reactions.count >= 2 {
                ReactionRow(title: "Last result days", reactions: Array(reactions.prefix(4)))
            }
            if let last = report.lastReportDate, let reaction = report.lastReaction {
                line("arrow.up.arrow.down", Text("At the last report on \(last.formatted(.dateTime.day().month(.wide).locale(locale))) the share moved \(CompanyFormat.percent(reaction, locale: locale, signed: true))."), tint: reaction >= 0 ? .green : .red, highlight: CompanyFormat.percent(reaction, locale: locale, signed: true))
            }
            if let short = report.shortNow {
                if let before = report.shortBefore {
                    line("chart.line.downtrend.xyaxis", Text("Shorted \(CompanyFormat.percent(short, locale: locale)) of the shares, a month ago \(CompanyFormat.percent(before, locale: locale))."))
                } else {
                    line("chart.line.downtrend.xyaxis", Text("Shorted \(CompanyFormat.percent(short, locale: locale)) of the shares."))
                }
            }
            if !report.guidance.isEmpty {
                footnote
            }
        }
        .padding(.leading, showsCompany ? 52 : 0)
    }

    private var scorecard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !report.figures.isEmpty {
                FigureLines(figures: report.figures)
            }
            if let reactions = report.pastReactions?.filter({ reaction in report.results.map { !Calendar.current.isDate($0.report.createdAt, inSameDayAs: reaction.date) } ?? true }), reactions.count >= 2 {
                ReactionRow(title: "Previous result days", reactions: Array(reactions.prefix(4)))
            }
            if let reported = report.reportedQuarter {
                QuarterChart(quarters: Array(report.quarters.suffix(8)), highlight: reported.id, caption: Text("Revenue per quarter, \(unit) million"))
                if let previous = report.comparison(for: reported), let now = reported.revenue, let then = previous.revenue, then > 0 {
                    let growth = (now / then - 1) * 100
                    line("chart.bar", Text("Revenue \(CompanyFormat.percent(growth, locale: locale, signed: true)) against \(previous.label), Inderes figures."), tint: growth >= 0 ? .green : .red, highlight: CompanyFormat.percent(growth, locale: locale, signed: true))
                }
            } else if report.quarters.count >= 2 {
                QuarterChart(quarters: Array(report.quarters.suffix(8)), highlight: nil, caption: Text("Revenue per quarter, \(unit) million"))
            }
            if !report.guidance.isEmpty, let source = report.guidanceSource {
                GuidanceLines(lines: report.guidance, source: source)
            }
            if let results = report.results {
                NavigationLink {
                    ReportDetailView(report: results.report)
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "megaphone.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                            .frame(width: 20)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: results.report.title)
                                .font(.subheadline)
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)
                            Text("Read the announcement")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .padding(.top, 4)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if !report.figures.isEmpty || !report.guidance.isEmpty {
                footnote
            }
        }
        .padding(.leading, showsCompany ? 52 : 0)
    }

    private var unit: String {
        report.quarters.last?.currency ?? report.years.last?.currency ?? "DKK"
    }

    private func figures(_ quarter: EarningsQuarter) -> String {
        var parts: [String] = []
        if let revenue = quarter.revenue {
            parts.append(String(localized: "revenue \(CompanyFormat.compactMoney(revenue, currency: quarter.currency ?? "DKK", locale: locale))", locale: locale))
        }
        if let ebit = quarter.ebit {
            parts.append("EBIT " + CompanyFormat.compactMoney(ebit, currency: quarter.currency ?? "DKK", locale: locale))
        }
        if let eps = quarter.eps {
            parts.append("EPS " + CompanyFormat.price(eps, locale: locale))
        }
        return parts.joined(separator: ", ")
    }

    private func line(_ symbol: String, _ text: Text, tint: Color = .secondary, highlight: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint == .secondary ? Color.accentColor : tint)
                .frame(width: 20)
            text
                .font(.subheadline)
                .multilineTextAlignment(.leading)
        }
    }

    private var footnote: some View {
        Text("Pulled out of the announcement on your iPhone and checked against the text. Check the original before you act on it.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

private struct ReactionRow: View {
    let title: LocalizedStringKey
    let reactions: [ResultReaction]
    @Environment(\.locale) private var locale

    var body: some View {
        let typical = reactions.reduce(0) { $0 + abs($1.percent) } / Double(reactions.count)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Typically ±\((typical / 100).formatted(.percent.precision(.fractionLength(1)).locale(locale)))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            HStack(spacing: 8) {
                ForEach(reactions) { reaction in
                    VStack(spacing: 2) {
                        Text(verbatim: reaction.date.formatted(.dateTime.day().month(.abbreviated).locale(locale)))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text(verbatim: (reaction.percent / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(1)).locale(locale)))
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(reaction.percent >= 0 ? .green : .red)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
                }
            }
        }
    }
}

private struct QuarterChart: View {
    let quarters: [EarningsQuarter]
    let highlight: String?
    let caption: Text
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Chart(quarters) { quarter in
                BarMark(x: .value("Period", quarter.quarter == 0 ? String(quarter.year) : quarter.shortLabel), y: .value("Revenue", (quarter.revenue ?? 0) / 1_000_000))
                    .foregroundStyle(quarter.id == highlight ? Color.accentColor : Color.secondary.opacity(0.3))
                    .cornerRadius(4)
            }
            .chartXAxis {
                AxisMarks { _ in
                    AxisValueLabel()
                        .font(.caption2)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let number = value.as(Double.self) {
                            Text(verbatim: number.formatted(.number.notation(.compactName).precision(.significantDigits(2)).locale(locale)))
                                .font(.caption2)
                        }
                    }
                }
            }
            .frame(height: 110)
            caption
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct GuidanceLines: View {
    let lines: [GuidanceLine]
    let source: Announcement
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Expectations, from the announcement of \(source.report.createdAt.formatted(.dateTime.day().month(.wide).locale(locale)))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: symbol(line.status))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(tint(line.status))
                        .frame(width: 20)
                    Text(verbatim: line.metric + ": " + line.figure)
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                    if let label = label(line.status) {
                        Text(label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(tint(line.status))
                    }
                }
            }
        }
    }

    private func symbol(_ status: String) -> String {
        switch status {
        case "raised": "arrow.up.right"
        case "lowered": "arrow.down.right"
        case "kept": "equal"
        default: "target"
        }
    }

    private func tint(_ status: String) -> Color {
        switch status {
        case "raised": .green
        case "lowered": .red
        default: .accentColor
        }
    }

    private func label(_ status: String) -> LocalizedStringKey? {
        switch status {
        case "raised": "Raised"
        case "lowered": "Lowered"
        case "kept": "Kept"
        default: nil
        }
    }
}

private struct FigureLines: View {
    let figures: [ResultsFigure]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("From the announcement")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(figures, id: \.self) { figure in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "number")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                        .frame(width: 20)
                    Text(verbatim: figure.metric + ": " + figure.figure + (figure.change.map { " (\($0))" } ?? ""))
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                }
            }
        }
    }
}
