import SwiftUI

struct NewsReels: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store = NewsStore.shared
    @AppStorage(NewsCountry.storageKey) private var country = NewsCountry.denmark
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""
    @AppStorage(NewsTopic.hiddenKey) private var hiddenTopics = ""
    @AppStorage(NewsSource.freeOnlyKey) private var freeOnly = false
    @AppStorage(NewsSource.stocksOnlyKey) private var stocksOnly = false
    @State private var stories: [NewsItem] = []

    var body: some View {
        let title: LocalizedStringKey = stocksOnly ? "Stocks" : "News"
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(stories) { item in
                        NewsReel(item: item)
                            .containerRelativeFrame([.horizontal, .vertical])
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .ignoresSafeArea()
            .background(.black)
            .overlay {
                if stories.isEmpty {
                    if store.hasLoaded {
                        ContentUnavailableView("No news yet", systemImage: "newspaper")
                    } else {
                        ProgressView()
                    }
                }
            }
            .overlay(alignment: .top) {
                ZStack {
                    Text(title)
                        .font(.headline)
                        .shadow(color: .black.opacity(0.4), radius: 6)
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.headline)
                                .frame(width: 32, height: 32)
                        }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .accessibilityLabel("Close")
                        Spacer()
                    }
                }
                .padding(.horizontal)
            }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .onAppear(perform: fill)
        .onChange(of: store.hasLoaded) {
            if stories.isEmpty {
                fill()
            }
        }
    }

    private func fill() {
        let shown = NewsItem.visible(store.items(for: country), hiddenSources: hiddenSources, hiddenTopics: hiddenTopics, freeOnly: freeOnly, stocksOnly: stocksOnly)
        let top = NewsItem.topStories(shown, count: 5)
        let ids = Set(top.map(\.id))
        stories = top + shown.filter { !ids.contains($0.id) }
    }
}

private struct NewsReel: View {
    let item: NewsItem
    @Environment(\.locale) private var locale

    var body: some View {
        let source = NewsSource.named(item.source) ?? NewsSource.hca
        ZStack(alignment: .bottomLeading) {
            Color.clear
                .overlay {
                    if item.imageURL != nil {
                        ContentImage(url: item.imageURL)
                    } else {
                        LogoTile(name: source.name, color: source.color)
                    }
                }
                .clipped()
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.45), location: 0),
                    .init(color: .clear, location: 0.22),
                    .init(color: .clear, location: 0.42),
                    .init(color: .black.opacity(0.92), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 16) {
                ReelLink(item: item) {
                    VStack(alignment: .leading, spacing: 14) {
                        if case .external(let headline) = item, headline.isSample {
                            DemoBadge()
                        }
                        HStack(spacing: 10) {
                            LogoTile(name: source.name, color: source.color)
                                .frame(width: 36, height: 36)
                                .clipShape(.rect(cornerRadius: 9))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(verbatim: item.source)
                                    .font(.subheadline.weight(.semibold))
                                HStack(spacing: 8) {
                                    Text(verbatim: time)
                                    tag
                                    if item.isPaywalled {
                                        Image(systemName: "lock.fill")
                                            .accessibilityLabel("Paywall")
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.8))
                            }
                        }
                        Text(verbatim: item.title)
                            .font(.title.weight(.bold))
                            .multilineTextAlignment(.leading)
                            .lineLimit(7)
                            .minimumScaleFactor(0.8)
                    }
                }
                Coverage(item: item)
                HStack(spacing: 12) {
                    ReelLink(item: item) {
                        Label("Read", systemImage: "arrow.up.right")
                            .font(.headline)
                            .padding(.horizontal, 22)
                            .frame(height: 48)
                            .background(.tint, in: .capsule)
                    }
                    if case .external(let headline) = item, !headline.isSample {
                        ShareLink(item: headline.url) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.headline)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.bottom, 54)
        }
    }

    private var time: String {
        let style: Date.FormatStyle = Calendar.current.isDateInToday(item.date) ? .dateTime.hour().minute() : .dateTime.weekday(.abbreviated).hour().minute()
        return item.date.formatted(style.locale(locale))
    }

    private var tag: some View {
        Group {
            if let company = item.company {
                Text(verbatim: company)
            } else {
                Text(item.topic.title)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(.white.opacity(0.18), in: .capsule)
    }
}

private struct ReelLink<Content: View>: View {
    let item: NewsItem
    @ViewBuilder let label: () -> Content

    var body: some View {
        NavigationLink {
            switch item {
            case .hca(let report):
                ReportDetailView(report: report, showsImage: false)
            case .external(let headline):
                ArticleView(headline: headline)
            }
        } label: {
            label()
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
