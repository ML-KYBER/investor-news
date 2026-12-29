import SwiftUI
import WebKit
import WidgetKit

struct Chip: View {
    let title: Text
    var symbol: String?
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol)
                }
                title
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isOn ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.primary))
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary.opacity(0.6)), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct NewsLink<Label: View>: View {
    let item: NewsItem
    @ViewBuilder let label: () -> Label

    var body: some View {
        switch item {
        case .hca(let report):
            NavigationLink {
                ReportDetailView(report: report, showsImage: false)
            } label: {
                label()
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .contextMenu {
                SaveMenuItem(item: item)
            }
        case .external(let headline):
            NavigationLink {
                ArticleView(headline: headline)
            } label: {
                label()
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .contextMenu {
                SaveMenuItem(item: item)
            }
        }
    }
}

struct ArticleView: View {
    let headline: Headline
    var archive: Data? = nil

    var body: some View {
        if headline.isSample {
            SampleArticleView(headline: headline)
        } else {
            WebArticleView(headline: headline, archive: archive)
        }
    }
}

private struct WebArticleView: View {
    let headline: Headline
    var archive: Data? = nil
    @State private var list = ReadingList.shared
    @State private var webView: WKWebView?

    var body: some View {
        let id = SavedItem.id(for: headline)
        WebContainer(url: headline.url, archive: archive, onReady: { webView = $0 }, onHighlight: { text in
            if !list.contains(id) {
                save(id)
            }
            list.addHighlight(text, to: id)
        })
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(Text(verbatim: headline.source))
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                RadarInbox.shared.markRead([RadarEvent.mediaKey(headline.url)])
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    SaveButton(id: id) {
                        save(id)
                    }
                    HighlightsButton(id: id)
                    ShareLink(item: headline.url)
                    Link(destination: headline.url) {
                        Image(systemName: "safari")
                    }
                    .accessibilityLabel("Open in Safari")
                }
            }
    }

    private func save(_ id: String) {
        let isLoaded = archive == nil && webView.map { !$0.isLoading } == true
        list.save(headline, fetchArchive: !isLoaded)
        if isLoaded {
            storeArchive(id)
        }
    }

    private func storeArchive(_ id: String) {
        guard let webView, archive == nil else { return }
        webView.createWebArchiveData { result in
            if case .success(let data) = result, list.storeArchive(data, for: id) {
                return
            }
            if let item = list.item(id) {
                ArchiveFetcher.shared.fetch(item)
            }
        }
    }
}

struct Coverage: View {
    let item: NewsItem
    @State private var isShowingSources = false

    var body: some View {
        let others = item.outlets.dropFirst().compactMap(NewsSource.named)
        if case .external(let headline) = item, !others.isEmpty {
            Button {
                isShowingSources = true
            } label: {
                HStack(spacing: 6) {
                    HStack(spacing: 3) {
                        ForEach(others.prefix(4)) { source in
                            LogoTile(name: source.name, color: source.color)
                                .frame(width: 18, height: 18)
                                .clipShape(.circle)
                                .overlay(Circle().strokeBorder(.quaternary, lineWidth: 0.5))
                        }
                    }
                    Text("Also in \(others.count) outlets")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $isShowingSources) {
                CoverageSheet(headlines: NewsStore.shared.coverage(of: headline))
            }
        }
    }
}

struct CoverageSheet: View {
    let headlines: [Headline]
    @Environment(\.dismiss) private var dismiss
    @State private var path: [URL] = []
    @State private var detent = PresentationDetent.medium

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("\(headlines.count) outlets cover this story")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        if headlines.contains(where: \.isSample) {
                            DemoBadge()
                        }
                    }
                    .padding(.horizontal, 4)
                    DividedRows(items: headlines) { headline in
                        NavigationLink(value: headline.url) {
                            CoverageRow(headline: headline)
                        }
                        .buttonStyle(.plain)
                    }
                    .panel()
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Color(.canvas))
            .navigationTitle("Coverage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
            .navigationDestination(for: URL.self) { url in
                if let headline = headlines.first(where: { $0.url == url }) {
                    ArticleView(headline: headline)
                }
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .onChange(of: path) {
            if !path.isEmpty {
                detent = .large
            }
        }
    }
}

private struct CoverageRow: View {
    let headline: Headline
    @Environment(\.locale) private var locale

