import SwiftUI

nonisolated enum Demo {
    static let key = "demoData"
    static let samplePrefix = "sample-"
    static let appName = "Investor news"

    static var isOn: Bool {
        UserDefaults.standard.bool(forKey: key)
    }

    static func register() {
        UserDefaults.standard.register(defaults: [key: true])
    }

    static func clip(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "mp4")
    }

    static func picture(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "jpg") ?? Bundle.main.url(forResource: name, withExtension: "png")
    }
}

nonisolated extension Company {
    var isSample: Bool {
        slug?.hasPrefix(Demo.samplePrefix) == true
    }
}

nonisolated extension Presentation {
    var isSample: Bool {
        id.hasPrefix(Demo.samplePrefix)
    }
}

struct DemoBadge: View {
    var body: some View {
        Text("Demo data")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(.quaternary, in: .capsule)
            .fixedSize()
    }
}

struct HiddenNote: View {
    let detail: LocalizedStringKey

    init(_ detail: LocalizedStringKey) {
        self.detail = detail
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "eye.slash")
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text("This part is not in the repository")
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("More in docs/hidden.md.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
