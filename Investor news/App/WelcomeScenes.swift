import SwiftUI

struct WelcomeScene: View {
    let page: WelcomePage
    let step: Int

    var body: some View {
        switch page {
        case .welcome: TabsScene(step: step)
        case .news: NewsScene(step: step)
        case .filter: FilterScene(step: step)
        case .play: PlayScene(step: step)
        case .reading: ReadingScene(step: step)
        case .hca: PresentationsScene(step: step)
        case .research: ResearchScene(step: step)
        case .markets: MarketScene(step: step)
        case .live: LiveScene(step: step)
        case .company: CompanyScene(step: step)
        case .radar: RadarScene(step: step)
        case .alerts: AlertsScene(step: step)
        }
    }
}

private struct Stage<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: 330, maxHeight: 400, alignment: .topLeading)
        .background(Color(.canvas), in: .rect(cornerRadius: 32))
        .clipShape(.rect(cornerRadius: 32))
        .overlay {
            RoundedRectangle(cornerRadius: 32)
                .strokeBorder(.quaternary, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.12), radius: 24, y: 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct Bar: View {
    var width: CGFloat?
    var height: CGFloat = 8
    var style: AnyShapeStyle = AnyShapeStyle(.quaternary)

    var body: some View {
        Capsule()
            .fill(style)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

private struct MockPanel<Content: View>: View {
    var padding: CGFloat = 12
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
    }
}

private struct MockSwitch: View {
    let left: LocalizedStringKey
    let right: LocalizedStringKey
    let rightOn: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(left)
                .foregroundStyle(rightOn ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
            Text(right)
                .foregroundStyle(rightOn ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
        }
        .font(.title3.weight(.bold))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

private struct Outlet: View {
    let name: String
    var width: CGFloat = 34
    var height: CGFloat = 22

    var body: some View {
        let source = NewsSource.all.first { $0.name == name }
        LogoTile(logo: source?.logo ?? "", color: source?.color ?? .gray)
            .frame(width: width, height: height)
            .clipShape(.rect(cornerRadius: 6))
    }
}

private struct NewsRowMock: View {
    let outlet: String
    var change: Double?

    var body: some View {
        HStack(spacing: 10) {
            if change != nil {
                Circle()
                    .fill(.quaternary)
                    .frame(width: 30, height: 30)
            } else {
                Outlet(name: outlet)
            }
            VStack(alignment: .leading, spacing: 6) {
                Bar()
                Bar(width: 90, height: 6)
            }
            if let change {
                ChangePill(percent: change)
                    .scaleEffect(0.8)
            }
        }
    }
}

private struct MockTabBar: View {
    var selected: Int?

    private static let tabs: [(String, LocalizedStringKey)] = [
        ("newspaper", "News"),
        ("play.rectangle.on.rectangle", "HCA"),
        ("chart.line.uptrend.xyaxis", "The market"),
        ("dot.radiowaves.left.and.right", "Radar"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(Self.tabs.enumerated()), id: \.offset) { index, tab in
                VStack(spacing: 3) {
                    Image(systemName: tab.0)
                        .font(.system(size: 16, weight: .semibold))
                    Text(tab.1)
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(index == selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background {
                    if index == selected {
                        Capsule()
                            .fill(.quaternary.opacity(0.8))
                    }
                }
            }
        }
        .padding(4)
        .glassEffect(.regular, in: .capsule)
    }
}

private struct TabsScene: View {
    let step: Int

    var body: some View {
        VStack(spacing: 36) {
            RoundedRectangle(cornerRadius: 30)
                .fill(Color(.launchNavy))
                .frame(width: 112, height: 112)
                .overlay {
                    Image(.launchMark)
                        .resizable()
                        .scaledToFit()
                        .padding(28)
                }
                .shadow(color: .black.opacity(0.2), radius: 20, y: 10)
                .scaleEffect(step == 0 ? 0.92 : 1)
            MockTabBar(selected: step % 4)
                .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct NewsScene: View {
    let step: Int

    var body: some View {
        let stocks = step % 2 == 1
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                MockSwitch(left: "News", right: "Stocks", rightOn: stocks)
                MockPanel {
                    LinearGradient(colors: [Color(.launchNavy), .teal.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .aspectRatio(16 / 8, contentMode: .fit)
                        .clipShape(.rect(cornerRadius: 12))
                    HStack(spacing: -8) {
                        Outlet(name: stocks ? "Euroinvestor" : "Børsen")
                        Outlet(name: "Finans")
                        Outlet(name: stocks ? "Børsen" : "DR Penge")
                        Text(verbatim: "+3")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 14)
                    }
                    Bar()
                    Bar(width: 150)
                }
                .id(stocks)
                .transition(.opacity)
                MockPanel {
                    if stocks {
                        NewsRowMock(outlet: "Børsen", change: 2.4)
                        Divider()
                        NewsRowMock(outlet: "Finans", change: -1.1)
                    } else {
                        NewsRowMock(outlet: "Berlingske")
                        Divider()
                        NewsRowMock(outlet: "Euroinvestor")
                    }
                }
            }
        }
    }
}

private struct FilterScene: View {
    let step: Int

    var body: some View {
        let free = step % 2 == 1
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                Capsule()
                    .fill(.quaternary)
                    .frame(width: 36, height: 5)
                    .frame(maxWidth: .infinity)
                Text("Filter")
                    .font(.headline)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(Array(["chart.line.uptrend.xyaxis", "building.2", "globe.europe.africa", "bolt"].enumerated()), id: \.offset) { index, symbol in
                        HStack(spacing: 8) {
                            Image(systemName: symbol)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(index < 2 ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
                            Bar(height: 6, style: index < 2 ? AnyShapeStyle(.white.opacity(0.6)) : AnyShapeStyle(.quaternary))
                        }
                        .padding(10)
                        .background(index < 2 ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)), in: .rect(cornerRadius: 14))
                    }
                }
                MockPanel {
                    Toggle(isOn: .constant(free)) {
                        Label("Free articles only", systemImage: "lock.open")
                            .font(.subheadline.weight(.semibold))
                    }
                    Divider()
                    HStack(spacing: 8) {
                        Image(systemName: "checklist")
                            .foregroundStyle(.tint)
                        Text("Sources")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                Text("Show \(free ? 148 : 214) stories")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(.tint, in: .capsule)
            }
        }
    }
}

private struct PlayScene: View {
    let step: Int

    var body: some View {
        let phase = step % 3
        Stage(padding: 12) {
            ZStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 12) {
                    MockSwitch(left: "News", right: "Stocks", rightOn: false)
                    MockPanel {
                        NewsRowMock(outlet: "Børsen")
                        Divider()
                        NewsRowMock(outlet: "DR Penge")
                        Divider()
                        NewsRowMock(outlet: "Finans")
                    }
                    Spacer(minLength: 0)
                }
                .padding(4)
                .opacity(phase == 0 ? 1 : 0.35)
                VStack(spacing: 10) {
                    HStack(alignment: .bottom, spacing: 0) {
                        VStack(spacing: 14) {
                            Image(systemName: "play.fill")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 48, height: 48)
                                .background(.tint, in: .circle)
                            Image(systemName: "chevron.up")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.secondary)
                            Image(systemName: "newspaper")
                                .font(.headline)
                        }
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity)
                        .glassEffect(.regular, in: .capsule)
                        .opacity(phase == 1 ? 1 : 0)
                        .scaleEffect(phase == 1 ? 1 : 0.5, anchor: .bottom)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "hand.point.up.left.fill")
                                .font(.system(size: 30))
                                .foregroundStyle(.primary)
                                .shadow(color: .black.opacity(0.2), radius: 4)
                                .offset(x: 22, y: phase == 1 ? -40 : 20)
                                .opacity(phase == 1 ? 1 : 0)
                        }
                        Color.clear
                            .frame(maxWidth: .infinity)
                        Color.clear
                            .frame(maxWidth: .infinity)
                        Color.clear
                            .frame(maxWidth: .infinity)
                    }
                    .frame(height: 150, alignment: .bottom)
                    MockTabBar(selected: 0)
                }
                if phase == 2 {
                    StoryCard()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }
}

private struct StoryCard: View {
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [.indigo, Color(.launchNavy), .black], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(0..<5) { index in
                        Capsule()
                            .fill(.white.opacity(index == 0 ? 0.9 : 0.3))
                            .frame(height: 3)
                    }
                }
                Spacer()
                Outlet(name: "Børsen", width: 44, height: 28)
                Bar(height: 12, style: AnyShapeStyle(.white.opacity(0.9)))
                Bar(width: 170, height: 12, style: AnyShapeStyle(.white.opacity(0.9)))
                Bar(width: 120, height: 6, style: AnyShapeStyle(.white.opacity(0.5)))
            }
            .padding(16)
        }
        .clipShape(.rect(cornerRadius: 22))
    }
}

