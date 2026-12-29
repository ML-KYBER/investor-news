import SwiftUI
import WidgetKit

struct FilterSheet: View {
    let items: [NewsItem]
    @Binding var day: Date?
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""
    @AppStorage(NewsTopic.hiddenKey) private var hiddenTopics = ""
    @AppStorage(NewsCountry.storageKey) private var country = NewsCountry.denmark
    @AppStorage(NewsSource.freeOnlyKey) private var freeOnly = false
    @AppStorage(NewsSource.stocksOnlyKey) private var stocksOnly = false
    @State private var isPickingOther = false
    @Environment(\.dismiss) private var dismiss

    private enum DateChoice: Hashable {
        case latest, today, yesterday, other
    }

    var body: some View {
        let topics = NewsTopic.hidden(in: hiddenTopics)
        let shownTopics = NewsTopic.allCases.filter { !stocksOnly || $0 != .culture }
        let dayItems = day.map { day in items.filter { Calendar.current.isDate($0.date, inSameDayAs: day) } } ?? items
        let unfiltered = NewsItem.visible(dayItems, hiddenSources: hiddenSources, hiddenTopics: "", freeOnly: freeOnly, stocksOnly: stocksOnly)
        let topicCounts = Dictionary(grouping: unfiltered, by: \.topic).mapValues(\.count)
        let matching = NewsItem.visible(dayItems, hiddenSources: hiddenSources, hiddenTopics: hiddenTopics, freeOnly: freeOnly, stocksOnly: stocksOnly).count
        let isDefault = hiddenSources.isEmpty && hiddenTopics.isEmpty && day == nil && country == .denmark

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 44) {
                    FilterSection("Categories") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                            CategoryTile(title: Text("All"), symbol: "square.grid.2x2", count: items.isEmpty ? nil : unfiltered.count, isOn: topics.isEmpty) {
                                hiddenTopics = ""
                            }
                            ForEach(shownTopics) { topic in
                                let count = topicCounts[topic] ?? 0
                                CategoryTile(title: Text(topic.title), symbol: topic.symbol, count: items.isEmpty ? nil : count, isOn: !topics.isEmpty && !topics.contains(topic), isEmpty: !items.isEmpty && count == 0) {
                                    toggle(topic, hidden: topics, shown: shownTopics)
                                }
                            }
                        }
                    }

                    dateSection

                    FilterSection("Sources") {
                        NavigationLink {
                            SourcesPage(items: dayItems) {
                                dismiss()
                            }
                        } label: {
                            SourcesRow(country: country, hidden: NewsSource.hidden(in: hiddenSources), freeOnly: freeOnly, stocksOnly: stocksOnly)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .background(Color(.canvas))
            .safeAreaInset(edge: .bottom) {
                ShowButton(count: items.isEmpty ? nil : matching) {
                    dismiss()
                }
            }
            .navigationTitle("Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") {
                        withAnimation(.snappy) {
                            hiddenSources = ""
                            hiddenTopics = ""
                            day = nil
                            country = .denmark
                            isPickingOther = false
                        }
                    }
                    .disabled(isDefault)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
        }
    }

    private var dateSection: some View {
        let calendar = Calendar.current
        let choice = Binding<DateChoice>(
            get: {
                guard !isPickingOther, let day else { return isPickingOther ? .other : .latest }
                if calendar.isDateInToday(day) { return .today }
                if calendar.isDateInYesterday(day) { return .yesterday }
                return .other
            },
            set: { value in
                withAnimation(.snappy) {
                    isPickingOther = value == .other
                    switch value {
                    case .latest: day = nil
                    case .today: day = calendar.startOfDay(for: .now)
                    case .yesterday: day = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: .now))
                    case .other: break
                    }
                }
            }
        )

        return FilterSection("Date") {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Date", selection: choice) {
                    Text("Latest").tag(DateChoice.latest)
                    Text("Today").tag(DateChoice.today)
                    Text("Yesterday").tag(DateChoice.yesterday)
                    Text("Other date").tag(DateChoice.other)
                }
                .pickerStyle(.segmented)
                .controlSize(.large)

                if choice.wrappedValue == .other {
                    DatePicker(
                        "Date",
                        selection: Binding(
                            get: { day ?? .now },
                            set: { day = calendar.startOfDay(for: $0) }
                        ),
                        in: ...Date.now,
                        displayedComponents: .date
                    )
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .padding(8)
                    .card()
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private func toggle(_ topic: NewsTopic, hidden: Set<NewsTopic>, shown: [NewsTopic]) {
        var hidden = hidden
        if hidden.isEmpty {
            hidden = Set(NewsTopic.allCases).subtracting([topic])
        } else if hidden.contains(topic) {
            hidden.remove(topic)
        } else {
            hidden.insert(topic)
            if hidden.isSuperset(of: shown) {
                hidden = []
            }
        }
        hiddenTopics = hidden.map(\.rawValue).sorted().joined(separator: "\n")
    }
}

