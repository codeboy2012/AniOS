import SwiftUI

struct SearchView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(SearchHistoryStore.self) private var history
    @Environment(LibraryStore.self) private var library
    @Environment(\.aniTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var model = SearchViewModel()
    @State private var text = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !usesSystemSearch {
                    searchField
                }
                if text.trimmingCharacters(in: .whitespacesAndNewlines).count < settings.values.search.minimumQueryLength {
                    suggestions
                }
                results
            }
            .padding(.vertical, 12)
        }
        .scrollIndicators(theme.showsScrollIndicators ? .visible : .hidden)
        .background(AniBackground())
        .modifier(SystemSearch(enabled: usesSystemSearch,
                                text: $text,
                                prompt: "Anime title",
                                onSubmit: commit))
        .onChange(of: text) { _, newValue in
            if newValue.isEmpty, !settings.values.search.keepQuery {
                model.reset()
            }
            model.update(query: newValue, includeAdult: settings.allowsAdultSearch)
        }
        .task { model.apply(settings.values.search) }
        .onChange(of: settings.values.search) { _, newValue in
            model.apply(newValue)
        }
        .onChange(of: settings.values.search.filterFormat) { _, _ in
            model.update(query: text, includeAdult: settings.allowsAdultSearch)
        }
    }

    /// The phone keeps the system search field in its navigation bar. iPad and
    /// Mac both use the section bar in that position, so Search draws the same
    /// in-content field on both.
    private var usesSystemSearch: Bool {
        #if os(iOS)
        return sizeClass != .regular
        #else
        return false
        #endif
    }

    // MARK: - Search field

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Anime title", text: $text)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .submitLabel(.search)
                .onSubmit(commit)
                .autocorrectionDisabled(!settings.values.search.autocorrect)
            if !text.isEmpty {
                Button {
                    text = ""
                    model.reset()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .aniGlass(radius: 14)
        .padding(.horizontal, theme.gutter)
        .aniDesktopControlWidth()
    }

    // MARK: - Suggestions

    @ViewBuilder
    private var suggestions: some View {
        if settings.values.search.showSuggestions {
            let terms = settings.values.search.showHistory ? history.suggestions(for: text) : []
            let favourites = settings.values.search.suggestionSource != .history
                ? library.favorites.prefix(8).map(\.title)
                : []
            if !terms.isEmpty || !favourites.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    if !terms.isEmpty {
                        Text("Recent searches")
                            .font(AniType.label)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, theme.gutter)
                        FlowRow(spacing: 8) {
                            ForEach(terms, id: \.self) { term in
                                Button {
                                    text = term
                                    commit()
                                } label: {
                                    MetaChip(text: term)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, theme.gutter)
                    }
                    if !favourites.isEmpty, settings.values.search.suggestionSource != .history {
                        Text("From your library")
                            .font(AniType.label)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, theme.gutter)
                        FlowRow(spacing: 8) {
                            ForEach(Array(favourites), id: \.self) { title in
                                Button {
                                    text = title
                                    commit()
                                } label: {
                                    MetaChip(text: title)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, theme.gutter)
                    }
                }
            }
        }
    }

    // MARK: - Results

    @ViewBuilder
    private var results: some View {
        switch model.state {
        case .idle:
            if settings.values.search.showSuggestions == false {
                ContentUnavailableView {
                    Label("Search Ani.pm", systemImage: "magnifyingglass")
                } description: {
                    Text("Find a title by its English, romaji, native or alternative name.")
                }
            }
        case .loading:
            StatusView(kind: .loading("Searching"))
        case .empty:
            ContentUnavailableView {
                Label("No results", systemImage: "questionmark.circle")
            } description: {
                Text("Nothing matched “\(text)”. Try a shorter or different title.")
            }
        case .failed(let message):
            ContentUnavailableView {
                Label("Search failed", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") {
                    Task { await model.retry(includeAdult: settings.allowsAdultSearch) }
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.accentColor)
            }
        case .results:
            if settings.values.search.showResultCount {
                Text("\(visibleResults.count) result\(visibleResults.count == 1 ? "" : "s")")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, theme.gutter)
            }
            if settings.values.search.showFilters {
                searchFilters
            }
            if settings.values.search.resultLayout == .grid {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    ForEach(visibleResults) { title in
                        NavigationLink(value: title) {
                            AnimeCard(title: title,
                                      showsMetadata: true,
                                      showsScoreBadge: settings.values.search.showPosterScores)
                        }
                        .buttonStyle(.plain)
                        .task {
                            if title.id == visibleResults.last?.id {
                                await model.loadMore(includeAdult: settings.allowsAdultSearch)
                            }
                        }
                    }
                }
                .padding(.horizontal, theme.gutter)
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(visibleResults) { title in
                        NavigationLink(value: title) {
                            MediaRow(title: title.title,
                                     subtitle: title.metadataLine,
                                     poster: title.posterURL,
                                     trailing: title.score.map {
                                         String(format: "%.\(theme.scoreDecimals)f", $0)
                                     })
                        }
                        .buttonStyle(.plain)
                        .task {
                            if title.id == visibleResults.last?.id {
                                await model.loadMore(includeAdult: settings.allowsAdultSearch)
                            }
                        }
                    }
                }
                .padding(.horizontal, theme.gutter)
            }
            if model.isLoadingMore {
                ProgressView()
                    .padding(.bottom, 24)
            }
        }
    }

    /// A client-side format filter and ordering over the page the API returned.
    /// The API document does not offer a sort parameter, so this never pretends
    /// to sort the whole catalogue.
    private var visibleResults: [AnimeTitle] {
        var titles = model.results
        let format = settings.values.search.filterFormat
        if !format.isEmpty {
            titles = titles.filter { $0.format?.caseInsensitiveCompare(format) == .orderedSame }
        }
        switch settings.values.search.sort {
        case .relevance: break
        case .score: titles.sort { ($0.score ?? 0) > ($1.score ?? 0) }
        case .newest: titles.sort { ($0.year ?? 0) > ($1.year ?? 0) }
        case .title: titles.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
        return titles
    }

    private var searchFilters: some View {
        HStack(spacing: 10) {
            Menu {
                Button("Any format") { settings.values.search.filterFormat = "" }
                ForEach(AnimeFormat.allCases, id: \.self) { format in
                    Button(format.displayName) { settings.values.search.filterFormat = format.rawValue }
                }
            } label: {
                Label(settings.values.search.filterFormat.isEmpty
                      ? "Any format"
                      : settings.values.search.filterFormat,
                      systemImage: "line.3.horizontal.decrease.circle")
                    .font(.caption.weight(.medium))
            }
            Menu {
                ForEach(SortOrder.allCases, id: \.self) { order in
                    Button(order.displayName) { settings.values.search.sort = order }
                }
            } label: {
                Label(settings.values.search.sort.displayName, systemImage: "arrow.up.arrow.down")
                    .font(.caption.weight(.medium))
            }
            Spacer(minLength: 0)
        }
        .buttonStyle(.bordered)
        .padding(.horizontal, theme.gutter)
    }

    private var columns: [GridItem] {
        let fixed = settings.values.search.gridColumns
        if fixed > 0 {
            return Array(repeating: GridItem(.flexible(), spacing: 12), count: fixed)
        }
        return [GridItem(.adaptive(minimum: 108, maximum: theme.gridMaxWidth), spacing: 12)]
    }

    private func commit() {
        guard settings.values.search.submitOnReturn || !text.isEmpty else { return }
        history.record(text)
        model.update(query: text, includeAdult: settings.allowsAdultSearch)
        searchFocused = false
    }
}

/// Applies `.searchable` only where the navigation bar has room for it. On iPad
/// and Mac the bar's principal position is the section bar, so Search draws its
/// own field instead.
struct SystemSearch: ViewModifier {
    let enabled: Bool
    @Binding var text: String
    let prompt: String
    let onSubmit: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content
                .searchable(text: $text, placement: AniSearchField.placement, prompt: prompt)
                .onSubmit(of: .search, onSubmit)
        } else {
            content
        }
    }
}

/// A simple wrapping row for chips. `Layout` keeps it correct at any Dynamic
/// Type size without measuring text by hand.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if rowWidth > 0, rowWidth + spacing + size.width > width {
                totalHeight += rowHeight + spacing
                rowWidth = size.width
                rowHeight = size.height
            } else {
                rowWidth += (rowWidth > 0 ? spacing : 0) + size.width
                rowHeight = max(rowHeight, size.height)
            }
        }
        totalHeight += rowHeight
        return CGSize(width: width, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