private struct ReadingScene: View {
    let step: Int

    var body: some View {
        let phase = step % 3
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 16) {
                    Image(systemName: "chevron.left")
                    Spacer()
                    Image(systemName: phase >= 1 ? "bookmark.fill" : "bookmark")
                        .foregroundStyle(phase >= 1 ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        .contentTransition(.symbolEffect(.replace))
                        .scaleEffect(phase == 1 ? 1.25 : 1)
                    Image(systemName: "square.and.arrow.up")
                }
                .font(.headline)
                .padding(.horizontal, 4)
                Outlet(name: "Finans")
                Bar(height: 14, style: AnyShapeStyle(.primary.opacity(0.75)))
                Bar(width: 180, height: 14, style: AnyShapeStyle(.primary.opacity(0.75)))
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(0..<6) { index in
                        let marked = phase == 2 && (index == 2 || index == 3)
                        Bar(width: index == 5 ? 140 : nil, height: 7, style: marked ? AnyShapeStyle(Color.yellow.opacity(0.85)) : AnyShapeStyle(.quaternary))
                    }
                }
                .padding(.top, 4)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Image(systemName: "bookmark.fill")
                        .foregroundStyle(.tint)
                    Text("Reading list")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(.green)
                        .opacity(phase >= 1 ? 1 : 0)
                    Text(verbatim: phase >= 1 ? "3" : "2")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                        .frame(minWidth: 22, minHeight: 22)
                        .background(.tint, in: .circle)
                }
                .padding(12)
                .background(Color(.secondarySystemGroupedBackground), in: .capsule)
            }
        }
    }
}

