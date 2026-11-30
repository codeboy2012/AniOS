import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    enum State {
        case loading
        case loaded(HomeFeeds)
        case failed(APIError)
    }

    private let catalog: CatalogProviding
    private(set) var state: State = .loading
    private(set) var isRefreshing = false
    private(set) var lastLoaded: Date?

    init(catalog: CatalogProviding = AppServices.catalog) {
        self.catalog = catalog
    }

    func load(includeAdult: Bool, refresh: Bool = false) async {
        if refresh {
            isRefreshing = true
        } else if case .loaded = state {
            // Keep the current content on screen while a background refresh runs.
        } else {
            state = .loading
        }
        do {
            let feeds = try await catalog.homeFeeds(includeAdult: includeAdult, forceRefresh: refresh)
            state = .loaded(feeds)
            lastLoaded = .now
        } catch is CancellationError {
            // Leaving the screen; keep whatever was shown.
        } catch {
            if case .loaded = state, !refresh {
                // A background refresh failed; stale content is better than an
                // error screen over content that is already usable.
            } else {
                state = .failed(APIError.map(error))
            }
        }
        isRefreshing = false
    }
}
