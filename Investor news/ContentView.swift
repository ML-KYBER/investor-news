import SwiftUI

enum AppTab: Hashable {
    case today, hca, news, markets
}

extension EnvironmentValues {
    @Entry var selectTab: (AppTab) -> Void = { _ in }
}

struct ContentView: View {
    @Environment(\.locale) private var locale
    @State private var opened: SearchHit?
    @State private var tab = AppTab.today

    var body: some View {
        TabView(selection: $tab) {
            Tab(title("Today"), systemImage: "calendar", value: .today) {
                TodayView()
            }
            Tab("HCA", systemImage: "play.rectangle.on.rectangle", value: .hca) {
                HCAView()
            }
            Tab(title("News"), systemImage: "newspaper", value: .news) {
                NewsView()
            }
            Tab(title("Markets"), systemImage: "chart.line.uptrend.xyaxis", value: .markets) {
                MarketsView()
            }
        }
        .environment(\.selectTab) { tab = $0 }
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
