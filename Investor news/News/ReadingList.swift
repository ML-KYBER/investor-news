import CryptoKit
import SwiftUI
import WebKit

nonisolated struct Highlight: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let text: String
    let createdAt: Date
}

nonisolated struct SavedItem: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, Sendable {
        case article, report
    }

    let id: String
    let kind: Kind
    let title: String
    let source: String
    let date: Date
    let url: URL?
    let imageURL: URL?
    let report: Report?
    let headline: Headline?
    var savedAt: Date
    var readAt: Date?
    var highlights: [Highlight] = []
    var hasOffline = false

    static func id(for headline: Headline) -> String { "article-" + headline.url.absoluteString }
    static func id(for report: Report) -> String { "report-" + report.id }

    static func == (lhs: SavedItem, rhs: SavedItem) -> Bool {
        lhs.id == rhs.id && lhs.savedAt == rhs.savedAt && lhs.readAt == rhs.readAt && lhs.highlights == rhs.highlights && lhs.hasOffline == rhs.hasOffline
    }
}

private nonisolated struct StoredItem: Decodable {
    let item: SavedItem?

    init(from decoder: any Decoder) throws {
        item = try? SavedItem(from: decoder)
    }
}

@Observable
final class ReadingList {
    static let shared = ReadingList()

    private(set) var items: [SavedItem] = []
    @ObservationIgnored private var isUnreadable = false

    private static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "ReadingList")
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    private static var file: URL { folder.appending(path: "items.json") }

    private static let minimumArchive = 20_000

    init() {
        if load() {
            pruneArchives()
        }
    }

    private func load() -> Bool {
        let file = Self.file
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { return true }
        guard let data = try? Data(contentsOf: file) else {
            isUnreadable = true
            return false
        }
        isUnreadable = false
        let broken = Self.folder.appending(path: "items-broken-\(Int(Date.now.timeIntervalSince1970)).json")
        guard let stored = try? JSONDecoder().decode([StoredItem].self, from: data) else {
            try? FileManager.default.moveItem(at: file, to: broken)
            return true
        }
        var loaded = stored.compactMap(\.item)
        if loaded.count < stored.count {
            try? FileManager.default.copyItem(at: file, to: broken)
        }
        for index in loaded.indices where loaded[index].kind == .article && loaded[index].hasOffline && Self.archiveSize(for: loaded[index].id) < Self.minimumArchive {
            loaded[index].hasOffline = false
        }
        let ids = Set(loaded.map(\.id))
        items = loaded + items.filter { !ids.contains($0.id) }
        return true
    }

    var unread: [SavedItem] { items.filter { $0.readAt == nil }.sorted { $0.savedAt > $1.savedAt } }
    var read: [SavedItem] { items.filter { $0.readAt != nil }.sorted { ($0.readAt ?? $0.savedAt) > ($1.readAt ?? $1.savedAt) } }
    var highlighted: [SavedItem] { items.filter { !$0.highlights.isEmpty }.sorted { ($0.highlights.last?.createdAt ?? .distantPast) > ($1.highlights.last?.createdAt ?? .distantPast) } }

    func item(_ id: String) -> SavedItem? {
        items.first { $0.id == id }
    }

    func contains(_ id: String) -> Bool {
        items.contains { $0.id == id }
    }

    @discardableResult
    func save(_ headline: Headline, fetchArchive: Bool = true) -> SavedItem {
        let id = SavedItem.id(for: headline)
        if let existing = item(id) { return existing }
        let item = SavedItem(id: id, kind: .article, title: headline.title, source: headline.source, date: headline.date, url: headline.url, imageURL: headline.imageURL, report: nil, headline: headline, savedAt: .now)
        items.append(item)
        persist()
        if fetchArchive, !headline.isSample {
            ArchiveFetcher.shared.fetch(item)
        }
        return item
    }

    @discardableResult
    func save(_ report: Report) -> SavedItem {
        let id = SavedItem.id(for: report)
        if let existing = item(id) { return existing }
        let source = report.company?.name ?? report.publishers?.first?.name ?? NewsSource.hca.name
        let item = SavedItem(id: id, kind: .report, title: report.title, source: source, date: report.createdAt, url: report.reportUrl, imageURL: report.imgUrl, report: report, headline: nil, savedAt: .now, hasOffline: !(report.htmlBody ?? "").isEmpty)
        items.append(item)
        persist()
        return item
    }

    func remove(_ id: String) {
        items.removeAll { $0.id == id }
        Self.removeArchive(for: id)
        persist()
    }

    func markRead(_ id: String, read: Bool = true) {
        guard let index = items.firstIndex(where: { $0.id == id }), (items[index].readAt != nil) != read else { return }
        items[index].readAt = read ? .now : nil
        persist()
    }

    func addHighlight(_ text: String, to id: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let index = items.firstIndex(where: { $0.id == id }), !items[index].highlights.contains(where: { $0.text == clean }) else { return }
        items[index].highlights.append(Highlight(id: UUID().uuidString, text: clean, createdAt: .now))
        persist()
    }

    func removeHighlight(_ highlightID: String, from id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].highlights.removeAll { $0.id == highlightID }
        persist()
    }

    static func archiveURL(for id: String) -> URL {
        let name = SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
        return folder.appending(path: name + ".webarchive")
    }

    private static func legacyArchiveURL(for id: String) -> URL {
        let name = id.data(using: .utf8)!.base64EncodedString().replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "+", with: "-").prefix(180)
        return folder.appending(path: String(name) + ".webarchive")
    }

    private static func removeArchive(for id: String) {
        try? FileManager.default.removeItem(at: archiveURL(for: id))
        try? FileManager.default.removeItem(at: legacyArchiveURL(for: id))
    }

    private static func archiveSize(for id: String) -> Int {
        [archiveURL(for: id), legacyArchiveURL(for: id)].lazy.compactMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }.first ?? 0
    }

    func archive(for id: String) -> Data? {
        let data = (try? Data(contentsOf: Self.archiveURL(for: id))) ?? (try? Data(contentsOf: Self.legacyArchiveURL(for: id)))
        return data.flatMap { $0.count >= Self.minimumArchive ? $0 : nil }
    }

    @discardableResult
    func storeArchive(_ data: Data, for id: String) -> Bool {
        guard data.count >= Self.minimumArchive, data.count * 2 >= Self.archiveSize(for: id), let index = items.firstIndex(where: { $0.id == id }) else { return false }
        var url = Self.archiveURL(for: id)
        guard (try? data.write(to: url, options: .atomic)) != nil else { return false }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        try? FileManager.default.removeItem(at: Self.legacyArchiveURL(for: id))
        items[index].hasOffline = true
        persist()
        return true
    }

    private func pruneArchives() {
        let cutoff = Date.now.addingTimeInterval(-30 * 86_400)
        var isPruned = false
        for index in items.indices where items[index].kind == .article && items[index].hasOffline && (items[index].readAt ?? .distantFuture) < cutoff {
            Self.removeArchive(for: items[index].id)
            items[index].hasOffline = false
            isPruned = true
        }
        if isPruned {
            persist()
        }
    }

    private func persist() {
        guard !isUnreadable || load() else { return }
        try? JSONEncoder().encode(items).write(to: Self.file, options: .atomic)
    }
}

