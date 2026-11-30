import XCTest
@testable import AniOS

actor MockCatalog: CatalogProviding {
    var searchPages: [Int: SearchPage] = [:]
    var searchError: APIError?
    private(set) var searchCalls: [(query: String, page: Int)] = []
    var seriesValue: AnimeSeries
    var homeValue: HomeFeeds
    var discoverValue: [AnimeTitle] = []
    var genresValue: [String] = []

    init(series: AnimeSeries, home: HomeFeeds) {
        self.seriesValue = series
        self.homeValue = home
    }

    func setSearchPages(_ pages: [Int: SearchPage]) { searchPages = pages }
    func setSearchError(_ error: APIError?) { searchError = error }
    func calls() -> [(query: String, page: Int)] { searchCalls }

    func homeFeeds(includeAdult: Bool, forceRefresh: Bool) async throws -> HomeFeeds { homeValue }
    func discover(range: TopRange, genre: String?, format: AnimeFormat?, includeAdult: Bool) async throws -> [AnimeTitle] { discoverValue }
    func search(_ query: String, page: Int, includeAdult: Bool, limit: Int) async throws -> SearchPage {
        searchCalls.append((query, page))
        if let searchError { throw searchError }
        guard let pageValue = searchPages[page] else {
            return SearchPage(data: [], page: page, limit: 24, total: 0, hasMore: false)
        }
        return pageValue
    }
    func series(anilistId: Int) async throws -> AnimeSeries { seriesValue }
    func genres() async throws -> [String] { genresValue }
}

@MainActor
final class SearchViewModelTests: XCTestCase {
    private func makeTitle(_ id: Int) -> AnimeTitle {
        AnimeTitle(anilistId: id, malId: nil, title: "Title \(id)", nativeTitle: nil,
                   format: "TV", status: nil, year: nil, season: nil, score: nil,
                   rating: nil, durationMinutes: nil, episodes: nil, genres: [],
                   studios: [], adult: false, synopsis: nil, poster: nil, banner: nil,
                   url: nil, embed: nil, views: nil)
    }

    private func makeCatalog() -> MockCatalog {
        let series = AnimeSeries(title: makeTitle(1), episodes: [])
        let feeds = HomeFeeds(trending: [], popular: [], recentlyUpdated: [],
                              airingThisWeek: [], allTitles: [])
        return MockCatalog(series: series, home: feeds)
    }

    func testShortQueryDoesNotSearch() async {
        let catalog = await makeCatalog()
        let model = SearchViewModel(catalog: catalog, debounceNanoseconds: 0)
        model.update(query: "a", includeAdult: false)
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(model.state, .idle)
        let calls = await catalog.calls()
        XCTAssertTrue(calls.isEmpty)
    }

    func testQueryIsTrimmedAndSearchesOnce() async {
        let catalog = await makeCatalog()
        await catalog.setSearchPages([1: SearchPage(data: [makeTitle(2)], page: 1, limit: 24, total: 1, hasMore: false)])
        let model = SearchViewModel(catalog: catalog, debounceNanoseconds: 0)

        model.update(query: "  frieren  ", includeAdult: false)
        try? await Task.sleep(nanoseconds: 150_000_000)

        XCTAssertEqual(model.state, .results)
        XCTAssertEqual(model.results.map(\.anilistId), [2])
        let calls = await catalog.calls()
        XCTAssertEqual(calls.map(\.query), ["frieren"])
        XCTAssertEqual(calls.map(\.page), [1])
    }

    func testEmptyResultsReportEmptyState() async {
        let catalog = await makeCatalog()
        await catalog.setSearchPages([1: SearchPage(data: [], page: 1, limit: 24, total: 0, hasMore: false)])
        let model = SearchViewModel(catalog: catalog, debounceNanoseconds: 0)
        model.update(query: "zzzz", includeAdult: false)
        try? await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertEqual(model.state, .empty)
    }

    func testPaginationAppendsWithoutDuplicates() async {
        let catalog = await makeCatalog()
        await catalog.setSearchPages([
            1: SearchPage(data: [makeTitle(1), makeTitle(2)], page: 1, limit: 2, total: 3, hasMore: true),
            2: SearchPage(data: [makeTitle(2), makeTitle(3)], page: 2, limit: 2, total: 3, hasMore: false)
        ])
        let model = SearchViewModel(catalog: catalog, debounceNanoseconds: 0)
        model.update(query: "frieren", includeAdult: false)
        try? await Task.sleep(nanoseconds: 150_000_000)

        await model.loadMore(includeAdult: false)

        XCTAssertEqual(model.results.map(\.anilistId), [1, 2, 3])
        XCTAssertFalse(model.hasMore)
        let calls = await catalog.calls()
        XCTAssertEqual(calls.map(\.page), [1, 2])
    }

    func testFailureSurfacesMessage() async {
        let catalog = await makeCatalog()
        await catalog.setSearchError(.offline)
        let model = SearchViewModel(catalog: catalog, debounceNanoseconds: 0)
        model.update(query: "frieren", includeAdult: false)
        try? await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertEqual(model.state, .failed("You appear to be offline."))
    }
}
