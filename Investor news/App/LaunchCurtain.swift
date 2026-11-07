import SwiftUI

struct LaunchCurtain: View {
    var onEnter: () -> Void
    var onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0
    @State private var risen: CGFloat = 0
    @State private var titled = false
    @State private var fading = false
    @State private var opened = false
    @State private var zoomed = false
    @State private var gone = false

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width * 0.44, 200)
            let unit = side / Badge.side
            let line = Badge.line * unit
            let path = side - line
            let radius = (Badge.radius - Badge.line / 2) * unit
            let zoom = hypot(proxy.size.width, proxy.size.height) / path * 1.08
            ZStack {
                Curtain(hole: path, radius: radius)
                    .fill(Color(.launchNavy), style: FillStyle(eoFill: true))
                RoundedRectangle(cornerRadius: radius, style: .circular)
                    .fill(Color(.launchNavy))
                    .frame(width: path, height: path)
                    .opacity(opened ? 0 : 1)
                RoundedRectangle(cornerRadius: radius, style: .circular)
                    .trim(from: 0, to: drawn)
                    .stroke(.white, lineWidth: line)
                    .frame(width: path, height: path)
                ZStack(alignment: .topLeading) {
                    Image(.launchMark)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: Badge.mark.width * unit, height: Badge.mark.height * unit)
                        .mask(alignment: .bottom) {
                            LinearGradient(stops: [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .bottom, endPoint: .top)
                                .frame(height: Badge.mark.height * unit * 1.3 * risen)
                        }
                        .offset(x: Badge.mark.minX * unit, y: Badge.mark.minY * unit + (1 - risen) * 8)
                    Image(.launchWordmark)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: Badge.wordmark.width * unit, height: Badge.wordmark.height * unit)
                        .offset(x: Badge.wordmark.minX * unit, y: Badge.wordmark.minY * unit + (titled ? 0 : 8))
                        .opacity(titled ? 1 : 0)
                }
                .frame(width: side, height: side, alignment: .topLeading)
                .opacity(fading ? 0 : 1)
                .scaleEffect(fading ? 1.06 : 1)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .scaleEffect(zoomed ? zoom : 1)
        }
        .ignoresSafeArea()
        .opacity(gone ? 0 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "HC Andersen Capital"))
        .task {
            await run()
        }
    }

    private func run() async {
        let start = ContinuousClock.now
        if reduceMotion {
            drawn = 1
            risen = 1
            titled = true
        } else {
            withAnimation(.easeInOut(duration: 0.9)) {
                drawn = 1
            }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeOut(duration: 0.7)) {
                risen = 1
            }
            try? await Task.sleep(for: .milliseconds(400))
            withAnimation(.easeOut(duration: 0.5)) {
                titled = true
            }
            try? await Task.sleep(for: .milliseconds(550))
        }
        while !NewsStore.shared.hasLoaded, ContinuousClock.now - start < .seconds(3.2) {
            try? await Task.sleep(for: .milliseconds(100))
        }
        onEnter()
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.4)) {
                gone = true
            }
            try? await Task.sleep(for: .milliseconds(450))
        } else {
            withAnimation(.easeIn(duration: 0.2)) {
                fading = true
            }
            withAnimation(.easeIn(duration: 0.3).delay(0.05)) {
                opened = true
            }
            withAnimation(.timingCurve(0.55, 0, 0.25, 1, duration: 0.85).delay(0.05)) {
                zoomed = true
            }
            try? await Task.sleep(for: .milliseconds(950))
        }
        onFinish()
    }
}

private enum Badge {
    static let side: CGFloat = 1023
    static let line: CGFloat = 23
    static let radius: CGFloat = 136
    static let mark = CGRect(x: 94, y: 96, width: 829, height: 523)
    static let wordmark = CGRect(x: 138, y: 684, width: 711, height: 258)
}

private struct Curtain: Shape {
    let hole: CGFloat
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.addRoundedRect(in: CGRect(x: rect.midX - hole / 2, y: rect.midY - hole / 2, width: hole, height: hole), cornerSize: CGSize(width: radius, height: radius), style: .circular)
        return path
    }
}
