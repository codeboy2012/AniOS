import SwiftUI

struct DiscoverView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.aniTheme) private var theme

    @State private var model = DiscoverViewModel()
    @State private var didApplyDefaults = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                controls
                results
            }
            .padding(.vertical, 12)
        }
        .scrollIndicators(theme.showsScrollIndicators ? .visible : .hidden)
        .onChange(of: model.range) { _, _ in persistFilters() }
        .onChange(of: model.format) { _, _ in persistFilters() }
        .onChange(of: model.sort) { _, _ in persistFilters() }
        .onChange(of: model.selectedGenre) { _, _ in persistFilters() }
        .task {
            if !didApplyDefaults {
                model.applyDefaults(settings.values.discover,
                                    includeAdult: settings.allowsAdultDiscovery)
                didApplyDefaults = true
            }
            await model.loadGenres()
            if settings.values.discover.autoLoad {
                await reload()
            }
        }
    }

    // MARK: - Controls

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Range", selection: Binding(
                get: { model.range },
                set: { model.range = $0; Task { await reload() } }
            )) {
                ForEach(TopRange.allCases, id: \.self) { range in
                    Text(range.displayName).tag(range)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, theme.gutter)

            HStack(spacing: 10) {
                Menu {
                    Button("Any format") { model.format = nil; Task { await reload() } }
                    ForEach(AnimeFormat.allCases, id: \.self) { format in
                        Button(format.displayName) { model.format = format; Task { await reload() } }
                    }
                } label: {
                    Label(model.format?.displayName ?? "Any format",
                          systemImage: "line.3.horizontal.decrease.circle")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.bordered)

                if settings.values.discover.showSortMenu {
                Menu {
                    ForEach(SortOrder.allCases, id: \.self) { order in
                        Button {
                            model.sort = order
                            Task { await reload() }
                        } label: {
                            Label(order.displayName,
                                  systemImage: model.sort == order ? "checkmark" : "")
                        }
                    }
                } label: {
                    Label(model.sort.displayName, systemImage: "arrow.up.arrow.down")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.bordered)
                }

                if model.selectedGenre != nil {
                    Button {
                        model.selectedGenre = nil
                        Task { await reload() }
                    } label: {
                        Label("Clear genre", systemImage: "xmark.circle.fill")
                            .font(.subheadline)
                    }
                    .buttonStyle(.borderless)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, theme.gutter)

            if settings.values.discover.showGenreChips, !model.genres.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(model.genres, id: \.self) { genre in
                            Button {
                                Task {
                                    await model.select(genre: genre)
                                    await reload()
                                }
                            } label: {
                                Text(genre)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(model.selectedGenre == genre ? theme.accentColor : Color.aniSurface,
                                                in: Capsule())
                                    .foregroundStyle(model.selectedGenre == genre ? Color.aniOnAccent : Color.aniInk)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(model.selectedGenre == genre ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, theme.gutter)
                }
                .scrollIndicators(.hidden)
            }
        }
        .aniDesktopControlWidth()
    }

    // MARK: - Results

    @ViewBuilder
    private var results: some View {
        switch model.state {
        case .loading:
            StatusView(kind: .loading("Finding titles"))
        case .failed(let error):
            StatusView(kind: .failure(error)) {
                Task { await reload() }
            }
        case .loaded(let titles):
            if titles.isEmpty {
                StatusView(kind: .empty(title: "Nothing here yet",
                                        message: "Try another genre, format or time range.",
                                        symbol: "square.grid.2x2"))
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    ForEach(titles) { title in
                        NavigationLink(value: title) {
                            AnimeCard(title: title,
                                      showsMetadata: settings.values.discover.showFormatChips,
                                      showsScoreBadge: settings.values.discover.showScore,
                                      showsViewsBadge: settings.values.discover.showViews)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, theme.gutter)

                if settings.values.discover.showResultCount {
                    Text("Top \(titles.count) titles for this filter")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, theme.gutter)
                }
            }
        }
    }

    private var columns: [GridItem] {
        let fixed = settings.values.discover.gridColumns
        if fixed > 0 {
            return Array(repeating: GridItem(.flexible(), spacing: 12), count: fixed)
        }
        return [GridItem(.adaptive(minimum: 108, maximum: theme.gridMaxWidth), spacing: 12)]
    }

    private func reload() async {
        await model.load()
    }

    private func persistFilters() {
        guard settings.values.discover.rememberFilters else { return }
        settings.values.discover.defaultRange = model.range
        settings.values.discover.defaultFormat = model.format?.rawValue ?? ""
        settings.values.discover.defaultGenre = model.selectedGenre ?? ""
        settings.values.discover.sort = model.sort
    }
}
