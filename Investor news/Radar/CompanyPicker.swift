import SwiftUI

struct CompanyPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var desk = MarketDesk.shared
    @State private var watchlist = Watchlist.shared
    @State private var query = ""
    @State private var isScrolling = false
    @State private var isScrubbing = false
    @State private var showsIndex = false
    @State private var others: [CompanySummary] = []
    @State private var othersTerm = ""

    var body: some View {
        let order: (DanishStock, DanishStock) -> Bool = { $0.title.compare($1.title, options: .caseInsensitive, locale: locale) == .orderedAscending }
        let stocks = MediaBarometer.stocks(desk.stocks).values.filter { $0.company != nil }.sorted(by: order)
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        let matches = trimmed.isEmpty ? stocks : stocks.filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
        let clients = trimmed.isEmpty ? desk.clients.filter { $0.company != nil }.sorted(by: order) : []
        let sections = trimmed.isEmpty ? letterSections(matches) : [PickerSection(letter: "", stocks: matches)]
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 28) {
                        if !clients.isEmpty {
                            PickerGroup(title: Text("HCA clients"), stocks: clients)
                        }
                        ForEach(sections) { section in
                            PickerGroup(title: section.letter.isEmpty ? nil : Text(verbatim: section.letter), stocks: section.stocks)
                                .id(section.letter)
                        }
                        if !trimmed.isEmpty, othersTerm == trimmed, !others.isEmpty {
                            OtherMarkets(count: others.count, isOpenAlways: matches.isEmpty) {
                                PickerGrid {
                                    ForEach(others) { summary in
                                        PickerTile(company: summary.company, title: summary.name)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .onScrollPhaseChange { _, phase in
                    isScrolling = phase.isScrolling
                }
                .overlay(alignment: .trailing) {
                    if trimmed.isEmpty, sections.count > 1, showsIndex {
                        LetterIndex(letters: sections.map(\.letter), isScrubbing: $isScrubbing) { letter in
                            proxy.scrollTo(letter, anchor: .top)
                        }
                        .padding(.trailing, 4)
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                    }
                }
            }
            .task(id: isScrolling || isScrubbing) {
                if isScrolling || isScrubbing {
                    withAnimation(.smooth(duration: 0.25)) {
                        showsIndex = true
                    }
                } else {
                    try? await Task.sleep(for: .seconds(1.5))
                    guard !Task.isCancelled else { return }
                    withAnimation(.smooth(duration: 0.4)) {
                        showsIndex = false
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .overlay {
                if stocks.isEmpty {
                    ProgressView()
                } else if matches.isEmpty && !trimmed.isEmpty {
                    if trimmed.count >= 2, othersTerm != trimmed {
                        ProgressView()
                    } else if others.isEmpty {
                        ContentUnavailableView.search(text: trimmed)
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search companies"))
            .navigationTitle(Text("Add companies"))
            .navigationSubtitle(watchlist.companies.isEmpty ? Text("Tap a company to follow it") : Text("\(watchlist.companies.count) followed"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        dismiss()
                    }
                }
            }
            .task(id: trimmed) {
                guard trimmed.count >= 2 else {
                    others = []
                    othersTerm = trimmed
                    return
                }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                let found = try? await InderesAPI.searchCompanies(trimmed)
                guard !Task.isCancelled else { return }
                others = found?.other ?? []
                othersTerm = trimmed
            }
            .task {
                if !desk.hasLoaded {
                    await desk.load(language: locale.language.languageCode?.identifier ?? "da")
                }
            }
        }
    }

    private func letterSections(_ stocks: [DanishStock]) -> [PickerSection] {
        let keepsLetters = locale.language.languageCode?.identifier == "da"
        var letters: [String] = []
        var grouped: [String: [DanishStock]] = [:]
        for stock in stocks {
            var letter = "#"
            if let first = stock.title.first, first.isLetter {
                let upper = String(first).uppercased()
                letter = keepsLetters && "ÆØÅ".contains(upper) ? upper : upper.folding(options: .diacriticInsensitive, locale: locale)
            }
            if grouped[letter] == nil {
                letters.append(letter)
            }
            grouped[letter, default: []].append(stock)
        }
        return letters.map { PickerSection(letter: $0, stocks: grouped[$0] ?? []) }
    }
}

private struct PickerSection: Identifiable {
    let letter: String
    let stocks: [DanishStock]

    var id: String { letter }
}

private struct PickerGroup: View {
    let title: Text?
    let stocks: [DanishStock]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                title
                    .font(.title3.weight(.bold))
                    .padding(.horizontal, 4)
            }
            PickerGrid {
                ForEach(stocks) { stock in
                    if let company = stock.company?.summary.company {
                        PickerTile(company: company, title: stock.title)
                    }
                }
            }
        }
    }
}

private struct PickerGrid<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 12) {
            content()
        }
    }
}

private struct PickerTile: View {
    let company: Company
    let title: String
    @State private var watchlist = Watchlist.shared

    var body: some View {
        let isFollowing = watchlist.contains(company.slug)
        Button {
            withAnimation(.snappy) {
                watchlist.toggle(company)
            }
        } label: {
            VStack(spacing: 10) {
                CompanyAvatar(company: company, size: 60)
                    .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
                Text(verbatim: title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 18)
            .padding(.bottom, 12)
            .padding(.horizontal, 8)
            .background(isFollowing ? AnyShapeStyle(Color.accentColor.opacity(0.1)) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)), in: .rect(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(Color.accentColor.opacity(isFollowing ? 1 : 0), lineWidth: 2)
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: isFollowing ? "checkmark.circle.fill" : "plus.circle.fill")
                    .font(.title3)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, isFollowing ? Color.accentColor : Color(.systemGray3))
                    .contentTransition(.symbolEffect(.replace))
                    .padding(8)
            }
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isFollowing)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(isFollowing ? .isSelected : [])
    }
}

private struct LetterIndex: View {
    let letters: [String]
    @Binding var isScrubbing: Bool
    let select: (String) -> Void
    @State private var current: String?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(letters, id: \.self) { letter in
                Text(verbatim: letter)
                    .font(.caption2.weight(.semibold))
                    .frame(width: 18, height: 16)
            }
        }
        .foregroundStyle(.tint)
        .padding(.vertical, 6)
        .padding(.horizontal, 3)
        .glassEffect(.regular, in: .capsule)
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    isScrubbing = true
                    let index = min(max(Int((value.location.y - 6) / 16), 0), letters.count - 1)
                    if letters[index] != current {
                        current = letters[index]
                        select(letters[index])
                    }
                }
                .onEnded { _ in
                    current = nil
                    isScrubbing = false
                }
        )
        .sensoryFeedback(.selection, trigger: current)
        .accessibilityHidden(true)
    }
}
