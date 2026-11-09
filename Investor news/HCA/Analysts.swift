import SwiftUI

nonisolated struct Analyst: Identifiable, Decodable, Hashable {
    let name: String
    let slug: String?
    let imgUrl: URL?
    let jobTitle: String?
    let email: String?
    let phone: String?
    let linkedin: String?
    let description: String?
    let organization: String?
    let former: Bool?
    var coveredCompanies: [Company]?

    var id: String { slug ?? name }

    var isHCA: Bool {
        organization == "HC Andersen Capital"
    }

    var coverage: [Company] {
        (coveredCompanies ?? []).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var linkedinURL: URL? {
        guard let linkedin, !linkedin.isEmpty else { return nil }
        return URL(string: linkedin.hasPrefix("http") ? linkedin : "https://" + linkedin)
    }
}

extension InderesAPI {
    private static let analystFields = "name slug imgUrl jobTitle email phone linkedin description organization former ... on Analyst { coveredCompanies { name slug squareLogoUrl } }"

    static func analyst(slug: String) async throws -> Analyst? {
        let query = "query($slug: String) { person(slug: $slug) { \(analystFields) } }"
        let payload: PersonPayload = try await send(query: query, variables: AnalystSlug(slug: slug))
        return payload.person
    }

    static func team() async throws -> [Analyst] {
        let query = "query($after: String) { people(first: 100, after: $after) { pageInfo { hasNextPage endCursor } edges { node { \(analystFields) } } } }"
        var people: [Analyst] = []
        var cursor: String?
        for _ in 0..<5 {
            let payload: PeoplePayload = try await send(query: query, variables: AnalystCursor(after: cursor))
            let page = payload.people.page
            people += page.items
            guard let next = page.nextCursor else { break }
            cursor = next
        }
        return people.filter { $0.isHCA && $0.former != true && $0.slug != nil }
    }

    static func authorContent(_ slug: String, after cursor: String?) async throws -> Page<SearchHit> {
        let query = "query($slug: String, $after: String) { feedContent(first: 20, after: $after, authorSlug: $slug) { pageInfo { hasNextPage endCursor } edges { node { __typename \(videoFields) \(reportFields) } } } }"
        let payload: AuthorPayload = try await send(query: query, variables: AuthorVariables(slug: slug, after: cursor))
        return payload.feedContent.page
    }
}

private struct PersonPayload: Decodable {
    let person: Analyst?
}

private struct PeoplePayload: Decodable {
    let people: InderesAPI.Connection<Analyst>
}

private struct AuthorPayload: Decodable {
    let feedContent: InderesAPI.Connection<SearchHit>
}

private struct AnalystSlug: Encodable {
    let slug: String
}

private struct AnalystCursor: Encodable {
    let after: String?
}

private struct AuthorVariables: Encodable {
    let slug: String
    let after: String?
}

@Observable
final class TeamStore {
    static let shared = TeamStore()

    private(set) var people: [Analyst] = []
    private(set) var hasLoaded = false
    private var loadedAt: Date?
    private var isLoading = false

    func load(force: Bool = false) async {
        if !force, let loadedAt, Date.now.timeIntervalSince(loadedAt) < 3600 { return }
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if let value = try? await InderesAPI.team() {
            people = value
            loadedAt = .now
            prefetchPhotos(value)
        }
        hasLoaded = true
    }

    private func prefetchPhotos(_ people: [Analyst]) {
        for url in people.compactMap(\.imgUrl) {
            URLSession.shared.dataTask(with: url).resume()
        }
    }
}

struct TeamPage: View {
    @State private var store = TeamStore.shared

    var body: some View {
        let people = store.people
        let analysts = people.filter { !$0.coverage.isEmpty }.sorted { $0.coverage.count > $1.coverage.count }
        let others = people.filter { $0.coverage.isEmpty }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if !analysts.isEmpty {
                    section("Analysts", people: analysts)
                }
                if !others.isEmpty {
                    section("Team", people: others)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
            .animation(.easeOut(duration: 0.25), value: people)
        }
        .background(Color(.canvas))
        .overlay {
            if people.isEmpty {
                if store.hasLoaded {
                    ContentUnavailableView("No people found", systemImage: "person.2")
                } else {
                    ProgressView()
                }
            }
        }
        .pageTitle(Text("HCA team"))
        .refreshable {
            await store.load(force: true)
        }
        .task {
            await store.load()
        }
    }

    private func section(_ title: LocalizedStringKey, people: [Analyst]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: title)
            DividedRows(items: people) { person in
                NavigationLink {
                    AnalystPage(analyst: person)
                } label: {
                    PersonRow(person: person)
                }
                .buttonStyle(.plain)
            }
            .panel()
        }
        .transition(.opacity)
    }
}

private struct PersonRow: View {
    let person: Analyst

