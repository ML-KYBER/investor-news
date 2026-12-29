import SwiftUI
import WebKit

struct SaveButton: View {
    let id: String
    let save: () -> Void
    @State private var list = ReadingList.shared

    var body: some View {
        let isSaved = list.contains(id)
        Button {
            withAnimation(.snappy) {
                if isSaved {
                    list.remove(id)
                } else {
                    save()
                }
            }
        } label: {
            Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityLabel(Text(isSaved ? "Remove from reading list" : "Save for later"))
        .sensoryFeedback(.success, trigger: isSaved)
    }
}

struct HighlightsButton: View {
    let id: String
    @State private var list = ReadingList.shared
    @State private var isShowing = false

    var body: some View {
        if let item = list.item(id), !item.highlights.isEmpty {
            Button {
                isShowing = true
            } label: {
                Image(systemName: "highlighter")
            }
            .accessibilityLabel(Text("Highlights"))
            .sheet(isPresented: $isShowing) {
                HighlightsSheet(id: id)
            }
        }
    }
}

struct ReadingListRow: View {
    @State private var list = ReadingList.shared

    var body: some View {
        if !list.items.isEmpty {
            NavigationLink {
                ReadingListPage()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: list.unread.isEmpty ? "bookmark" : "bookmark.fill")
                    Text("Reading list")
                    if !list.unread.isEmpty {
                        Text("\(list.unread.count) unread")
                            .foregroundStyle(.tint.opacity(0.7))
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.tint)
                .padding(.leading, 12)
                .padding(.trailing, 10)
                .padding(.vertical, 8)
                .background(.tint.opacity(0.12), in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Reading list"))
        }
    }
}

struct SaveMenuItem: View {
    let item: NewsItem
    @State private var list = ReadingList.shared

    var body: some View {
        let id: String = switch item {
        case .hca(let report): SavedItem.id(for: report)
        case .external(let headline): SavedItem.id(for: headline)
        }
        if list.contains(id) {
            Button("Remove from reading list", systemImage: "bookmark.slash") {
                list.remove(id)
            }
        } else {
            Button("Save for later", systemImage: "bookmark") {
                switch item {
                case .hca(let report): list.save(report)
                case .external(let headline): list.save(headline)
                }
            }
        }
    }
}

struct ReadingListPage: View {
    private enum Tab: Hashable {
        case unread, read, highlights
    }

    @State private var list = ReadingList.shared
    @State private var tab = Tab.unread

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Picker("Reading list", selection: $tab) {
                    Text("Unread").tag(Tab.unread)
                    Text("Read").tag(Tab.read)
                    Text("Highlights").tag(Tab.highlights)
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
                switch tab {
                case .unread:
                    items(list.unread, empty: "Nothing saved yet", hint: "Save articles, announcements and HCA posts with the bookmark, or hold a row.")
                case .read:
                    items(list.read, empty: "Nothing read yet", hint: "Saved items move here when you open them.")
                case .highlights:
                    highlights
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text("Reading list"))
    }

    @ViewBuilder
    private func items(_ items: [SavedItem], empty: LocalizedStringKey, hint: LocalizedStringKey) -> some View {
        if items.isEmpty {
            ContentUnavailableView(empty, systemImage: "bookmark", description: Text(hint))
                .padding(.top, 40)
        } else {
            VStack(spacing: 14) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Divider()
                    }
                    SavedRow(item: item)
                }
            }
            .panel()
        }
    }

    @ViewBuilder
    private var highlights: some View {
        let items = list.highlighted
        if items.isEmpty {
            ContentUnavailableView("No highlights yet", systemImage: "highlighter", description: Text("Select text in an article or announcement and tap Highlight."))
                .padding(.top, 40)
        } else {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 12) {
                    NavigationLink {
                        SavedItemView(item: item)
                    } label: {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: item.title)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                HStack(spacing: 6) {
                                    Text(verbatim: item.source)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if item.headline?.isSample == true {
                                        DemoBadge()
                                    }
                                }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    ForEach(item.highlights) { highlight in
                        HStack(alignment: .top, spacing: 10) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(.tint)
                                .frame(width: 3)
                            Text(verbatim: highlight.text)
                                .font(.subheadline)
                                .textSelection(.enabled)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .contextMenu {
                            ShareLink(item: highlight.text)
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                list.removeHighlight(highlight.id, from: item.id)
                            }
                        }
                    }
                }
                .panel()
            }
        }
    }
}

private struct SavedRow: View {
    let item: SavedItem
    @State private var list = ReadingList.shared
    @State private var fetcher = ArchiveFetcher.shared
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationLink {
            SavedItemView(item: item)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                ContentImage(url: item.imageURL)
                    .frame(width: 72, height: 48)
                    .clipShape(.rect(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: item.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 6) {
                        Text(verbatim: item.source)
                        Text(verbatim: Browse.day(item.date, locale: locale))
                        if item.headline?.isSample == true {
                            DemoBadge()
                        }
                        if item.hasOffline {
                            Image(systemName: "arrow.down.circle.fill")
                                .accessibilityLabel(Text("Available offline"))
                        } else if fetcher.pending.contains(item.id) {
                            ProgressView()
                                .controlSize(.mini)
                        }
                        if !item.highlights.isEmpty {
                            Label("\(item.highlights.count)", systemImage: "highlighter")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(item.readAt == nil ? "Mark as read" : "Mark as unread", systemImage: item.readAt == nil ? "checkmark.circle" : "circle") {
                list.markRead(item.id, read: item.readAt == nil)
            }
            if item.kind == .article {
                Button(item.hasOffline ? "Download again" : "Download for offline", systemImage: "arrow.down.circle") {
                    fetcher.fetch(item)
                }
            }
            if let url = item.url {
                ShareLink(item: url)
            }
            Button("Remove from reading list", systemImage: "bookmark.slash", role: .destructive) {
                list.remove(item.id)
            }
        }
    }
}

struct SavedItemView: View {
    let item: SavedItem
    @State private var list = ReadingList.shared

    var body: some View {
        Group {
            if item.kind == .report, let report = item.report {
                ReportDetailView(report: report, showsImage: false)
            } else if let headline = item.headline {
                ArticleView(headline: headline, archive: list.archive(for: item.id))
            } else {
                ContentUnavailableView("This item is no longer available.", systemImage: "bookmark.slash")
            }
        }
        .onAppear {
            list.markRead(item.id)
        }
    }
}

struct HighlightsSheet: View {
    let id: String
    @State private var list = ReadingList.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let item = list.item(id) {
                    ForEach(item.highlights) { highlight in
                        Text(verbatim: highlight.text)
                            .font(.subheadline)
                            .textSelection(.enabled)
                            .padding(.vertical, 4)
                    }
                    .onDelete { offsets in
                        for offset in offsets {
                            list.removeHighlight(item.highlights[offset].id, from: id)
                        }
                    }
                }
            }
            .navigationTitle("Highlights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
