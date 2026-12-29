import SwiftUI

struct ThemeHeadlinesPage: View {
    let title: String
    let headlines: [Headline]
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                (BriefingVariant.current() == .weekend ? Text("\(headlines.count) articles in your Danish news sources since Friday's close.") : Text("\(headlines.count) articles in your Danish news sources in the last 24 hours."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                if headlines.contains(where: \.isSample) {
                    DemoBadge()
                }
                DividedRows(items: headlines) { headline in
                    MentionRow(headline: headline)
                }
                .panel()
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.canvas))
        .pageTitle(Text(verbatim: title))
    }
}