    var body: some View {
        HStack(spacing: 12) {
            PersonPhoto(url: person.imgUrl, name: person.name, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: person.name)
                    .font(.headline)
                if let title = person.jobTitle {
                    Text(verbatim: title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if !person.coverage.isEmpty {
                    Text("Covers \(person.coverage.count) companies")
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
}

struct PersonPhoto: View {
    let url: URL?
    let name: String
    let size: CGFloat

    var body: some View {
        AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            case .failure:
                initialsView
            default:
                if url == nil {
                    initialsView
                } else {
                    Color.secondary.opacity(0.12)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }

    private var initialsView: some View {
        Text(verbatim: initials)
            .font(.system(size: size * 0.36, weight: .semibold))
            .foregroundStyle(.tint)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.tint.opacity(0.12))
    }

    private var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }
}

struct AnalystPage: View {
    let slug: String
    @State private var person: Analyst?
    @State private var feed: Feed<SearchHit>
    @State private var desk = MarketDesk.shared

    init(slug: String, person: Analyst? = nil) {
        self.slug = slug
        _person = State(initialValue: person)
        _feed = State(initialValue: Feed { cursor in try await InderesAPI.authorContent(slug, after: cursor) })
    }

    init(analyst: Analyst) {
        self.init(slug: analyst.slug ?? "", person: analyst)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if let person {
                    header(person)
                    contact(person)
                    if let text = person.description?.htmlPlainText, !text.isEmpty {
                        Text(verbatim: text)
                            .font(.subheadline)
                    }
                    if !person.coverage.isEmpty {
                        coverage(person.coverage)
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 160)
                }
                if !feed.items.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Latest") {
                            AnalystContentPage(name: person?.name ?? "", feed: feed)
                        }
                        DividedRows(items: Array(feed.items.prefix(6))) { hit in
                            HitRow(hit: hit)
                        }
                        .panel()
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await load(force: true)
        }
        .task {
            await load(force: false)
        }
    }

    private func load(force: Bool) async {
        if force || person?.coveredCompanies == nil, let fresh = try? await InderesAPI.analyst(slug: slug) {
            person = fresh
        }
        if force || !feed.hasLoaded {
            await feed.reload()
        }
        if desk.stocks.isEmpty {
            await desk.reloadStocks()
        }
    }

    private func header(_ person: Analyst) -> some View {
        HStack(spacing: 16) {
            PersonPhoto(url: person.imgUrl, name: person.name, size: 84)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: person.name)
                    .font(.title2.weight(.bold))
                if let title = person.jobTitle {
                    Text(verbatim: title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let organization = person.organization {
                    Text(verbatim: organization)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }
        }
    }

    @ViewBuilder
    private func contact(_ person: Analyst) -> some View {
        let mail = person.email.flatMap { URL(string: "mailto:" + $0) }
        let phone = person.phone.flatMap { URL(string: "tel:" + $0.filter { $0.isNumber || $0 == "+" }) }
        if mail != nil || phone != nil || person.linkedinURL != nil {
            HStack(spacing: 10) {
                if let mail {
                    contactButton(Text("Email"), symbol: "envelope.fill", url: mail)
                }
                if let phone {
                    contactButton(Text("Call"), symbol: "phone.fill", url: phone)
                }
                if let linkedin = person.linkedinURL {
                    contactButton(Text(verbatim: "LinkedIn"), symbol: "link", url: linkedin)
                }
            }
        }
    }

    private func contactButton(_ title: Text, symbol: String, url: URL) -> some View {
        Link(destination: url) {
            Label {
                title
            } icon: {
                Image(systemName: symbol)
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(.tint.opacity(0.12), in: .rect(cornerRadius: 12))
        }
    }

    private func coverage(_ companies: [Company]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Coverage")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                ForEach(companies, id: \.self) { company in
                    NavigationLink {
                        CompanyView(company: company)
                    } label: {
                        CoverageTile(company: company, change: desk.stocks.first { $0.company?.slug == company.slug }?.dayChange)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct CoverageTile: View {
    let company: Company
    let change: Double?

    var body: some View {
        VStack(spacing: 6) {
            CompanyAvatar(company: company, size: 40)
            Text(verbatim: company.name)
                .font(.caption.weight(.semibold))
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.center)
            Group {
                if let change {
                    PercentChange(percent: change)
                } else {
                    Text(verbatim: " ")
                }
            }
            .font(.caption)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
        .contentShape(.rect)
    }
}

struct AnalystContentPage: View {
    let name: String
    let feed: Feed<SearchHit>

    var body: some View {
        FeedList(feed: feed, emptyTitle: "Nothing published yet", symbol: "doc.text") { items in
            DividedRows(items: items) { hit in
                HitRow(hit: hit)
            }
            .panel()
        }
        .pageTitle(Text(verbatim: name))
    }
}

struct HitRow: View {
    let hit: SearchHit
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            ContentDetail(hit: hit)
        } label: {
            switch hit {
            case .presentation(let item), .video(let item):
                SearchResultRow(imageURL: item.imgUrl, company: item.company, caption: day(item.liveTime), title: item.title, hasTranscript: item.hasTranscript)
            case .comment(let item):
                SearchResultRow(imageURL: nil, company: item.company, caption: day(item.createdAt), title: item.title)
            case .report(let item):
                SearchResultRow(imageURL: item.imgUrl, company: item.company, caption: day(item.createdAt), title: item.title)
            }
        }
        .buttonStyle(.plain)
    }

    private func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
    }
}

struct AuthorLinks: View {
    let authors: [Report.Name]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(authors, id: \.name) { author in
                    if let slug = author.slug {
                        NavigationLink {
                            AnalystPage(slug: slug)
                        } label: {
                            chip(author, isLink: true)
                        }
                        .buttonStyle(.plain)
                    } else {
                        chip(author, isLink: false)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func chip(_ author: Report.Name, isLink: Bool) -> some View {
        HStack(spacing: 8) {
            PersonPhoto(url: author.imgUrl, name: author.name, size: 30)
            Text(verbatim: author.name)
            if isLink {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
        }
        .font(.subheadline.weight(.semibold))
        .padding(.leading, 4)
        .padding(.trailing, 12)
        .padding(.vertical, 4)
        .background(.quaternary.opacity(0.6), in: .capsule)
    }
}
