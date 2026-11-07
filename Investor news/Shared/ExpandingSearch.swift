import SwiftUI

private struct ExpandingSearch<Accessory: ToolbarContent>: ViewModifier {
    @Binding var text: String
    let prompt: LocalizedStringKey
    let accessory: Accessory?
    @State private var isShown = false
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if isShown {
                    HStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(.secondary)
                            TextField(prompt, text: $text)
                                .focused($isFocused)
                                .submitLabel(.search)
                                .autocorrectionDisabled()
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .glassEffect(.regular.interactive(), in: .capsule)

                        Button {
                            close()
                        } label: {
                            Image(systemName: "xmark")
                                .frame(width: 30, height: 30)
                        }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .accessibilityLabel("Close search")
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task {
                        try? await Task.sleep(for: .milliseconds(300))
                        isFocused = true
                    }
                }
            }
            .animation(.snappy, value: isShown)
            .toolbar {
                if let accessory {
                    accessory
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShown = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Search")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    SettingsButton()
                }
            }
    }

    private func close() {
        text = ""
        isFocused = false
        isShown = false
    }
}

extension View {
    func expandingSearch(text: Binding<String>, prompt: LocalizedStringKey) -> some View {
        modifier(ExpandingSearch(text: text, prompt: prompt, accessory: ToolbarItem<Void, EmptyView>?.none))
    }

    func expandingSearch<Accessory: ToolbarContent>(
        text: Binding<String>,
        prompt: LocalizedStringKey,
        @ToolbarContentBuilder accessory: () -> Accessory
    ) -> some View {
        modifier(ExpandingSearch(text: text, prompt: prompt, accessory: accessory()))
    }
}
