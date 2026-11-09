import SwiftUI

struct OtherMarkets<Content: View>: View {
    let count: Int
    let isOpenAlways: Bool
    @ViewBuilder let content: () -> Content
    @State private var isOpen = false

    private var isShown: Bool {
        isOpen || isOpenAlways
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isOpenAlways ? 14 : 12) {
            if isOpenAlways {
                Text("Other markets")
                    .font(.title3.weight(.bold))
                    .padding(.horizontal, 4)
            } else {
                Button {
                    withAnimation(.snappy) {
                        isOpen.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text("Other markets")
                        Text(count, format: .number)
                            .foregroundStyle(.tertiary)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.down")
                            .font(.footnote.weight(.semibold))
                            .rotationEffect(.degrees(isOpen ? 180 : 0))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityValue(isOpen ? Text("Shown") : Text("Hidden"))
            }
            if isShown {
                content()
                    .transition(.opacity)
            }
        }
    }
}
