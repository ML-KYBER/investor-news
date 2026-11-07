import SwiftUI
import WebKit

struct WebSheet: View {
    let title: String
    let url: URL?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            WebContainer(url: url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .close) {
                            dismiss()
                        }
                    }
                }
        }
    }
}

struct WebContainer: UIViewRepresentable {
    let url: URL?
    var archive: Data? = nil
    var onReady: ((WKWebView) -> Void)? = nil
    var onHighlight: ((String) -> Void)? = nil

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let webView = HighlightingWebView(frame: .zero, configuration: configuration)
        webView.onHighlight = onHighlight
        if let archive, let url {
            webView.load(archive, mimeType: "application/x-webarchive", characterEncodingName: "utf-8", baseURL: url)
        } else if let url {
            webView.load(URLRequest(url: url))
        }
        if let onReady {
            Task { @MainActor in
                onReady(webView)
            }
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}