@Observable
final class ArchiveFetcher: NSObject, WKNavigationDelegate {
    static let shared = ArchiveFetcher()

    private(set) var pending: Set<String> = []
    private var views: [ObjectIdentifier: (id: String, view: WKWebView)] = [:]
    private var queue: [SavedItem] = []

    func fetch(_ item: SavedItem) {
        guard item.kind == .article, item.url != nil, !pending.contains(item.id) else { return }
        pending.insert(item.id)
        if views.count < 2 {
            start(item)
        } else {
            queue.append(item)
        }
    }

    private func start(_ item: SavedItem) {
        guard let url = item.url else { return }
        let configuration = WKWebViewConfiguration()
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: configuration)
        view.navigationDelegate = self
        views[ObjectIdentifier(view)] = (item.id, view)
        view.load(URLRequest(url: url, timeoutInterval: 30))
        Task {
            try? await Task.sleep(for: .seconds(45))
            finish(view, store: true)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task {
            try? await Task.sleep(for: .seconds(2))
            finish(webView, store: true)
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        finish(webView, store: false)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        finish(webView, store: false)
    }

    private func finish(_ webView: WKWebView, store: Bool) {
        guard let entry = views.removeValue(forKey: ObjectIdentifier(webView)) else { return }
        if store {
            webView.createWebArchiveData { result in
                if case .success(let data) = result {
                    ReadingList.shared.storeArchive(data, for: entry.id)
                }
                self.pending.remove(entry.id)
            }
        } else {
            pending.remove(entry.id)
        }
        if !queue.isEmpty {
            start(queue.removeFirst())
        }
    }
}

final class HighlightingWebView: WKWebView {
    var onHighlight: ((String) -> Void)?

    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard onHighlight != nil else { return }
        let action = UIAction(title: String(localized: "Highlight"), image: UIImage(systemName: "highlighter")) { [weak self] _ in
            self?.evaluateJavaScript("window.getSelection().toString()") { result, _ in
                if let text = result as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self?.onHighlight?(text)
                }
            }
        }
        builder.insertChild(UIMenu(options: .displayInline, children: [action]), atStartOfMenu: .standardEdit)
    }
}