private struct PresentationsScene: View {
    let step: Int

    var body: some View {
        let signedUp = step % 2 == 1
        Stage {
            VStack(alignment: .leading, spacing: 14) {
                MockSwitch(left: "Presentations", right: "Research", rightOn: false)
                LinearGradient(colors: [Color(.launchNavy), .blue.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 16))
                    .overlay(alignment: .topLeading) {
                        TodayBadge()
                            .padding(8)
                    }
                    .overlay(alignment: .bottomLeading) {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(.white)
                                .frame(width: 30, height: 30)
                            VStack(alignment: .leading, spacing: 5) {
                                Bar(width: 110, height: 8, style: AnyShapeStyle(.white.opacity(0.9)))
                                Bar(width: 70, height: 6, style: AnyShapeStyle(.white.opacity(0.6)))
                            }
                        }
                        .padding(10)
                    }
                HStack(spacing: 10) {
                    Label(signedUp ? "Signed up" : "Sign up", systemImage: signedUp ? "checkmark" : "person.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(signedUp ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white))
                        .contentTransition(.symbolEffect(.replace))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(signedUp ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.tint), in: .capsule)
                    Image(systemName: signedUp ? "bell.fill" : "bell")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(signedUp ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        .frame(width: 38, height: 38)
                        .glassEffect(.regular, in: .circle)
                        .contentTransition(.symbolEffect(.replace))
                    Spacer()
                }
                HStack(spacing: 6) {
                    ForEach(0..<4) { index in
                        RoundedRectangle(cornerRadius: 6)
                            .fill(index == step % 4 ? AnyShapeStyle(.tint.opacity(0.35)) : AnyShapeStyle(.quaternary))
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .overlay {
                                if index == step % 4 {
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(.tint, lineWidth: 2)
                                }
                            }
                    }
                }
                HStack(spacing: 8) {
                    Image(systemName: "text.quote")
                        .foregroundStyle(.tint)
                    Bar(height: 6)
                }
            }
        }
    }
}

private struct ResearchScene: View {
    let step: Int

