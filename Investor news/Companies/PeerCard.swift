import SwiftUI

struct PeerCard: View {
    let company: Company
    @State private var universe = Universe.shared
    @Environment(\.locale) private var locale

    var body: some View {
        let refs = universe.facts(for: company, locale: locale).filter { $0.ref.kind == .peer }.map(\.ref)
        if !refs.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "Peers' results")
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(refs.prefix(3).enumerated()), id: \.element.id) { index, ref in
                        if index > 0 {
                            Divider()
                        }
                        FactLine(ref: ref, strip: company.name)
                    }
                }
                .panel()
            }
        }
    }
}
