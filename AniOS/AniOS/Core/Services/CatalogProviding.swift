import Foundation

/// The slice of the catalogue every screen depends on. View models take this
/// protocol so tests can substitute recorded responses.
protocol CatalogProviding: Sendable {
    func homeFeeds(includeAdult: Bool, forceRefresh: Bool) async throws -> HomeFeeds
    func discover(range: TopRange, genre: String?, format: AnimeFormat?, includeAdult: Bool) async throws -> [AnimeTitle]
    func search(_ query: String, page: Int, includeAdult: Bool, limit: Int) async throws -> SearchPage
    func series(anilistId: Int) async throws -> AnimeSeries
    func genres() async throws -> [String]
}

extension CatalogProviding {
    func homeFeeds(includeAdult: Bool) async throws -> HomeFeeds {
        try await homeFeeds(includeAdult: includeAdult, forceRefresh: false)
    }

    func search(_ query: String, page: Int, includeAdult: Bool) async throws -> SearchPage {
        try await search(query, page: page, includeAdult: includeAdult, limit: 24)
    }
}

extension AnimeCatalog: CatalogProviding {}
