import Foundation

/// Coordinates the API for screens and keeps a small in-memory cache.
///
/// The REST API answers `Cache-Control: private, no-store`, so nothing is cached
/// on disk. Home feeds are memoised for a configurable, short window, series
/// responses for the app run, and concurrent requests for the same thing share
/// one task instead of hitting the network twice.
actor AnimeCatalog {
    private var api: AniAPI
    private let client: HTTPFetching
    private var host: String
    private var policy: NetworkPolicy

    private var seriesCache: [Int: AnimeSeries] = [:]
    private var genreCache: [String]?
    private var inflight: [Int: Task<AnimeSeries, Error>] = [:]

    private var homeCache: (feeds: HomeFeeds, date: Date, includeAdult: Bool)?
    private var inflightHome: Task<HomeFeeds, Error>?
    private var inflightHomeAdult = false
    private var homeLifetime: TimeInterval = 120

    init(client: HTTPFetching = URLSessionHTTPClient(),
         host: String = DomainConfiguration.primaryHost,
         policy: NetworkPolicy = .default) {
        self.client = client
        self.host = host
        self.policy = policy
        self.api = AniAPI(baseURL: DomainConfiguration.apiBase(host: host),
                          client: client,
                          policy: policy)
    }

    /// Points the catalogue at a new domain, or applies a new network policy.
    /// Any change clears derived caches so a viewer never sees the old host's
    /// data labelled with the new one.
    func reconfigure(host newHost: String, policy newPolicy: NetworkPolicy, cacheLifetime: TimeInterval) {
        homeLifetime = max(0, cacheLifetime)
        guard newHost != host || newPolicy != policy else { return }
        host = newHost
        policy = newPolicy
        api = AniAPI(baseURL: DomainConfiguration.apiBase(host: newHost),
                     client: client,
                     policy: newPolicy)
        invalidateCaches()
    }

    var activeHost: String { host }
    var activePolicy: NetworkPolicy { policy }

    // MARK: - Feeds

    func homeFeeds(includeAdult: Bool, forceRefresh: Bool = false) async throws -> HomeFeeds {
        if !forceRefresh,
           let homeCache,
           homeCache.includeAdult == includeAdult,
           Date().timeIntervalSince(homeCache.date) < homeLifetime {
            return homeCache.feeds
        }

        if let inflightHome, inflightHomeAdult == includeAdult {
            return try await inflightHome.value
        }

        let task = Task { try await self.loadHomeFeeds(includeAdult: includeAdult) }
        inflightHome = task
        inflightHomeAdult = includeAdult
        defer { inflightHome = nil }

        do {
            let feeds = try await task.value
            homeCache = (feeds, .now, includeAdult)
            return feeds
        } catch is CancellationError {
            throw APIError.cancelled
        } catch {
            throw APIError.map(error)
        }
    }

    private func loadHomeFeeds(includeAdult: Bool) async throws -> HomeFeeds {
        async let trending = api.top(range: .week, limit: 20)
        async let popular = api.top(range: .all, limit: 20)
        async let recent = api.recent(limit: 20)
        async let schedule = api.schedule()

        let trendingTitles = try await trending
        let popularTitles = try await popular
        let recentPage = try await recent
        let scheduleRows = try await schedule

        let filter: (Bool) -> Bool = { adult in includeAdult || !adult }

        return HomeFeeds(
            trending: trendingTitles.filter { filter($0.adult) },
            popular: popularTitles.filter { filter($0.adult) },
            recentlyUpdated: recentPage.data.filter { filter($0.adult) },
            airingThisWeek: scheduleRows
                .filter { filter($0.adult) && $0.onAniPm }
                .sorted { ($0.airDate ?? .distantFuture) < ($1.airDate ?? .distantFuture) },
            allTitles: trendingTitles + popularTitles
        )
    }

    func discover(range: TopRange, genre: String?, format: AnimeFormat?, includeAdult: Bool) async throws -> [AnimeTitle] {
        let titles = try await api.top(range: range, genre: genre, format: format, limit: 60)
        return includeAdult ? titles : titles.filter { !$0.adult }
    }

    func search(_ query: String, page: Int, includeAdult: Bool, limit: Int = 24) async throws -> SearchPage {
        let page = try await api.search(query: query, page: page, limit: limit)
        guard !includeAdult else { return page }
        return SearchPage(data: page.data.filter { !$0.adult },
                          page: page.page,
                          limit: page.limit,
                          total: page.total,
                          hasMore: page.hasMore)
    }

    func series(anilistId: Int) async throws -> AnimeSeries {
        if let cached = seriesCache[anilistId] { return cached }
        if let running = inflight[anilistId] { return try await running.value }

        let task = Task { try await api.series(anilistId: anilistId) }
        inflight[anilistId] = task
        defer { inflight[anilistId] = nil }
        do {
            let series = try await task.value
            seriesCache[anilistId] = series
            return series
        } catch {
            throw APIError.map(error)
        }
    }

    func genres() async throws -> [String] {
        if let genreCache { return genreCache }
        let titles = try await api.top(range: .all, limit: 100)
        let list = GenreCatalog.popular(from: titles, minimumCount: 2)
        genreCache = list.isEmpty ? GenreCatalog.genres(from: titles) : list
        return genreCache ?? []
    }

    /// Clears everything derived from the previous domain.
    func invalidateCaches() {
        seriesCache.removeAll()
        genreCache = nil
        inflight.removeAll()
        homeCache = nil
    }

    private func invalidate() {
        invalidateCaches()
    }
}

struct HomeFeeds: Sendable {
    let trending: [AnimeTitle]
    let popular: [AnimeTitle]
    let recentlyUpdated: [RecentEpisode]
    let airingThisWeek: [ScheduleEntry]
    let allTitles: [AnimeTitle]
}
