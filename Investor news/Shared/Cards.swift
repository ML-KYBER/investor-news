import SwiftUI

extension View {
    func card(cornerRadius: CGFloat = 22) -> some View {
        background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: cornerRadius))
    }

    func panel() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(cornerRadius: 24)
    }
}