    var body: some View {
        let houses = ["HCA", "ABG", "Nordea", "Analyst Group"]
        Stage {
            VStack(alignment: .leading, spacing: 14) {
                MockSwitch(left: "Presentations", right: "Research", rightOn: true)
                MockPanel {
                    HStack(alignment: .top, spacing: 12) {
                        LinearGradient(colors: [Color(.launchNavy), .teal.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                            .frame(width: 64, height: 86)
                            .clipShape(.rect(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 7) {
                            Bar(height: 9, style: AnyShapeStyle(.primary.opacity(0.7)))
                            Bar(width: 110, height: 9, style: AnyShapeStyle(.primary.opacity(0.7)))
                            Bar(width: 80, height: 6)
                            HStack(spacing: 4) {
                                Image(systemName: "doc.text")
                                Text("Read report")
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.tint, in: .capsule)
                            .padding(.top, 4)
                        }
                    }
                }
                MockPanel {
                    ForEach(0..<3) { index in
                        if index > 0 {
                            Divider()
                        }
                        HStack(spacing: 10) {
                            Image(systemName: "person.crop.circle.fill")
                                .font(.system(size: 30))
                                .foregroundStyle(.tint.opacity(index == step % 3 ? 1 : 0.35))
                            VStack(alignment: .leading, spacing: 5) {
                                Bar(width: 100, height: 7, style: AnyShapeStyle(.primary.opacity(0.6)))
                                Bar(width: 70, height: 5)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                HStack(spacing: 6) {
                    ForEach(Array(houses.enumerated()), id: \.offset) { index, house in
                        Text(verbatim: house)
                            .font(.caption2.weight(.bold))
                            .textCase(.uppercase)
                            .lineLimit(1)
                            .foregroundStyle(index == step % 4 ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.secondary))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(index == step % 4 ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary.opacity(0.7)), in: .capsule)
                    }
                }
            }
        }
    }
}

private struct SessionLine: Shape {
    var points: [CGFloat] = [0.55, 0.62, 0.5, 0.58, 0.44, 0.48, 0.36, 0.4, 0.3, 0.34, 0.22, 0.28, 0.18]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (index, value) in points.enumerated() {
            let point = CGPoint(x: rect.minX + rect.width * CGFloat(index) / CGFloat(points.count - 1), y: rect.minY + rect.height * value)
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }
}

private struct MarketScene: View {
    let step: Int

    var body: some View {
        let focus = step % 3
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                MockPanel {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(verbatim: "C25")
                            .font(.title2.weight(.bold))
                        ChangePill(percent: 0.84)
                    }
                    ZStack {
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: 40))
                            path.addLine(to: CGPoint(x: 400, y: 40))
                        }
                        .stroke(.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        SessionLine()
                            .trim(from: 0, to: step == 0 ? 0.3 : 1)
                            .stroke(.green, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    }
                    .frame(height: 70)
                    .clipped()
                }
                MockPanel {
                    ForEach(Array(["arrow.up.right", "building.2", "calendar"].enumerated()), id: \.offset) { index, symbol in
                        if index > 0 {
                            Divider()
                        }
                        HStack(spacing: 10) {
                            Image(systemName: symbol)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(index == 0 ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                                .frame(width: 18)
                            Bar(height: 7, style: AnyShapeStyle(.primary.opacity(index == focus ? 0.6 : 0.2)))
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(index == focus ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                        }
                        .padding(.vertical, 2)
                        .background {
                            if index == focus {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(.tint.opacity(0.1))
                                    .padding(-5)
                            }
                        }
                    }
                }
                HStack(spacing: 6) {
                    ForEach(Array(["HCA clients", "C25", "Your stocks"].enumerated()), id: \.offset) { index, title in
                        Text(LocalizedStringKey(title))
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .foregroundStyle(index == focus ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.primary))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(index == focus ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary.opacity(0.6)), in: .capsule)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(0..<8) { index in
                        let up = [true, true, false, true, false, true, true, false][index]
                        RoundedRectangle(cornerRadius: 8)
                            .fill((up ? Color.green : Color.red).opacity(index % 3 == 0 ? 0.35 : 0.18))
                            .frame(height: 26)
                    }
                }
            }
        }
    }
}

private struct LiveScene: View {
    let step: Int

    var body: some View {
        let playing = step % 2 == 1
        Stage {
            ZStack(alignment: .bottomTrailing) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Live finance")
                        .font(.headline)
                    HStack(spacing: 10) {
                        ForEach(0..<2) { index in
                            LogoTile(logo: "NewsLogoBloomberg", color: Color(red: 0.169, green: 0, blue: 0.843))
                                .aspectRatio(16 / 9, contentMode: .fit)
                                .clipShape(.rect(cornerRadius: 12))
                                .overlay(alignment: .topLeading) {
                                    LiveBadge()
                                        .padding(6)
                                }
                                .overlay {
                                    if playing, index == 0 {
                                        RoundedRectangle(cornerRadius: 12)
                                            .strokeBorder(.tint, lineWidth: 2.5)
                                    }
                                }
                        }
                    }
                    Text("Podcasts")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        ForEach(Array([Color.blue, Color.green, Color(.launchNavy)].enumerated()), id: \.offset) { _, color in
                            color
                                .aspectRatio(1, contentMode: .fit)
                                .clipShape(.rect(cornerRadius: 12))
                                .overlay {
                                    Image(systemName: "waveform")
                                        .font(.title3.weight(.bold))
                                        .foregroundStyle(.white.opacity(0.85))
                                }
                                .overlay(alignment: .bottomTrailing) {
                                    PlayBadge(size: 22)
                                        .padding(5)
                                }
                        }
                    }
                    HStack(spacing: 10) {
                        ToolMock(symbol: "chart.line.text.clipboard", title: "Compare stocks")
                        ToolMock(symbol: "calendar.badge.clock", title: "Results season")
                    }
                }
                if playing {
                    LogoTile(logo: "NewsLogoBloomberg", color: Color(red: 0.169, green: 0, blue: 0.843))
                        .frame(width: 128, height: 72)
                        .clipShape(.rect(cornerRadius: 12))
                        .overlay(alignment: .topLeading) {
                            LiveBadge()
                                .scaleEffect(0.8)
                                .padding(4)
                        }
                        .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
                        .transition(.scale(scale: 0.6, anchor: .bottomTrailing).combined(with: .opacity))
                }
            }
        }
    }
}

