import SwiftUI

extension MoveExplanation {
    static func make(slug: String, change: Double?, sector: String?, announcements: [Announcement] = [], priceData: CompanyProfile.Instrument.PriceData? = nil, desk: MarketDesk, news: NewsStore, language: String, now: Date = .now) -> MoveExplanation {
        make(
            slug: slug,
            change: change,
            sector: sector,
            announcements: announcements + desk.announcements.filter { $0.report.companies?.contains { $0.slug == slug } == true },
            headlines: news.danish,
            posts: news.comments.items,
            events: desk.dayEvents,
            stocks: desk.stocks,
            indexChange: desk.indexes.first { $0.symbol == "OMXC25" }?.priceData?.diff1dprc,
            priceData: priceData,
            language: language,
            now: now
        )
    }

    static func reason(for stock: DanishStock, desk: MarketDesk, news: NewsStore, language: String) -> Reason? {
        guard let slug = stock.company?.slug else { return nil }
        return make(slug: slug, change: stock.priceData?.diff1dPercentage, sector: stock.sector, desk: desk, news: news, language: language).reason
    }
}

struct MoveHint: View {
    let reason: MoveExplanation.Reason

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: reason.symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tint)
            Text(reason.text)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

struct MoveCard: View {
    let company: Company
    let change: Double?
    let sector: String?
    let announcements: [Announcement]
    var priceData: CompanyProfile.Instrument.PriceData?
    @State private var desk = MarketDesk.shared
    @State private var news = NewsStore.shared
    @State private var points: [String]?
    @State private var isWriting = false
    @Environment(\.locale) private var locale

    var body: some View {
        if let slug = company.slug {
            let explanation = MoveExplanation.make(slug: slug, change: change, sector: sector, announcements: announcements, priceData: priceData, desk: desk, news: news, language: locale.language.languageCode?.identifier ?? "da")
            if explanation.isNotable, let change {
                let reason = explanation.cardReason
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "Why is the stock moving?")
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 12) {
                            PercentChange(percent: change)
                                .font(.title3)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background((change >= 0 ? Color.green : Color.red).opacity(0.12), in: .capsule)
                            Text(reason.text)
                                .font(.headline)
                                .lineLimit(2)
                        }
                        if let context = explanation.context(name: company.name, locale: locale) {
                            Text(verbatim: context)
                                .font(.subheadline)
                        }
                        if isWriting, points == nil {
                            AIProgress(step: 1, steps: 1)
                                .font(.caption)
                        }
                        if let points, !points.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 6) {
                                    Image(systemName: "apple.intelligence")
                                        .foregroundStyle(.tint)
                                    Text("In short")
                                        .fontWeight(.semibold)
                                }
                                .font(.caption)
                                ForEach(points.prefix(2), id: \.self) { point in
                                    HStack(alignment: .top, spacing: 10) {
                                        Circle()
                                            .fill(.tint)
                                            .frame(width: 5, height: 5)
                                            .padding(.top, 7)
                                        Text(verbatim: point)
                                            .font(.subheadline)
                                    }
                                }
                            }
                            .transition(.opacity)
                        }
                        ForEach(explanation.announcements.prefix(2)) { announcement in
                            NavigationLink {
                                ReportDetailView(report: announcement.report, showsImage: false)
                            } label: {
                                Evidence(symbol: announcement.kind?.symbol ?? "megaphone.fill", label: Text("Company announcement"), time: announcement.report.createdAt, title: announcement.report.title)
                            }
                            .buttonStyle(.plain)
                        }
                        if explanation.announcements.isEmpty, let announcement = explanation.earlier.first {
                            NavigationLink {
                                ReportDetailView(report: announcement.report, showsImage: false)
                            } label: {
                                Evidence(symbol: announcement.kind?.symbol ?? "megaphone.fill", label: Text("Company announcement"), time: announcement.report.createdAt, title: announcement.report.title)
                            }
                            .buttonStyle(.plain)
                        }
                        if !explanation.headlines.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 8) {
                                    OutletLogos(names: explanation.outlets)
                                    Text("\(explanation.headlines.count) articles from \(explanation.outlets.count) outlets")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    if explanation.headlines.contains(where: \.isSample) {
                                        Spacer(minLength: 0)
                                        DemoBadge()
                                    }
                                }
                                ForEach(explanation.headlines.prefix(2)) { headline in
                                    NavigationLink {
                                        ArticleView(headline: headline)
                                    } label: {
                                        Evidence(symbol: "newspaper", label: Text(verbatim: headline.source), time: headline.date, title: headline.title)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if let post = explanation.posts.first {
                            NavigationLink {
                                ReportDetailView(report: post, showsImage: false)
                            } label: {
                                Evidence(symbol: "text.bubble", label: Text(verbatim: "HCA"), time: post.createdAt, title: post.title)
                            }
                            .buttonStyle(.plain)
                        }
                        ForEach(explanation.events) { event in
                            Evidence(symbol: event.event.isDividend ? "banknote" : "calendar", label: Text("Today"), time: nil, title: event.event.title(locale: locale))
                        }
                        if explanation.sectorChange != nil || explanation.indexChange != nil || explanation.turnover != nil {
                            Divider()
                            HStack(alignment: .top, spacing: 24) {
                                if let sectorChange = explanation.sectorChange {
                                    Comparison(title: explanation.sectorName.map { Text(LocalizedStringResource(String.LocalizationValue($0))) } ?? Text("Sector"), percent: sectorChange)
                                }
                                if let indexChange = explanation.indexChange {
                                    Comparison(title: Text(verbatim: "C25"), percent: indexChange)
                                }
                                if let turnover = explanation.turnover, turnover > 0 {
                                    Figure(title: Text("Turnover"), value: CompanyFormat.compactMoney(turnover, currency: explanation.currency, locale: locale))
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .panel()
                    .animation(.smooth, value: points)
                }
                .task(id: explanation.source?.id) {
                    points = nil
                    guard let announcement = explanation.source, let html = announcement.report.htmlBody, OnDeviceAI.isAvailable(locale: locale) else { return }
                    isWriting = TextSummary.cachedKeyPoints(id: "digest-" + announcement.id, locale: locale) == nil
                    points = await TextSummary.keyPoints(id: "digest-" + announcement.id, title: announcement.report.title, text: html.htmlPlainText, locale: locale)
                    isWriting = false
                }
            }
        }
    }
}

private struct Evidence: View {
    let symbol: String
    let label: Text
    let time: Date?
    let title: String
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 30, height: 30)
                .background(.tint.opacity(0.12), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    label
                    if let time {
                        Text(verbatim: BriefingFormat.when(time, locale: locale))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                Text(verbatim: title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}

private struct Comparison: View {
    let title: Text
    let percent: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            title
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            PercentChange(percent: percent)
                .font(.subheadline)
        }
    }
}

private struct Figure: View {
    let title: Text
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            title
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(verbatim: value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
    }
}

struct OutletLogos: View {
    let names: [String]

    var body: some View {
        HStack(spacing: -6) {
            ForEach(names.prefix(4).compactMap(NewsSource.named)) { source in
                LogoTile(name: source.name, color: source.color)
                    .frame(width: 22, height: 22)
                    .clipShape(.circle)
                    .overlay(Circle().strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 1.5))
            }
        }
    }
}
