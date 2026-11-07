import SwiftUI
import WebKit

struct HTMLBody: View {
    let html: String
    var onHighlight: ((String) -> Void)? = nil
    @State private var height: CGFloat = 0
    @State private var link: URL?

    var body: some View {
        HTMLWebView(html: html, height: $height, onHighlight: onHighlight) { link = $0 }
            .frame(height: max(height, 1))
            .sheet(isPresented: Binding(get: { link != nil }, set: { if !$0 { link = nil } })) {
                WebSheet(title: link?.host() ?? "", url: link)
            }
    }
}

private struct HTMLWebView: UIViewRepresentable {
    let html: String
    @Binding var height: CGFloat
    var onHighlight: ((String) -> Void)? = nil
    let open: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(height: $height, open: open)
    }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "height")
        controller.addUserScript(WKUserScript(
            source: "new ResizeObserver(() => window.webkit.messageHandlers.height.postMessage(document.body.scrollHeight)).observe(document.body)",
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        ))
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        let webView = HighlightingWebView(frame: .zero, configuration: configuration)
        webView.onHighlight = onHighlight
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.navigationDelegate = context.coordinator
        webView.loadHTMLString(Self.document(html), baseURL: URL(string: "https://www.inderes.dk"))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "height")
    }

    private static func document(_ body: String) -> String {
        """
        <!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
        <style>
        :root { color-scheme: light dark; }
        html, body { margin: 0; padding: 0; background: transparent; }
        body { font: -apple-system-body; -webkit-text-size-adjust: 100%; overflow-wrap: break-word; }
        a { color: #0E2040; }
        @media (prefers-color-scheme: dark) { a { color: #9FB6E3; } }
        p { margin: 0 0 1em; }
        img { max-width: 100%; height: auto; border-radius: 8px; }
        table { border-collapse: collapse; width: 100%; }
        td, th { padding: 0; }
        .table-wrapper { overflow-x: auto; }
        </style></head><body>\(body)</body></html>
        """
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        private let height: Binding<CGFloat>
        private let open: (URL) -> Void

        init(height: Binding<CGFloat>, open: @escaping (URL) -> Void) {
            self.height = height
            self.open = open
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if let value = message.body as? Double {
                height.wrappedValue = CGFloat(value)
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
                open(url)
                return .cancel
            }
            return .allow
        }
    }
}
