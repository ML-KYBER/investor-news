import SwiftUI
import WebKit

struct LiveChannel: Identifiable, Equatable {
    let name: String
    let channel: String
    let logo: String
    let color: Color

    var id: String { channel }

    static let all = [
    ]
}

struct LiveTVShelf: View {
    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(LiveChannel.all) { channel in
                    NavigationLink {
                        LiveTVView(channel: channel)
                    } label: {
                        LiveChannelTile(channel: channel)
                    }
                    .buttonStyle(.plain)
                    .containerRelativeFrame(.horizontal, count: 5, span: 2, spacing: 12)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
    }
}

struct LiveTVView: View {
    @State var channel: LiveChannel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                LivePlayer(channel: channel.channel)
                    .id(channel.id)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .background(.black)
                    .clipShape(.rect(cornerRadius: 16))

                VStack(alignment: .leading, spacing: 10) {
                    Text("Other channels")
                        .font(.footnote.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                    VStack(spacing: 12) {
                        ForEach(Array(LiveChannel.all.filter { $0 != channel }.enumerated()), id: \.element.id) { index, other in
                            if index > 0 {
                                Divider()
                            }
                            Button {
                                channel = other
                            } label: {
                                HStack(spacing: 12) {
                                    LogoTile(logo: other.logo, color: other.color)
                                        .frame(width: 72, height: 40)
                                        .clipShape(.rect(cornerRadius: 8))
                                    Text(verbatim: other.name)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer(minLength: 0)
                                    LiveBadge()
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .panel()
                }
            }
            .padding()
        }
        .background(Color(.canvas))
        .navigationTitle(Text(verbatim: channel.name))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LiveChannelTile: View {
    let channel: LiveChannel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LogoTile(logo: channel.logo, color: channel.color)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
                .overlay(alignment: .topLeading) {
                    LiveBadge()
                        .padding(6)
                }
            Text(verbatim: channel.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 2)
        }
        .contentShape(.rect)
    }
}

private struct LivePlayer: UIViewRepresentable {
    let channel: String

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.preferences.isElementFullscreenEnabled = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.isScrollEnabled = false
        webView.loadHTMLString(
            """
            <!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
            <style>html, body { margin: 0; height: 100%; background: #000; } iframe { position: fixed; inset: 0; width: 100%; height: 100%; border: 0; }</style>
            </head><body><iframe src="https://www.youtube.com/embed/live_stream?channel=\(channel)&autoplay=1&playsinline=1&rel=0" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe></body></html>
            """,
            baseURL: URL(string: "https://www.hcandersencapital.dk")
        )
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}
