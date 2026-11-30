import SwiftUI

struct LibraryView: View {
    enum Section: String, CaseIterable {
        case favorites = "Favourites"
        case history = "History"
    }

    @Environment(SettingsStore.self) private var settings
    @Environment(LibraryStore.self) private var library
    @Environment(\.aniTheme) private var theme

    @State private var section: Section = .favorites
    @State private var confirmClear = false
    @State private var pendingClear: Section?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Section", selection: $section) {
                    ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, theme.gutter)
                .padding(.top, 8)
                .aniDesktopControlWidth(420)

                switch section {
                case .favorites: favorites
                case .history: history
                }
            }
            .padding(.bottom, 32)
        }
        .scrollIndicators(theme.showsScrollIndicators ? .visible : .hidden)
        .background(AniBackground())
        .toolbar {
            ToolbarItem(placement: AniToolbarPlacement.trailing) {
                Menu {
                    Button("Clear history", role: .destructive) {
                        requestClear(.history)
                    }
                    .disabled(library.history.isEmpty)
                    Button("Clear favourites", role: .destructive) {
                        requestClear(.favorites)
                    }
                    .disabled(library.favorites.isEmpty)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Library options")
            }
        }
        .confirmationDialog("Remove this local data?",
                            isPresented: $confirmClear,
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let target = pendingClear {
                    switch target {
                    case .history: library.clearHistory()
                    case .favorites: library.clearFavorites()
                    }
                }
                pendingClear = nil
            }
            Button("Cancel", role: .cancel) { pendingClear = nil }
        } message: {
            Text("This only clears data stored on this device. Ani.pm is not affected.")
        }
    }

    // MARK: - Favourites

    private var favorites: some View {
        Group {
            if library.favorites.isEmpty {
                ContentUnavailableView {
                    Label("No favourites yet", systemImage: "heart")
                } description: {
                    Text("Tap the heart on a title to keep it here.")
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 108, maximum: theme.gridMaxWidth), spacing: 12)],
                          alignment: .leading,
                          spacing: 16) {
                    ForEach(library.favorites) { favorite in
                        NavigationLink(value: stubbedTitle(favorite)) {
                            VStack(alignment: .leading, spacing: 6) {
                                PosterImage(url: favorite.posterURL,
                                            aspectRatio: theme.posterAspect,
                                            cornerRadius: theme.cornerRadius,
                                            showsBorder: theme.showsPosterBorder,
                                            showsShadow: theme.showsPosterShadow)
                                    .modifier(HistoryBlur(enabled: settings.values.privacy.blurHistoryPosters))
                                Text(favorite.title)
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.aniInk)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Remove", role: .destructive) {
                                library.removeFavorite(anilistId: favorite.anilistId)
                            }
                        }
                    }
                }
                .padding(.horizontal, theme.gutter)
            }
        }
    }

    // MARK: - History

    private var history: some View {
        Group {
            if library.history.isEmpty {
                ContentUnavailableView {
                    Label("Nothing watched yet", systemImage: "clock.arrow.circlepath")
                } description: {
                    Text("Episodes you play appear here with your progress.")
                }
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(library.history) { entry in
                        NavigationLink(value: stubbedTitle(entry)) {
                            HStack(spacing: 12) {
                                PosterImage(url: entry.posterURL,
                                            aspectRatio: theme.posterAspect,
                                            cornerRadius: 8,
                                            showsBorder: theme.showsPosterBorder)
                                    .frame(width: theme.compactRows ? 34 : 44)
                                    .modifier(HistoryBlur(enabled: settings.values.privacy.blurHistoryPosters))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(settings.values.privacy.hideTitlesInHistory
                                         ? "Episode \(entry.episode)"
                                         : entry.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Color.aniInk)
                                        .lineLimit(1)
                                    Text("Episode \(entry.episode) · \(Int(entry.progress * 100))%")
                                        .font(AniType.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Button {
                                    library.removeHistory(id: entry.id)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove episode \(entry.episode) from history")
                            }
                            .padding(10)
                            .background(Color.aniSurface, in: theme.shape(12))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Remove", role: .destructive) { library.removeHistory(id: entry.id) }
                        }
                    }
                }
                .padding(.horizontal, theme.gutter)
            }
        }
    }

    // MARK: - Helpers

    private func requestClear(_ target: Section) {
        guard settings.values.privacy.confirmDestructive else {
            switch target {
            case .history: library.clearHistory()
            case .favorites: library.clearFavorites()
            }
            return
        }
        pendingClear = target
        confirmClear = true
    }

    private func stubbedTitle(_ favorite: FavoriteTitle) -> AnimeTitle {
        AnimeTitle(anilistId: favorite.anilistId,
                   malId: nil, title: favorite.title, nativeTitle: nil, format: nil,
                   status: nil, year: nil, season: nil, score: nil, rating: nil,
                   durationMinutes: nil, episodes: nil, genres: [], studios: [],
                   adult: false, synopsis: nil, poster: favorite.poster, banner: nil,
                   url: nil, embed: nil, views: nil)
    }

    private func stubbedTitle(_ entry: HistoryEntry) -> AnimeTitle {
        AnimeTitle(anilistId: entry.anilistId,
                   malId: nil, title: entry.title, nativeTitle: nil, format: nil,
                   status: nil, year: nil, season: nil, score: nil, rating: nil,
                   durationMinutes: nil, episodes: nil, genres: [], studios: [],
                   adult: false, synopsis: nil, poster: entry.poster, banner: nil,
                   url: nil, embed: nil, views: nil)
    }
}
