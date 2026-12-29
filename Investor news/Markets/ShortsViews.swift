import Charts
import SwiftUI

struct ShortsView: View {
    @Environment(MarketDesk.self) private var desk

    var body: some View {
        let top = desk.shorts.compactMap(\.shortInterest).max() ?? 1
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Disclosed net short positions of 0.5 % or more, reported to the Danish FSA.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                if !desk.shorts.isEmpty {
                    BarRows(items: desk.shorts) { stock in
                        ShortRow(stock: stock)
                            .modifier(DataBar(ratio: (stock.shortInterest ?? 0) / top, color: .red))
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .overlay {
            if desk.shorts.isEmpty {
                ProgressView()
            }
        }
        .pageTitle(Text("Short positions"))
        .refreshable {
            await desk.reloadShorts()
        }
        .task {
            if desk.shorts.isEmpty {
                await desk.reloadShorts()
            }
        }
    }
}

private struct ShortRow: View {
    let stock: ShortedStock
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            ShortDetailView(stock: stock)
        } label: {
            HStack(spacing: 12) {
                CompanyAvatar(company: Company(name: stock.title, slug: stock.company?.slug, squareLogoUrl: stock.company?.squareLogoUrl), size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: stock.title)
                        .font(.headline)
                        .lineLimit(1)
                    if !stock.positions.isEmpty {
                        Text("\(stock.positions.count) position holders")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Text(MarketFormat.percent(stock.shortInterest ?? 0, locale: locale))
                    .font(.headline)
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct ShortDetailView: View {
    let stock: ShortedStock
    var holder: String? = nil
    @State private var history: [ShortPoint] = []
    @Environment(\.locale) private var locale

    private var focus: ShortedStock.Position? {
        holder.flatMap { name in stock.positions.first { $0.positionHolder == name } }
    }

    private var source: LocalizedStringKey {
        stock.isDanish ? "Source: Danish FSA via Inderes" : "Source: the national financial regulator via Inderes"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(spacing: 16) {
                    CompanyAvatar(company: Company(name: stock.title, slug: stock.company?.slug, squareLogoUrl: stock.company?.squareLogoUrl), size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(MarketFormat.percent(stock.shortInterest ?? 0, locale: locale))
                            .font(.largeTitle.weight(.bold))
                            .monospacedDigit()
                        Text("Shorted in disclosed positions")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 4)

                if let focus {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Short position")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(verbatim: focus.positionHolder)
                            .font(.headline)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(MarketFormat.percent(focus.netShortPercent, locale: locale))
                                .font(.title2.weight(.bold))
                                .monospacedDigit()
                            if let day = focus.day {
                                Text(day.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .panel()
                }

                let points = history.filter { $0.day != nil }
                if points.count > 1 {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Last 12 months")
                        Chart {
                            ForEach(points) { point in
                                AreaMark(x: .value("Date", point.day ?? .now), y: .value("Short", point.totalShortPercent))
                                    .interpolationMethod(.stepEnd)
                                    .foregroundStyle(LinearGradient(colors: [Color.red.opacity(0.2), Color.red.opacity(0)], startPoint: .top, endPoint: .bottom))
                                LineMark(x: .value("Date", point.day ?? .now), y: .value("Short", point.totalShortPercent))
                                    .interpolationMethod(.stepEnd)
                                    .foregroundStyle(.red)
                                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            }
                            if let day = focus?.day, let first = points.first?.day, day >= first {
                                RuleMark(x: .value("Date", day))
                                    .foregroundStyle(Color.accentColor)
                                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            }
                        }
                        .chartYAxis {
                            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                                AxisGridLine()
                                    .foregroundStyle(.secondary.opacity(0.2))
                                AxisValueLabel {
                                    if let number = value.as(Double.self) {
                                        Text(MarketFormat.percent(number, locale: locale, digits: 1))
                                    }
                                }
                            }
                        }
                        .frame(height: 190)
                        .panel()
                    }
                }

                if !stock.positions.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Position holders")
                        DividedRows(items: stock.positions) { position in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: position.positionHolder)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(position.id == focus?.id ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                                        .lineLimit(2)
                                    if let day = position.day {
                                        Text(day.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 8)
                                Text(MarketFormat.percent(position.netShortPercent, locale: locale))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                            }
                        }
                        .panel()
                    }
                }

                if let company = stock.company {
                    VStack(alignment: .leading, spacing: 14) {
                        CompanyRow(summary: company.summary) {
                            Text("Company page")
                        }
                    }
                    .panel()
                }

                Text(source)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text(verbatim: stock.title))
        .onAppear {
            if let focus, let slug = stock.company?.slug {
                RadarInbox.shared.markRead([RadarEvent.shortKey(slug, focus)])
            }
        }
        .task {
            guard history.isEmpty, let isin = stock.isin else { return }
            let cutoff = Date.now.addingTimeInterval(-365 * 86_400)
            history = ((try? await InderesAPI.shortHistory(isin: isin)) ?? []).filter { ($0.day ?? .distantPast) >= cutoff }
        }
    }
}