private struct ToolMock: View {
    let symbol: String
    let title: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(.tint, in: .rect(cornerRadius: 8))
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
    }
}

private struct CompanyScene: View {
    let step: Int
    @Environment(\.locale) private var locale

    var body: some View {
        let phase = step % 3
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(.quaternary)
                        .frame(width: 34, height: 34)
                    Bar(width: 90, height: 10, style: AnyShapeStyle(.primary.opacity(0.7)))
                    Spacer()
                    HStack(spacing: 14) {
                        Image(systemName: "chart.bar.doc.horizontal")
                        Image(systemName: "wrench.and.screwdriver")
                        Image(systemName: "bell.badge")
                            .foregroundStyle(phase == 2 ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                            .symbolEffect(.bounce, value: phase == 2)
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .glassEffect(.regular, in: .capsule)
                }
                MockPanel {
                    HStack(alignment: .center, spacing: 10) {
                        Bar(width: 110, height: 22, style: AnyShapeStyle(.primary.opacity(0.75)))
                        ChangePill(percent: 2.4)
                        Spacer()
                        Image(systemName: "wrench.and.screwdriver.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(phase >= 1 ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                            .frame(width: 32, height: 32)
                            .glassEffect(phase >= 1 ? .regular.tint(.accentColor) : .regular, in: .circle)
                    }
                    GeometryReader { proxy in
                        let width = proxy.size.width
                        ZStack(alignment: .topLeading) {
                            SessionLine(points: [0.7, 0.62, 0.66, 0.5, 0.56, 0.4, 0.46, 0.34, 0.38, 0.26, 0.3, 0.2])
                                .stroke(.green, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                            if phase == 2 {
                                ForEach([0.27, 0.82], id: \.self) { x in
                                    Rectangle()
                                        .fill(.tint)
                                        .frame(width: 1.5)
                                        .offset(x: width * x)
                                }
                                Text(verbatim: CompanyFormat.percent(4.2, locale: locale, digits: 1, signed: true))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(.tint, in: .capsule)
                                    .offset(x: width * 0.42, y: -4)
                                    .transition(.opacity)
                            }
                        }
                    }
                    .frame(height: 96)
                }
                HStack(spacing: 6) {
                    ForEach(["RSI", "MACD", "MA 50"], id: \.self) { name in
                        Text(verbatim: name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(phase >= 1 ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.secondary))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(phase >= 1 ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary.opacity(0.6)), in: .capsule)
                    }
                }
                .opacity(phase >= 1 ? 1 : 0.4)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(0..<3) { index in
                        VStack(alignment: .leading, spacing: 6) {
                            Bar(width: 40, height: 5)
                            Bar(width: 52, height: 10, style: AnyShapeStyle((index == 1 ? Color.red : Color.green).opacity(0.7)))
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background((index == 1 ? Color.red : Color.green).opacity(0.1), in: .rect(cornerRadius: 12))
                    }
                }
            }
        }
    }
}

