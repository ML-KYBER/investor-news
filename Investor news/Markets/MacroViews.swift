import Charts
import SwiftUI

struct QuoteChange: View {
    let quote: MarketQuote

    var body: some View {
        if let change = quote.change {
            switch quote.kind {
            case .rate:
                let points = Int(change.rounded())
                Text(verbatim: (points > 0 ? "+" : "") + "\(points) bp")
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            default:
                PercentChange(percent: change)
            }
        }
    }
}

extension MarketQuote {
    var title: Text {
        localizedName.map { Text($0) } ?? Text(verbatim: name)
    }

    func formattedValue(locale: Locale) -> String {
        switch kind {
        case .currency: value.formatted(.number.precision(.fractionLength(4)).locale(locale))
        case .rate: MarketFormat.percent(value, locale: locale)
        case .price(let code): value.formatted(.currency(code: code).precision(.fractionLength(value >= 1000 ? 0 : 2)).locale(locale))
        }
    }

    func caption(locale: Locale) -> Text {
        if id == "BTC" {
            return Text("24 hours")
        }
        return Text(verbatim: date?.formatted(.dateTime.day().month(.abbreviated).locale(locale)) ?? "")
    }
}

struct RatesView: View {
    @Environment(MarketDesk.self) private var desk

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                section("Currencies", group: .currencies)
                section("Interest rates", group: .rates)
                section("Commodities and crypto", group: .commodities)
                Text("Daily reference rates from the ECB, Statistics Denmark and the US Treasury. Brent from the US EIA via FRED, Bitcoin live from Coinbase.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if desk.quotes.isEmpty {
                ProgressView()
            }
        }
        .pageTitle(Text("FX and rates"))
        .refreshable {
            await desk.reloadQuotes()
        }
        .task {
            if desk.quotes.isEmpty {
                await desk.reloadQuotes()
            }
        }
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, group: MarketQuote.Group) -> some View {
        let quotes = desk.quotes.filter { $0.group == group }
        if !quotes.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                GroupHeading(title: Text(title))
                LazyVGrid(columns: Browse.columns, spacing: 12) {
                    ForEach(quotes) { quote in
                        QuoteCard(quote: quote, showsSource: true)
                    }
                }
            }
        }
    }
}

struct QuoteCard: View {
    let quote: MarketQuote
    var showsSource = false
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            quote.title
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(quote.formattedValue(locale: locale))
                .font(showsSource ? .title3.weight(.bold) : .headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(spacing: 6) {
                QuoteChange(quote: quote)
                Spacer(minLength: 0)
                quote.caption(locale: locale)
                    .foregroundStyle(.tertiary)
            }
            .font(.caption)
            if showsSource {
                Text(verbatim: quote.source)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(cornerRadius: 20)
        .contentShape(.rect)
    }
}

extension MacroEvent {
    var title: Text {
        switch kind {
        case .ecb: Text("ECB rate decision")
        case .fed: Text("Fed rate decision")
        case .statistics(let title): Text(verbatim: title)
        }
    }

    var isRelease: Bool {
        if case .statistics = kind {
            return true
        }
        return false
    }
}

struct MacroCalendarView: View {
    @Environment(MarketDesk.self) private var desk
    @State private var showsAll = false

    var body: some View {
        let days = Browse.agenda(desk.macro.filter { showsAll || $0.isKey }, day: { $0.date })
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    HStack(spacing: 8) {
                        Chip(title: Text("Key releases"), isOn: !showsAll) {
                            withAnimation(.snappy) {
                                showsAll = false
                            }
                        }
                        Chip(title: Text("All releases"), isOn: showsAll) {
                            withAnimation(.snappy) {
                                showsAll = true
                            }
                        }
                    }
                    if days.count > 1 {
                        DayStrip(days: days.map { StripDay(day: $0.start, count: $0.items.count) }) { selected in
                            withAnimation(.snappy) {
                                proxy.scrollTo(selected, anchor: .top)
                            }
                        }
                    }
                    ForEach(days, id: \.start) { group in
                        AgendaDay(day: group.start) {
                            MacroDay(events: group.items)
                        }
                        .id(group.start)
                    }
                    Text("Rate decisions from the ECB and Federal Reserve websites. Danish figures from Statistics Denmark's release calendar, published at 08.00.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(Color(.canvas))
        }
        .overlay {
            if desk.macro.isEmpty {
                ProgressView()
            }
        }
        .pageTitle(Text("Macro calendar"))
        .refreshable {
            await desk.reloadMacro()
        }
        .task {
            if desk.macro.isEmpty {
                await desk.reloadMacro()
            }
        }
    }
}

private struct MacroDay: View {
    let events: [MacroEvent]

    var body: some View {
        let releases = events.filter(\.isRelease)
        VStack(alignment: .leading, spacing: 12) {
            ForEach(events.filter { !$0.isRelease }) { event in
                BankDecisionCard(event: event)
            }
            if !releases.isEmpty {
                DividedRows(items: releases) { event in
                    ReleaseRow(event: event)
                }
                .panel()
            }
        }
    }
}

private struct BankDecisionCard: View {
    let event: MacroEvent
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "building.columns.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(.tint, in: .rect(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 2) {
                event.title
                    .font(.headline)
                HStack(spacing: 6) {
                    Text(verbatim: event.date.formatted(.dateTime.hour().minute().locale(locale)))
                        .monospacedDigit()
                    Text(verbatim: event.source)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.tint.opacity(0.1), in: .rect(cornerRadius: 24))
    }
}

private struct ReleaseRow: View {
    let event: MacroEvent
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(event.isKey ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                .frame(width: 8, height: 8)
                .padding(.top, 7)
            VStack(alignment: .leading, spacing: 2) {
                event.title
                    .font(event.isKey ? .headline : .subheadline.weight(.semibold))
                    .lineLimit(2)
                if let period = event.period {
                    Text(verbatim: period)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(verbatim: event.date.formatted(.dateTime.hour().minute().locale(locale)))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }
}
