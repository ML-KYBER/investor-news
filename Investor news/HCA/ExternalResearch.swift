import SwiftUI

nonisolated extension Report {
    var house: String? {
        if let range = title.range(of: " - ", options: .backwards) {
            let name = title[range.upperBound...].trimmingCharacters(in: .whitespaces)
            if !name.isEmpty, name.count <= 24 {
                return name
            }
        }
        return title.localizedCaseInsensitiveContains("Analyst Group") ? "Analyst Group" : nil
    }

    var headline: String {
        guard let range = title.range(of: " - ", options: .backwards) else { return title }
        let name = title[range.upperBound...].trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.count <= 24 else { return title }
        return String(title[..<range.lowerBound])
    }

    var previewLines: [String] {
        (preview ?? "")
            .components(separatedBy: "* ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

extension InderesAPI {
    private static let externalFields = "... on Content { id title createdAt imgUrl lang companies { name slug squareLogoUrl } } ... on ThirdPartyCompanyReport { reportUrl preview }"

    static func externalReports(search term: String? = nil, after cursor: String?) async throws -> Page<Report> {
        let query = "query($after: String, $filter: ContentFeedFilter) { feedContent(first: 20, after: $after, filter: $filter) { pageInfo { hasNextPage endCursor } edges { node { \(externalFields) } } } }"
        let variables = ExternalVariables(after: cursor, filter: .init(types: ["THIRD_PARTY_COMPANY_REPORT"], regions: ["DENMARK"], searchQuery: term))
        let payload: ExternalFeed = try await send(query: query, variables: variables)
        return payload.feedContent.page
    }

    static func companyExternalReports(_ slug: String, after cursor: String?) async throws -> Page<Report> {
        let query = "query($slug: String, $after: String, $filter: ContentFeedFilter) { company(companySlug: $slug) { contentFeed(first: 20, after: $after, filter: $filter) { pageInfo { hasNextPage endCursor } edges { node { \(externalFields) } } } } }"
        let variables = ExternalCompanyVariables(slug: slug, after: cursor, filter: .init(types: ["THIRD_PARTY_COMPANY_REPORT"], regions: nil, searchQuery: nil))
        let payload: ExternalCompanyFeed = try await send(query: query, variables: variables)
        return payload.company?.contentFeed.page ?? Page(items: [], nextCursor: nil)
    }
}

private struct ExternalFilter: Encodable {
    let types: [String]
    let regions: [String]?
    let searchQuery: String?
}

private struct ExternalVariables: Encodable {
    let after: String?
    let filter: ExternalFilter
}

private struct ExternalCompanyVariables: Encodable {
    let slug: String
    let after: String?
    let filter: ExternalFilter
}

private struct ExternalFeed: Decodable {
    let feedContent: InderesAPI.Connection<Report>
}

private struct ExternalCompanyFeed: Decodable {
    struct Company: Decodable {
        let contentFeed: InderesAPI.Connection<Report>
    }

    let company: Company?
}

struct HouseBadge: View {
    let report: Report

    var body: some View {
        Group {
            if let house = report.house {
                Text(verbatim: house)
            } else {
                Text("Other house")
            }
        }
        .font(.caption2.weight(.bold))
        .textCase(.uppercase)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(.quaternary.opacity(0.7), in: .capsule)
    }
}

struct ExternalReportRow: View {
    let report: Report
    var showsCompany = true
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            ExternalReportView(report: report)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                if showsCompany, let company = report.company ?? report.companies?.first {
                    CompanyAvatar(company: company, size: 40)
                }
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        HouseBadge(report: report)
                        Text(verbatim: report.createdAt.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(verbatim: report.headline)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if showsCompany, let name = report.companies?.first?.name {
                        Text(verbatim: name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct ExternalReportView: View {
    let report: Report
    @Environment(\.locale) private var locale
    @State private var isReading = false

    var body: some View {
        let lines = report.previewLines
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        HouseBadge(report: report)
                        Text(verbatim: report.createdAt.formatted(.dateTime.day().month(.wide).year().locale(locale)))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Text(verbatim: report.headline)
                        .font(.title2.weight(.semibold))
                }
                CompanyChips(companies: report.companies ?? [])
                if !lines.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Image(systemName: "circle.fill")
                                    .font(.system(size: 6))
                                    .foregroundStyle(.tint)
                                Text(verbatim: line)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .panel()
                }
                if report.reportUrl != nil {
                    Button {
                        isReading = true
                    } label: {
                        Group {
                            if let house = report.house {
                                Label("Read the full report from \(house)", systemImage: "doc.text.magnifyingglass")
                            } else {
                                Label("Read the full report", systemImage: "doc.text.magnifyingglass")
                            }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
                Group {
                    if let house = report.house {
                        Text("Research from \(house), published on Inderes. It is not HCA research.")
                    } else {
                        Text("Research from another house, published on Inderes. It is not HCA research.")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .padding()
        }
        .background(Color(.canvas))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let url = report.reportUrl {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: url)
                }
            }
        }
        .sheet(isPresented: $isReading) {
            WebSheet(title: report.house ?? report.headline, url: report.reportUrl)
        }
    }
}

struct ExternalResearchPage: View {
    let company: Company?
    @State private var feed: Feed<Report>
    @State private var house: String?
    @Environment(\.locale) private var locale

    init(company: Company? = nil, feed: Feed<Report>? = nil) {
        self.company = company
        let slug = company?.slug
        _feed = State(initialValue: feed ?? Feed { cursor in
            if let slug {
                return try await InderesAPI.companyExternalReports(slug, after: cursor)
            }
            return try await InderesAPI.externalReports(after: cursor)
        })
    }

    var body: some View {
        let houses = Array(Set(feed.items.compactMap(\.house))).sorted()
        let shown = feed.items.filter { house == nil || $0.house == house }
        FeedList(feed: feed, emptyTitle: "No research from other houses", symbol: "doc.text") { _ in
            if let company {
                CompanyContextHeader(company: company)
            }
            Text("Research from other houses on Danish companies, as published on Inderes. HCA's own research comes first under Research.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            if houses.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        Chip(title: Text("All"), isOn: house == nil) {
                            withAnimation(.snappy) {
                                house = nil
                            }
                        }
                        ForEach(houses, id: \.self) { entry in
                            Chip(title: Text(verbatim: entry), isOn: house == entry) {
                                withAnimation(.snappy) {
                                    house = entry
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
            ForEach(Browse.groups(shown, by: .month, date: \.createdAt), id: \.start) { group in
                VStack(alignment: .leading, spacing: 14) {
                    GroupHeading(title: Text(verbatim: month(group.start)))
                    DividedRows(items: group.items) { report in
                        ExternalReportRow(report: report, showsCompany: company == nil)
                    }
                    .panel()
                }
            }
        }
        .pageTitle(Text("Other research houses"))
    }

    private func month(_ date: Date) -> String {
        let text = date.formatted(.dateTime.month(.wide).year().locale(locale))
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