    var body: some View {
        let source = NewsSource.named(headline.source)
        HStack(alignment: .top, spacing: 12) {
            LogoTile(name: headline.source, color: source?.color ?? .accentColor)
                .frame(width: 40, height: 40)
                .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(verbatim: headline.source)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                        .lineLimit(1)
                    if let language = source?.language {
                        Text(verbatim: language.uppercased())
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .overlay(Capsule().strokeBorder(.tertiary))
                    }
                    if NewsItem.external(headline).isPaywalled {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Text(verbatim: time)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Text(headline.title)
                    .font(.body.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .contentShape(.rect)
    }

    private var time: String {
        let style: Date.FormatStyle = Calendar.current.isDateInToday(headline.date) ? .dateTime.hour().minute() : .dateTime.weekday(.abbreviated).hour().minute()
        return headline.date.formatted(style.locale(locale))
    }
}

struct NewsCaption: View {
    let item: NewsItem
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 6) {
            switch item {
            case .hca(let report):
                Text(verbatim: "HCA")
                    .font(.caption2.bold())
                    .foregroundStyle(Color(.canvas))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.tint, in: .capsule)
                if let name = report.company?.name {
                    Text(verbatim: name)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
            case .external(let headline):
                Text(verbatim: headline.source)
                    .fontWeight(.semibold)
                    .foregroundStyle(.tint)
                    .lineLimit(1)
                if let language = NewsSource.named(headline.source)?.language {
                    Text(verbatim: language.uppercased())
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .overlay(Capsule().strokeBorder(.tertiary))
                }
            }
            Text(verbatim: item.date.formatted(.dateTime.hour().minute().locale(locale)))
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .font(.caption)
    }
}

struct NewsThumbnail: View {
    let item: NewsItem

    var body: some View {
        if item.imageURL != nil {
            ContentImage(url: item.imageURL)
        } else if let source = NewsSource.named(item.source) {
            LogoTile(name: source.name, color: source.color)
        } else {
            Color.accentColor
        }
    }
}

struct LogoTile: View {
    let name: String
    let color: Color
    @Environment(\.self) private var environment

    var body: some View {
        if name == NewsSource.hca.name {
            color
                .overlay {
                    Image("NewsLogoHCA")
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(0.6)
                }
                .accessibilityHidden(true)
        } else {
            let paint = paint
            GeometryReader { proxy in
                let side = min(proxy.size.width, proxy.size.height)
                let isWide = proxy.size.width > proxy.size.height * 1.3
                VStack(alignment: .leading, spacing: side * 0.07) {
                    if isWide, side > 60 {
                        Capsule()
                            .fill(paint.ink.opacity(0.55))
                            .frame(width: side * 0.16, height: side * 0.025)
                    }
                    Text(verbatim: isWide ? Self.stacked(name) : Self.monogram(name))
                        .font(.system(size: side * (isWide ? 0.21 : 0.44), weight: .bold, design: .serif))
                        .multilineTextAlignment(isWide && side > 60 ? .leading : .center)
                        .lineLimit(isWide ? 3 : 1)
                        .minimumScaleFactor(0.35)
                }
                .foregroundStyle(paint.ink)
                .padding(side * (isWide ? 0.13 : 0.1))
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: isWide && side > 60 ? .bottomLeading : .center)
            }
            .background {
                paint.fill
                    .overlay(LinearGradient(colors: [.white.opacity(0.14), .clear, .black.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .accessibilityHidden(true)
        }
    }

    private var paint: (fill: Color, ink: Color) {
        let resolved = color.resolve(in: environment)
        let luminance = 0.2126 * resolved.linearRed + 0.7152 * resolved.linearGreen + 0.0722 * resolved.linearBlue
        guard luminance > 0.85 else { return (color, luminance > 0.4 ? .black.opacity(0.85) : .white) }
        return (Self.shades[name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % Self.shades.count], .white)
    }

    private static let shades = [
        Color(red: 0.106, green: 0.224, blue: 0.373), Color(red: 0.255, green: 0.345, blue: 0.408), Color(red: 0.153, green: 0.353, blue: 0.341), Color(red: 0.404, green: 0.267, blue: 0.294),
        Color(red: 0.341, green: 0.325, blue: 0.267), Color(red: 0.286, green: 0.271, blue: 0.424), Color(red: 0.133, green: 0.337, blue: 0.443), Color(red: 0.420, green: 0.329, blue: 0.231),
    ]

    private static func parts(_ name: String) -> [String] {
        name.replacing(/(\p{Ll}{2})(\p{Lu})/) { "\($0.1) \($0.2)" }.split(separator: " ").map(String.init)
    }

    private static func stacked(_ name: String) -> String {
        let words = name.split(separator: " ")
        guard words.count > 1 else { return name }
        return words.count > 3 ? name : words.first == "The" && words.count == 3 ? "The \(words[1])\n\(words[2])" : words.joined(separator: "\n")
    }

    static func monogram(_ name: String) -> String {
        let words = parts(name).filter { $0 != "The" }
        guard let first = words.first else { return name }
        if first.count <= 4, first == first.uppercased() {
            return first
        }
        return words.prefix(2).compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}
