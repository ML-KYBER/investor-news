import SwiftUI

extension View {
    func pageTitle(_ title: Text) -> some View {
        navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    title
                        .font(.title.weight(.bold))
                        .lineLimit(1)
                        .frame(minWidth: 0, idealWidth: 2000, maxWidth: .infinity, alignment: .leading)
                }
            }
    }
}
