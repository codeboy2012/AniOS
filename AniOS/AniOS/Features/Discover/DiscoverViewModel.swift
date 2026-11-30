import Foundation
import Observation

@MainActor
@Observable
final class DiscoverViewModel {
    enum State {
        case loading
        case loaded([AnimeTitle])
        case failed(APIError)
    }

    private let catalog: CatalogProviding
    private(set) var state: State = .loading
    private(set) var genres: [String] = []

    var selectedGenre: String?
    var range: TopRange = .week
    var format: AnimeFormat?
    var sort: SortOrder = .relevance

    private var minimumScore: Double = 0
    private var limit = 60
    private var excludedGenres: [String] = []
    private var onlyPlayable = true
    private var includeAdult = false
    private var didApplyDefaults = false

    init(catalog: CatalogProviding = AppServices.catalog) {
        self.catalog = catalog
    }

    /// Applies the viewer's saved Discover defaults once, so returning to the
    /// screen keeps whatever filter they were just using.
    func applyDefaults(_ settings: DiscoverSettings, includeAdult: Bool) {
        if !didApplyDefaults {
            range = settings.defaultRange
            format = AnimeFormat(rawValue: settings.defaultFormat)
            selectedGenre = settings.defaultGenre.isEmpty ? nil : settings.defaultGenre
            sort = settings.sort
            minimumScore = settings.minimumScore
            limit = settings.limit
            excludedGenres = settings.excludedGenreList
            onlyPlayable = settings.onlyPlayable
            didApplyDefaults = true
        }
        self.includeAdult = includeAdult
    }

    func loadGenres() async {
        guard genres.isEmpty else { return }
        do {
            genres = try await catalog.genres()
        } catch {
            // Genres are a filter convenience; browsing still works without them.
            genres = []
        }
    }

    func load() async {
        if case .loaded = state {} else { state = .loading }
        do {
            let titles = try await catalog.discover(range: range,
                                                    genre: selectedGenre,
                                                    format: format,
                                                    includeAdult: includeAdult)
            state = .loaded(refine(titles))
        } catch is CancellationError {
            return
        } catch {
            state = .failed(APIError.map(error))
        }
    }

    func select(genre: String?) async {
        selectedGenre = (selectedGenre == genre) ? nil : genre
    }

    private func refine(_ titles: [AnimeTitle]) -> [AnimeTitle] {
        let excluded = Set(excludedGenres.map { $0.lowercased() })
        var filtered = titles.filter { title in
            guard title.score ?? 0 >= minimumScore else { return false }
            if onlyPlayable, title.embed == nil { return false }
            if !excluded.isEmpty {
                let genres = Set(title.genres.map { $0.lowercased() })
                if !genres.isDisjoint(with: excluded) { return false }
            }
            return true
        }

        switch sort {
        case .relevance:
            break
        case .score:
            filtered.sort { ($0.score ?? 0) > ($1.score ?? 0) }
        case .newest:
            filtered.sort { ($0.year ?? 0) > ($1.year ?? 0) }
        case .title:
            filtered.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }

        return Array(filtered.prefix(limit))
    }
}
