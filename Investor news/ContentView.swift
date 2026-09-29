import SwiftUI

struct ContentView: View {
    @Environment(\.locale) private var locale
    @State private var opened: SearchHit?

    var body: some View {
        TabView {
            Tab(title("Today"), systemImage: "calendar") {
                TodayView()
            }
            Tab(title("Presentations"), systemImage: "tv") {
                PresentationsView()
            }
            Tab(title("Research"), systemImage: "doc.text.magnifyingglass") {
                ResearchView()
            }
            Tab(title("Markets"), systemImage: "chart.line.uptrend.xyaxis") {
                MarketsView()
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
