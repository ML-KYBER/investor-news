import SwiftUI

nonisolated struct PriceLevel: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let slug: String
    let companyName: String
    let price: Double
    let currency: String
    let isAbove: Bool
    let createdAt: Date
    var hitAt: Date?
}

@Observable
final class PriceLevels {
    static let shared = PriceLevels()
    private static let key = "priceLevels"

    private(set) var levels: [PriceLevel]

    init() {
        levels = Self.stored()
    }

    static func stored() -> [PriceLevel] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([PriceLevel].self, from: data)) ?? []
    }

    func levels(for slug: String?) -> [PriceLevel] {
        guard let slug else { return [] }
        return levels.filter { $0.slug == slug }.sorted { $0.price > $1.price }
    }

    func add(slug: String, companyName: String, price: Double, currency: String, isAbove: Bool) {
        levels.append(PriceLevel(id: UUID().uuidString, slug: slug, companyName: companyName, price: price, currency: currency, isAbove: isAbove, createdAt: .now, hitAt: nil))
        var kinds = RadarAlerts.kinds
        kinds.insert(.level)
        RadarAlerts.kinds = kinds
        save()
    }

    func remove(_ id: String) {
        levels.removeAll { $0.id == id }
        save()
    }

    func rearm(_ id: String) {
        guard let index = levels.firstIndex(where: { $0.id == id }) else { return }
        levels[index].hitAt = nil
        RadarAlerts.forget("level-\(id)")
        save()
    }

    func markHit(_ id: String) {
        guard let index = levels.firstIndex(where: { $0.id == id }) else { return }
        levels[index].hitAt = .now
        save()
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(levels), forKey: Self.key)
    }
}

struct PriceAlertSheet: View {
    let company: Company
    let price: Double
    let currency: String
    @State private var levels = PriceLevels.shared
    @State private var target: Double
    @State private var isAbove = true
    @State private var alertsOn = RadarAlerts.isOn
    @State private var isDenied = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL

    init(company: Company, price: Double, currency: String) {
        self.company = company
        self.price = price
        self.currency = currency
        _target = State(initialValue: price)
    }

    private var canAdd: Bool {
        target > 0 && (isAbove ? target > price : target < price)
    }

    var body: some View {
        let own = levels.levels(for: company.slug)
        NavigationStack {
            List {
                Section {
                    Picker("Direction", selection: $isAbove) {
                        Text("Above").tag(true)
                        Text("Below").tag(false)
                    }
                    .pickerStyle(.segmented)
                    HStack(spacing: 8) {
                        TextField("Price", value: $target, format: .number.precision(.fractionLength(0...2)).locale(locale))
                            .keyboardType(.decimalPad)
                            .font(.title2.weight(.semibold))
                            .monospacedDigit()
                        Text(verbatim: currency)
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        guard let slug = company.slug else { return }
                        withAnimation(.snappy) {
                            levels.add(slug: slug, companyName: company.name, price: target, currency: currency, isAbove: isAbove)
                        }
                    } label: {
                        Text("Add level")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(!canAdd)
                } header: {
                    Text("New level")
                } footer: {
                    Text("Current price \(CompanyFormat.price(price, locale: locale)) \(currency)")
                }
                Section {
                    if own.isEmpty {
                        Text("No levels yet.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(own) { level in
                        HStack(spacing: 12) {
                            Image(systemName: level.isAbove ? "arrow.up.right" : "arrow.down.right")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(level.hitAt == nil ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                let shown = CompanyFormat.price(level.price, locale: locale)
                                Text(level.isAbove ? "Above \(shown)" : "Below \(shown)")
                                    .fontWeight(.semibold)
                                    .monospacedDigit()
                                if let hit = level.hitAt {
                                    Text("Hit \(Browse.dayInline(hit, locale: locale))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("Set \(Browse.dayInline(level.createdAt, locale: locale))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if level.hitAt != nil {
                                Button("Alert again") {
                                    withAnimation(.snappy) {
                                        levels.rearm(level.id)
                                    }
                                }
                                .font(.subheadline.weight(.semibold))
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                    .onDelete { offsets in
                        for offset in offsets {
                            levels.remove(own[offset].id)
                        }
                    }
                } header: {
                    Text("Your levels")
                } footer: {
                    Text("You get a notification when the price crosses a level. Hit levels stay until you remove them.")
                }
                if !alertsOn {
                    Section {
                        Button {
                            Task {
                                alertsOn = await RadarAlerts.enable()
                                isDenied = !alertsOn
                            }
                        } label: {
                            Label("Turn on alerts", systemImage: "bell.badge")
                        }
                        if isDenied {
                            Button {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    openURL(url)
                                }
                            } label: {
                                Text("Notifications are off for the app. Turn them on in Settings.")
                                    .font(.footnote.weight(.semibold))
                                    .multilineTextAlignment(.leading)
                            }
                        }
                    } footer: {
                        Text("Alerts are off, so levels won't notify you yet.")
                    }
                }
            }
            .navigationTitle("Price alerts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
