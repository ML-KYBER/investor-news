import Charts
import SwiftUI

extension StockRanking {
    func magnitude(_ stock: DanishStock) -> Double {
        switch self {
        case .gainers, .losers: abs(stock.priceData?.diff1dPercentage ?? 0)
        case .mostTraded: stock.priceData?.dailyTurnover ?? 0
        case .largest: stock.priceData?.marketCap ?? 0
        }
    }

    func barColor(_ stock: DanishStock) -> Color {
        switch self {
        case .gainers, .losers: (stock.priceData?.diff1dPercentage ?? 0) >= 0 ? .green : .red
        case .mostTraded, .largest: .accentColor
        }
    }
}

struct DataBar: ViewModifier {
    let ratio: Double
    let color: Color

    func body(content: Content) -> some View {
        content
            .padding(.vertical, 9)
            .padding(.horizontal, 10)
            .background(alignment: .leading) {
                GeometryReader { proxy in
                    RoundedRectangle(cornerRadius: 14)
                        .fill(color.opacity(0.14))
                        .frame(width: max(14, proxy.size.width * min(max(ratio, 0), 1)))
                }
            }
    }
}

struct BarRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(items) { item in
                row(item)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(cornerRadius: 24)
    }
}

struct BreadthBar: View {
    let stocks: [DanishStock]
    var title: LocalizedStringKey = "Market breadth"

    var body: some View {
        let changes = stocks.compactMap { $0.priceData?.diff1dPercentage }
        let up = changes.filter { $0 > 0 }.count
        let down = changes.filter { $0 < 0 }.count
        let flat = changes.count - up - down
        if !changes.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.headline)
                    Spacer(minLength: 8)
                    Text("\(flat) unchanged")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                GeometryReader { proxy in
                    let total = Double(changes.count)
                    let width = max(proxy.size.width - 4, 0)
                    HStack(spacing: 2) {
                        Capsule()
                            .fill(.green)
                            .frame(width: width * Double(up) / total)
                        Capsule()
                            .fill(.quaternary)
                            .frame(width: width * Double(flat) / total)
                        Capsule()
                            .fill(.red)
                            .frame(width: width * Double(down) / total)
                    }
                }
                .frame(height: 10)
                HStack {
                    Label {
                        Text("\(up) rising")
                    } icon: {
                        Image(systemName: "arrow.up")
                    }
                    .foregroundStyle(.green)
                    Spacer(minLength: 8)
                    Label {
                        Text("\(down) falling")
                    } icon: {
                        Image(systemName: "arrow.down")
                    }
                    .foregroundStyle(.red)
                }
                .font(.subheadline.weight(.semibold))
            }
            .panel()
        }
    }
}

struct StockMap: View {
    let stocks: [DanishStock]

    var body: some View {
        let caps = stocks.map { $0.priceData?.marketCap ?? 0 }
        let floor = caps.reduce(0, +) * 0.015
        TreemapLayout(weights: caps.map { max($0, floor) }) {
            ForEach(stocks) { stock in
                StockMapTile(stock: stock)
            }
        }
    }
}

private struct StockMapTile: View {
    let stock: DanishStock
    @Environment(\.locale) private var locale

    var body: some View {
        let change = stock.priceData?.diff1dPercentage ?? 0
        let strength = min(abs(change) / 3, 1)
        let percent = (change / 100).formatted(.percent.sign(strategy: .always()).precision(.fractionLength(1)).locale(locale))
        NavigationLink {
            if let company = stock.company {
                CompanyView(company: company.summary.company)
            }
        } label: {
            RoundedRectangle(cornerRadius: 10)
                .fill((change >= 0 ? Color.green : Color.red).opacity(0.18 + 0.62 * strength))
                .overlay {
                    ViewThatFits {
                        VStack(spacing: 2) {
                            Text(verbatim: stock.title)
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                            Text(verbatim: percent)
                                .font(.caption2.weight(.semibold))
                                .monospacedDigit()
                        }
                        Text(verbatim: percent)
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                        Color.clear
                    }
                    .foregroundStyle(strength > 0.45 ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .padding(4)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(stock.company?.slug == nil)
        .accessibilityLabel(Text(verbatim: stock.title + " " + percent))
    }
}

private struct TreemapLayout: Layout {
    let weights: [Double]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 320, height: proposal.height ?? 320)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = Treemap.frames(for: weights, in: bounds)
        for (index, subview) in subviews.enumerated() {
            let frame = index < frames.count ? frames[index] : CGRect(origin: bounds.origin, size: .zero)
            let tile = frame.width > 4 && frame.height > 4 ? frame.insetBy(dx: 2, dy: 2) : CGRect(origin: frame.origin, size: .zero)
            subview.place(at: tile.origin, proposal: ProposedViewSize(width: tile.width, height: tile.height))
        }
    }
}

private enum Treemap {
    static func frames(for weights: [Double], in rect: CGRect) -> [CGRect] {
        let total = weights.reduce(0, +)
        guard total > 0, rect.width > 0, rect.height > 0 else {
            return weights.map { _ in CGRect(origin: rect.origin, size: .zero) }
        }
        let scale = Double(rect.width * rect.height) / total
        var frames: [CGRect] = []
        var remaining = rect
        var row: [Double] = []
        for area in weights.map({ $0 * scale }) {
            let side = Double(min(remaining.width, remaining.height))
            if row.isEmpty || worst(row + [area], side: side) <= worst(row, side: side) {
                row.append(area)
            } else {
                remaining = place(row, in: remaining, into: &frames)
                row = [area]
            }
        }
        if !row.isEmpty {
            _ = place(row, in: remaining, into: &frames)
        }
        return frames
    }

    private static func worst(_ row: [Double], side: Double) -> Double {
        let sum = row.reduce(0, +)
        guard sum > 0, side > 0, let largest = row.max(), let smallest = row.min(), smallest > 0 else { return .infinity }
        return max(side * side * largest / (sum * sum), sum * sum / (side * side * smallest))
    }

    private static func place(_ row: [Double], in rect: CGRect, into frames: inout [CGRect]) -> CGRect {
        let sum = CGFloat(row.reduce(0, +))
        if rect.width >= rect.height {
            let width = rect.height > 0 ? sum / rect.height : 0
            var y = rect.minY
            for area in row {
                let height = width > 0 ? CGFloat(area) / width : 0
                frames.append(CGRect(x: rect.minX, y: y, width: width, height: height))
                y += height
            }
            return CGRect(x: rect.minX + width, y: rect.minY, width: max(rect.width - width, 0), height: rect.height)
        }
        let height = rect.width > 0 ? sum / rect.width : 0
        var x = rect.minX
        for area in row {
            let width = height > 0 ? CGFloat(area) / height : 0
            frames.append(CGRect(x: x, y: rect.minY, width: width, height: height))
            x += width
        }
        return CGRect(x: rect.minX, y: rect.minY + height, width: rect.width, height: max(rect.height - height, 0))
    }
}