private struct FilterSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.title3.weight(.bold))
                .padding(.leading, 2)
            content
        }
    }
}

private struct ShowButton: View {
    let count: Int?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let count {
                    Text("Show \(count) stories")
                } else {
                    Text("Show stories")
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .buttonStyle(.glassProminent)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }
}

private struct SourcesRow: View {
    let country: NewsCountry
    let hidden: Set<String>
    let freeOnly: Bool
    let stocksOnly: Bool

    var body: some View {
        let sources = NewsSource.all.filter { $0.covers(country) && ($0.feed != nil || (stocksOnly && $0.id == NewsSource.hca.id)) }
        let on = sources.filter { !hidden.contains($0.name) }.count

        HStack(spacing: 14) {
            LogoStack(country: country)
            VStack(alignment: .leading, spacing: 2) {
                Text(country.title)
                    .font(.body.weight(.semibold))
                Group {
                    if on < sources.count {
                        Text("\(on) of \(sources.count) sources")
                    } else {
                        Text("\(sources.count) sources")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if freeOnly {
                    Label("Free articles only", systemImage: "lock.open")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .card()
        .contentShape(.rect)
    }
}

struct SourcesPage: View {
    let items: [NewsItem]
    let close: () -> Void
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""
    @AppStorage(NewsTopic.hiddenKey) private var hiddenTopics = ""
    @AppStorage(NewsCountry.storageKey) private var country = NewsCountry.denmark
    @AppStorage(NewsSource.freeOnlyKey) private var freeOnly = false
    @AppStorage(NewsSource.stocksOnlyKey) private var stocksOnly = false

    var body: some View {
        let hidden = NewsSource.hidden(in: hiddenSources)
        let counts = Dictionary(grouping: items, by: \.source).mapValues(\.count)
        let matching = NewsItem.visible(items, hiddenSources: hiddenSources, hiddenTopics: hiddenTopics, freeOnly: freeOnly, stocksOnly: stocksOnly).count
        let sources = NewsSource.all.filter { $0.covers(country) }

        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(spacing: 12) {
                    NavigationLink {
                        CountryPage(country: $country)
                    } label: {
                        HStack(spacing: 14) {
                            LogoStack(country: country)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Country")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(country.title)
                                    .font(.body.weight(.semibold))
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(16)
                        .card()
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)

                    Toggle(isOn: $freeOnly.animation(.snappy)) {
                        VStack(alignment: .leading, spacing: 3) {
                            Label("Free articles only", systemImage: "lock.open")
                                .font(.body.weight(.semibold))
                            Text("Hides articles behind a paywall. A story from a paid outlet shows from a free one when it also covers it.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .card()
                }

                if Demo.isOn {
                    SourceGroup(title: "Sample outlets", sources: sources.filter { stocksOnly || $0.id != NewsSource.hca.id }, hidden: hidden, counts: counts)
                } else if country == .denmark {
                    SourceGroup(title: "Danish media", sources: sources.filter { !$0.isTrade && (stocksOnly || $0.id != NewsSource.hca.id) }, hidden: hidden, counts: counts)
                    SourceGroup(title: "Trade media", sources: sources.filter(\.isTrade), hidden: hidden, counts: counts)
                } else {
                    let local = sources.filter { $0.language != nil }
                    if !local.isEmpty {
                        SourceGroup(title: "In the local language", sources: local, hidden: hidden, counts: counts)
                    }
                    SourceGroup(title: "In English", sources: sources.filter { $0.language == nil }, hidden: hidden, counts: counts)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Color(.canvas))
        .safeAreaInset(edge: .bottom) {
            ShowButton(count: items.isEmpty ? nil : matching, action: close)
        }
        .navigationTitle("Sources")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SourceGroup: View {
    let title: LocalizedStringKey
    let sources: [NewsSource]
    let hidden: Set<String>
    let counts: [String: Int]
    @AppStorage(NewsSource.hiddenKey) private var hiddenSources = ""

    var body: some View {
        let names = Set(sources.map(\.name))
        let isAllOn = hidden.isDisjoint(with: names)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                if sources.contains(where: \.isSample) {
                    DemoBadge()
                }
                Spacer()
                Button(isAllOn ? "Deselect all" : "Select all") {
                    withAnimation(.snappy) {
                        hiddenSources = NewsSource.storing(hidden: isAllOn ? hidden.union(names) : hidden.subtracting(names))
                    }
                }
                .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 2)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), alignment: .leading, spacing: 22) {
                ForEach(sources) { source in
                    let isOn = !hidden.contains(source.name)
                    Button {
                        var updated = hidden
                        if isOn {
                            updated.insert(source.name)
                        } else {
                            updated.remove(source.name)
                        }
                        hiddenSources = NewsSource.storing(hidden: updated)
                    } label: {
                        SourceCard(source: source, count: counts[source.name] ?? 0, isOn: isOn)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }
}

private struct CategoryTile: View {
    let title: Text
    let symbol: String
    let count: Int?
    let isOn: Bool
    var isEmpty = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 42, height: 42)
                    .background(isOn ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.tint.opacity(0.12)), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    title
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    if let count {
                        Text("\(count) stories")
                            .font(.caption)
                            .foregroundStyle(isOn ? AnyShapeStyle(Color(.canvas).opacity(0.75)) : AnyShapeStyle(.secondary))
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(isOn ? AnyShapeStyle(Color(.canvas)) : AnyShapeStyle(.primary))
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(uiColor: .secondarySystemGroupedBackground)), in: .rect(cornerRadius: 22))
            .opacity(isEmpty && !isOn ? 0.45 : 1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .animation(.snappy, value: isOn)
    }
}

private struct LogoStack: View {
    let country: NewsCountry

    var body: some View {
        HStack(spacing: -10) {
            ForEach(Array(NewsSource.outlets(in: country).prefix(3))) { source in
                LogoTile(name: source.name, color: source.color)
                    .frame(width: 36, height: 36)
                    .clipShape(.rect(cornerRadius: 10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color(uiColor: .secondarySystemGroupedBackground), lineWidth: 2)
                    }
            }
        }
    }
}

private struct CountryPage: View {
    @Binding var country: NewsCountry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                ForEach(NewsCountry.available) { entry in
                    Button {
                        country = entry
                        dismiss()
                    } label: {
                        HStack(spacing: 14) {
                            LogoStack(country: entry)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.title)
                                    .font(.body.weight(.semibold))
                                Text("\(NewsSource.outlets(in: entry).count) sources")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if entry == country {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.tint)
                            }
                        }
                        .padding(.vertical, 6)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(entry == country ? .isSelected : [])
                }
            } footer: {
                Text("Each country shows its own media. Local language outlets are marked.")
            }
        }
        .navigationTitle("Country")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SourceCard: View {
    let source: NewsSource
    let count: Int
    let isOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LogoTile(name: source.name, color: source.color)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 14))
                .saturation(isOn ? 1 : 0)
                .opacity(isOn ? 1 : 0.4)
                .overlay(alignment: .bottomLeading) {
                    if let language = source.language {
                        LanguageBadge(code: language)
                            .padding(8)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                        .font(.title3.weight(.semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.accentColor)
                        .shadow(color: .black.opacity(0.25), radius: 3)
                        .padding(8)
                }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(verbatim: source.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if source.access != .free {
                        Image(systemName: source.access == .paid ? "lock.fill" : "lock.open.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(Text(source.access == .paid ? "Paywall" : "Partly behind a paywall"))
                    }
                }
                Text(isOn ? "\(count) stories" : "Tap to add")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
        }
        .animation(.snappy, value: isOn)
        .contentShape(.rect)
    }
}

private struct LanguageBadge: View {
    let code: String
    @Environment(\.locale) private var locale

    var body: some View {
        Text(verbatim: (locale.localizedString(forLanguageCode: code) ?? code).capitalized(with: locale))
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(.black.opacity(0.55), in: .capsule)
    }
}

struct SourceTile: View {
    let source: NewsSource
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LogoTile(name: source.name, color: source.color)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: source.name)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Text("\(count) stories")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
        }
        .contentShape(.rect)
    }
}
