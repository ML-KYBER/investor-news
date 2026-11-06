import SwiftUI

enum AppTab: Hashable {
    case hca, news, markets
}

struct ContentView: View {
    @Environment(\.locale) private var locale
    @State private var opened: SearchHit?
    @State private var tab = AppTab.news
    @State private var live = LiveChannelPlayer.shared
    @State private var reminders = ReminderRouter.shared
    @State private var play = NewsPlay.shared

    var body: some View {
        TabView(selection: $tab) {
            Tab(title("News"), systemImage: "newspaper", value: .news) {
                NewsView()
            }
            Tab("HCA", systemImage: "play.rectangle.on.rectangle", value: .hca) {
                HCAView()
            }
            Tab(title("Markets"), systemImage: "chart.line.uptrend.xyaxis", value: .markets) {
                MarketsView()
            }
        }
        .background(TabBarHook())
        .overlay {
            LiveMiniPlayer()
        }
        .overlay {
            NewsPlayOverlay()
        }
        .sheet(isPresented: $live.isExpanded) {
            LiveTVView()
        }
        .fullScreenCover(isPresented: $play.isPlaying) {
            NewsReels()
        }
        .onChange(of: reminders.contentID, initial: true) {
            guard let id = reminders.contentID else { return }
            reminders.contentID = nil
            Task {
                opened = try? await InderesAPI.content(id: id)
            }
        }
        .onOpenURL { url in
            guard url.scheme == "hca", url.host() == "content", let id = url.pathComponents.dropFirst().first else { return }
            Task {
                opened = try? await InderesAPI.content(id: id)
            }
        }
        .sheet(item: $opened) { hit in
            NavigationStack {
                ContentDetail(hit: hit)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) {
                                opened = nil
                            }
                        }
                    }
            }
        }
    }
}

extension ContentView {
    private func title(_ key: String.LocalizationValue) -> String {
        String(localized: LocalizedStringResource(key, locale: locale))
    }
}

private struct ContentDetail: View {
    let hit: SearchHit

    var body: some View {
        switch hit {
        case .presentation(let presentation), .video(let presentation):
            PresentationDetailView(presentation: presentation)
        case .comment(let comment):
            ReportDetailView(report: comment, showsImage: false)
        case .report(let report):
            ReportDetailView(report: report)
        }
    }
}

#Preview {
    ContentView()
}
