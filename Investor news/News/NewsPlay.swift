import SwiftUI
import UIKit

@Observable
final class NewsPlay {
    static let shared = NewsPlay()
    static let reach: CGFloat = 70

    var anchor: CGRect?
    var isArmed = false
    var isPlaying = false

    @ObservationIgnored private let hold = NewsHold()
    @ObservationIgnored private weak var bar: UITabBar?

    var isInstalled: Bool {
        bar != nil
    }

    func install(on bar: UITabBar) {
        guard self.bar !== bar else { return }
        self.bar = bar
        let press = UILongPressGestureRecognizer(target: hold, action: #selector(NewsHold.handle(_:)))
        press.minimumPressDuration = 0.3
        press.allowableMovement = 24
        press.cancelsTouchesInView = false
        press.delegate = hold
        bar.addGestureRecognizer(press)
    }
}

final class NewsHold: NSObject, UIGestureRecognizerDelegate {
    private var start = CGPoint.zero
    private let impact = UIImpactFeedbackGenerator(style: .medium)
    private let selection = UISelectionFeedbackGenerator()

    @objc func handle(_ press: UILongPressGestureRecognizer) {
        guard let bar = press.view else { return }
        let play = NewsPlay.shared
        let point = press.location(in: nil)
        switch press.state {
        case .began:
            guard let item = Self.newsItem(in: bar, at: press.location(in: bar)) else { return }
            start = point
            impact.impactOccurred()
            withAnimation(.spring(duration: 0.35, bounce: 0.25)) {
                play.anchor = bar.convert(item, to: nil)
            }
        case .changed:
            guard play.anchor != nil else { return }
            let isArmed = start.y - point.y > NewsPlay.reach
            if isArmed != play.isArmed {
                selection.selectionChanged()
                withAnimation(.snappy) {
                    play.isArmed = isArmed
                }
            }
        case .ended:
            guard play.anchor != nil else { return }
            let launches = play.isArmed
            withAnimation(.snappy) {
                play.anchor = nil
                play.isArmed = false
            }
            if launches {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                play.isPlaying = true
            }
        default:
            withAnimation(.snappy) {
                play.anchor = nil
                play.isArmed = false
            }
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let bar = gestureRecognizer.view else { return false }
        return Self.newsItem(in: bar, at: gestureRecognizer.location(in: bar)) != nil
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }

    private static func newsItem(in bar: UIView, at point: CGPoint) -> CGRect? {
        let limit = bar.bounds.width / 2
        let frames: [CGRect] = controls(in: bar).map { control in
            control.convert(control.bounds, to: bar)
        }
        let buttons = frames.filter { frame in
            frame.width > 30 && frame.height > 30 && frame.width < limit
        }
        if let first = buttons.min(by: { $0.minX < $1.minX }) {
            return first.contains(point) ? first : nil
        }
        guard point.x < bar.bounds.width / 3 else { return nil }
        return CGRect(x: point.x - 34, y: 0, width: 68, height: bar.bounds.height)
    }

    private static func controls(in view: UIView) -> [UIControl] {
        view.subviews.flatMap { subview -> [UIControl] in
            guard !subview.isHidden, subview.alpha > 0.01 else { return [] }
            if let control = subview as? UIControl {
                return [control]
            }
            return controls(in: subview)
        }
    }
}

struct TabBarHook: UIViewRepresentable {
    func makeUIView(context: Context) -> HookView {
        HookView()
    }

    func updateUIView(_ view: HookView, context: Context) {}

    final class HookView: UIView {
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) {
            super.init(coder: coder)
            isUserInteractionEnabled = false
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            Task { @MainActor in
                self.install()
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            install()
        }

        private func install() {
            guard !NewsPlay.shared.isInstalled, let root = window?.rootViewController, let bar = Self.tabBar(in: root) else { return }
            NewsPlay.shared.install(on: bar)
        }

        private static func tabBar(in controller: UIViewController) -> UITabBar? {
            if let tabs = controller as? UITabBarController {
                return tabs.tabBar
            }
            for child in controller.children {
                if let bar = tabBar(in: child) {
                    return bar
                }
            }
            return nil
        }
    }
}

struct NewsPlayOverlay: View {
    @State private var play = NewsPlay.shared

    var body: some View {
        GeometryReader { _ in
            if let anchor = play.anchor {
                let width = max(anchor.width, 64)
                let height = anchor.height + 112
                VStack(spacing: 4) {
                    Image(systemName: "play.fill")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(play.isArmed ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
                        .frame(width: 52, height: 52)
                        .background(play.isArmed ? AnyShapeStyle(.tint) : AnyShapeStyle(.tint.opacity(0.15)), in: .circle)
                        .scaleEffect(play.isArmed ? 1.12 : 1)
                    Image(systemName: "chevron.compact.up")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .opacity(play.isArmed ? 0 : 1)
                    Spacer(minLength: 0)
                    Image(systemName: "newspaper.fill")
                        .font(.title3)
                        .foregroundStyle(.tint)
                }
                .padding(.vertical, 8)
                .frame(width: width, height: height)
                .glassEffect(.regular, in: .capsule)
                .position(x: anchor.midX, y: anchor.maxY - height / 2)
                .transition(.scale(scale: 0.5, anchor: .bottom).combined(with: .opacity))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
