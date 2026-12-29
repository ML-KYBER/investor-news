import CoreGraphics

enum Treemap {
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
