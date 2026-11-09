import SwiftUI

struct AIProgress: View {
    let step: Int
    let steps: Int
    var label: LocalizedStringKey = "Apple Intelligence is writing"
    var fill: AnyShapeStyle = AnyShapeStyle(.tint)
    var pace: Double = 6
    @State private var stepStart = Date.now
    @State private var firstStart = Date.now
    @Environment(\.locale) private var locale

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let fraction = progress(at: context.date)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(label)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Text(verbatim: fraction.formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: fraction))
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.quaternary)
                        Capsule()
                            .fill(fill)
                            .frame(width: max(4, proxy.size.width * fraction))
                    }
                }
                .frame(height: 4)
                if context.date.timeIntervalSince(firstStart) > 15 {
                    Text("Still working. Apple Intelligence can take a while, especially the first time.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
            }
            .animation(.linear(duration: 0.25), value: fraction)
            .accessibilityElement(children: .combine)
        }
        .onChange(of: step) {
            stepStart = .now
        }
    }

    private func progress(at date: Date) -> Double {
        let total = max(steps, 1)
        let done = Double(min(max(step, 1), total) - 1)
        let elapsed = max(0, date.timeIntervalSince(stepStart))
        let within = 0.95 * (1 - exp(-elapsed / pace))
        return min(0.95, (done + within) / Double(total))
    }
}