private struct RadarScene: View {
    let step: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Stage {
            VStack(alignment: .leading, spacing: 12) {
                ZStack(alignment: .bottomLeading) {
                    Color(.launchNavy)
                    TimelineView(.animation(paused: reduceMotion)) { context in
                        let angle = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 5) / 5 * 360
                        ZStack {
                            ForEach(1..<4) { ring in
                                Circle()
                                    .stroke(.white.opacity(0.14), lineWidth: 1)
                                    .frame(width: CGFloat(ring) * 64, height: CGFloat(ring) * 64)
                            }
                            Circle()
                                .fill(AngularGradient(colors: [.white.opacity(0.28), .clear, .clear], center: .center, startAngle: .degrees(0), endAngle: .degrees(120)))
                                .frame(width: 192, height: 192)
                                .rotationEffect(.degrees(-angle))
                            ForEach(Array([(-52.0, -30.0), (40.0, -50.0), (60.0, 24.0), (-24.0, 46.0)].enumerated()), id: \.offset) { _, spot in
                                Circle()
                                    .fill(.white)
                                    .frame(width: 12, height: 12)
                                    .offset(x: spot.0, y: spot.1)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .offset(x: 50, y: -20)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Morning briefing")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Bar(width: 180, height: 8, style: AnyShapeStyle(.white.opacity(0.85)))
                        Bar(width: 140, height: 8, style: AnyShapeStyle(.white.opacity(0.6)))
                    }
                    .padding(16)
                }
                .frame(height: 210)
                .clipShape(.rect(cornerRadius: 22))
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Your portfolio", systemImage: "briefcase")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Bar(width: 70, height: 14, style: AnyShapeStyle(.primary.opacity(0.7)))
                        ChangePill(percent: step % 2 == 0 ? 1.3 : 1.6)
                            .scaleEffect(0.8, anchor: .leading)
                            .contentTransition(.numericText())
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "flame.fill")
                            .font(.title3)
                            .foregroundStyle(.orange)
                            .symbolEffect(.bounce, value: step)
                        Bar(width: 80, height: 8, style: AnyShapeStyle(.primary.opacity(0.6)))
                        Bar(width: 56, height: 6)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
                }
            }
        }
    }
}

private struct AlertsScene: View {
    let step: Int

    var body: some View {
        let shown = step % 4
        Stage(padding: 14) {
            ZStack(alignment: .top) {
                LinearGradient(colors: [Color(.launchNavy), .indigo.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                    .clipShape(.rect(cornerRadius: 22))
                VStack(spacing: 10) {
                    Text(verbatim: "07:00")
                        .font(.system(size: 54, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.top, 18)
                        .padding(.bottom, 6)
                    if shown >= 3 {
                        Banner(symbol: "dot.radiowaves.left.and.right", title: Text(verbatim: "Morgenbørs"), isLive: true)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if shown >= 2 {
                        Banner(symbol: "bell.badge.fill", title: Text("Radar"))
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if shown >= 1 {
                        Banner(symbol: "sunrise.fill", title: Text("Morning briefing"))
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
            }
        }
    }
}

private struct Banner: View {
    let symbol: String
    let title: Text
    var isLive = false

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(.launchNavy))
                .frame(width: 34, height: 34)
                .overlay {
                    Image(.launchMark)
                        .resizable()
                        .scaledToFit()
                        .padding(8)
                }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: symbol)
                        .font(.caption.weight(.semibold))
                    title
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if isLive {
                        LiveBadge()
                    }
                }
                Bar(height: 6, style: AnyShapeStyle(.primary.opacity(0.3)))
            }
        }
        .padding(10)
        .background(.regularMaterial, in: .rect(cornerRadius: 18))
    }
}
