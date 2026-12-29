import SwiftUI

struct SampleArticleView: View {
    let headline: Headline
    @State private var list = ReadingList.shared
    @State private var release: SearchHit?
    @Environment(\.locale) private var locale

    private enum Origin {
        case story(SampleStory)
        case move(String)
        case announcement(String)
        case figures
    }

    private var origin: Origin {
        let path = Array(headline.url.pathComponents.dropFirst())
        guard path.count >= 2 else { return .figures }
        switch path[0] {
        case "story": return SampleStory.named(path[1]).map(Origin.story) ?? .figures
        case "move": return .move(path[1])
        case "announcement": return .announcement(path[1])
        default: return .figures
        }
    }

    var body: some View {
        let id = SavedItem.id(for: headline)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                hero
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        LogoTile(name: headline.source, color: NewsSource.named(headline.source)?.color ?? .accentColor)
                            .frame(width: 36, height: 36)
                            .clipShape(.rect(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: headline.source)
                                .font(.subheadline.weight(.semibold))
                            Text(verbatim: headline.date.formatted(.dateTime.day().month(.wide).hour().minute().locale(locale)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        DemoBadge()
                    }
                    Text(verbatim: headline.title)
                        .font(.title2.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                text
                note
            }
            .padding()
        }
        .background(Color(.canvas))
        .navigationTitle(Text(verbatim: headline.source))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            RadarInbox.shared.markRead([RadarEvent.mediaKey(headline.url)])
        }
        .task {
            if case .announcement(let id) = origin {
                release = try? await InderesAPI.content(id: id)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                SaveButton(id: id) {
                    list.save(headline)
                }
                HighlightsButton(id: id)
            }
        }
    }

    @ViewBuilder
    private var hero: some View {
        if let image = headline.imageURL {
            ContentImage(url: image)
        } else {
            LogoTile(name: headline.source, color: NewsSource.named(headline.source)?.color ?? .accentColor)
        }
    }

    @ViewBuilder
    private var text: some View {
        switch origin {
        case .story(let story):
            HTMLBody(html: story.body.map { "<p>" + $0(AppLanguage.current == .danish) + "</p>" }.joined()) { text in
                let id = SavedItem.id(for: headline)
                if !list.contains(id) {
                    list.save(headline)
                }
                list.addHighlight(text, to: id)
            }
        case .move(let slug):
            Text("The figure in the headline is the change since the previous close, taken from the app's own list of Danish shares when the article was made. The company page has the current price, the announcements and the estimates.")
            if let company = MediaBarometer.stocks(MarketDesk.shared.stocks)[slug]?.company?.summary.company {
                NavigationLink {
                    CompanyView(company: company)
                } label: {
                    row(symbol: "building.2", title: Text(verbatim: company.name))
                }
                .buttonStyle(.plain)
            }
        case .announcement:
            Text("The headline builds on the company's own announcement, which the app reads from Inderes. The full text is in the announcement.")
            if let release {
                NavigationLink {
                    ContentDetail(hit: release)
                } label: {
                    row(symbol: "megaphone.fill", title: Text("Open the announcement"))
                }
                .buttonStyle(.plain)
            }
        case .figures:
            Text("The figure in the headline comes from the market data the app already shows: the index from Inderes, currencies from the ECB, the Danish rate from Danmarks Statistik and bitcoin from Coinbase.")
        }
    }

    private var note: some View {
        Group {
            switch origin {
            case .story:
                Text("Written for this repository. The outlet and the companies in it are invented.")
            default:
                Text("Built by a template from real figures and announcements. The outlet is invented.")
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private func row(symbol: String, title: Text) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(.tint)
                .frame(width: 24)
            title
                .font(.headline)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .panel()
        .contentShape(.rect)
    }
}
