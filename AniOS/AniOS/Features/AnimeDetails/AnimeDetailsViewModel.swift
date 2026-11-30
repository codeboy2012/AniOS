import Foundation
import Observation

@MainActor
@Observable
final class AnimeDetailsViewModel {
    enum State {
        case loading
        case loaded(AnimeSeries)
        case failed(APIError)
    }

    let seed: AnimeTitle
    private let catalog: CatalogProviding
    private(set) var state: State = .loading

    init(title: AnimeTitle, catalog: CatalogProviding = AppServices.catalog) {
        self.seed = title
        self.catalog = catalog
    }

    var series: AnimeSeries? {
        if case .loaded(let series) = state { return series }
        return nil
    }

    /// Episodes that have at least one playable rendition.
    var playableEpisodes: [AnimeEpisode] {
        (series?.episodes ?? []).filter { !PlaybackPlan.isUnavailable($0) }
    }

    var firstPlayableEpisode: AnimeEpisode? {
        playableEpisodes.min { $0.number < $1.number }
    }

    func load() async {
        if case .loaded = state { return }
        state = .loading
        do {
            let series = try await catalog.series(anilistId: seed.anilistId)
            state = .loaded(series)
        } catch is CancellationError {
            return
        } catch {
            state = .failed(APIError.map(error))
        }
    }
}
