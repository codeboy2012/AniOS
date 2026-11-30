import Foundation

/// The documented, key-less catalogue API.
///
/// Every request is built here so no screen has to know the URL shape, and the
/// base URL comes from the single active domain. The service answers with
/// `Cache-Control: private, no-store`, so responses are never cached on disk;
/// callers keep their own short-lived in-memory state instead.
struct AniAPI: Sendable {
    static let defaultBaseURL = DomainConfiguration.apiBase(host: DomainConfiguration.primaryHost)

    private let baseURL: URL
    private let client: HTTPFetching
    private let policy: NetworkPolicy
    private let decoder: JSONDecoder

    init(baseURL: URL = AniAPI.defaultBaseURL,
         client: HTTPFetching = URLSessionHTTPClient(),
         policy: NetworkPolicy = .default) {
        self.baseURL = baseURL
        self.client = client
        self.policy = policy
        self.decoder = JSONDecoder()
    }

    // MARK: - Endpoints

    func search(query: String, page: Int = 1, limit: Int = 24) async throws -> SearchPage {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2, trimmed.count <= 120 else {
            throw APIError.http(status: 400, code: "invalid-query", message: "Type at least two characters.")
        }
        var items = [URLQueryItem(name: "q", value: trimmed)]
        items.append(URLQueryItem(name: "page", value: String(page)))
        items.append(URLQueryItem(name: "limit", value: String(min(max(limit, 1), 50))))
        return try await get("titles", query: items)
    }

    func title(anilistId: Int) async throws -> AnimeTitle {
        let envelope: DataEnvelope<AnimeTitle> = try await get("titles/\(anilistId)")
        return envelope.data
    }

    func series(anilistId: Int) async throws -> AnimeSeries {
        let envelope: DataEnvelope<AnimeSeries> = try await get("series/\(anilistId)")
        return envelope.data
    }

    func episodes(anilistId: Int) async throws -> [AnimeEpisode] {
        let page: EpisodePage = try await get("titles/\(anilistId)/episodes")
        return page.data
    }

    func recent(page: Int = 1, limit: Int = 24) async throws -> RecentPage {
        let items = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "limit", value: String(min(max(limit, 1), 100)))
        ]
        return try await get("recent", query: items)
    }

    func schedule() async throws -> [ScheduleEntry] {
        let envelope: DataEnvelope<[ScheduleEntry]> = try await get("schedule")
        return envelope.data
    }

    func top(range: TopRange = .week,
             genre: String? = nil,
             format: AnimeFormat? = nil,
             limit: Int = 24) async throws -> [AnimeTitle] {
        var items = [
            URLQueryItem(name: "range", value: range.rawValue),
            URLQueryItem(name: "limit", value: String(min(max(limit, 1), 100)))
        ]
        if let genre, !genre.isEmpty { items.append(URLQueryItem(name: "genre", value: genre)) }
        if let format { items.append(URLQueryItem(name: "format", value: format.rawValue)) }
        let envelope: DataEnvelope<[AnimeTitle]> = try await get("top", query: items)
        return envelope.data
    }

    func lookup(anilistIds: [Int]) async throws -> [LookupResult] {
        guard !anilistIds.isEmpty else { return [] }
        let ids = anilistIds.prefix(50).map(String.init).joined(separator: ",")
        let envelope: DataEnvelope<[LookupResult]> = try await get("lookup", query: [
            URLQueryItem(name: "anilist", value: ids)
        ])
        return envelope.data
    }

    // MARK: - Transport

    private func get<Value: Decodable & Sendable>(_ path: String,
                                                  query: [URLQueryItem] = []) async throws -> Value {
        guard var components = URLComponents(url: baseURL.appendingPathComponent(path),
                                             resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw APIError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(AniPlatform.userAgent, forHTTPHeaderField: "User-Agent")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = policy.requestTimeout

        let (data, response) = try await send(request)
        guard (200..<300).contains(response.statusCode) else {
            throw httpError(data: data, response: response)
        }
        do {
            return try decoder.decode(Value.self, from: data)
        } catch {
            throw APIError.map(error, response: response, body: data)
        }
    }

    /// Sends a request, retrying only what the policy and the error allow.
    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var attempt = 0
        while true {
            let started = Date()
            do {
                let (data, response) = try await client.fetch(request)
                let elapsed = Int(Date().timeIntervalSince(started) * 1000)
                await record(request, status: response.statusCode, bytes: data.count, milliseconds: elapsed)
                if (200..<300).contains(response.statusCode) {
                    return (data, response)
                }
                let error = httpError(data: data, response: response)
                if attempt >= policy.retryCount || !error.isRetryable {
                    return (data, response)
                }
            } catch {
                let mapped = APIError.map(error)
                if mapped == .cancelled { throw mapped }
                let retryable = mapped.isRetryable && (policy.retryOnTimeout || mapped != .timedOut)
                await record(request, status: 0, bytes: 0,
                             milliseconds: Int(Date().timeIntervalSince(started) * 1000),
                             error: mapped)
                if attempt >= policy.retryCount || !retryable { throw mapped }
            }

            attempt += 1
            let delay = policy.delay(forAttempt: attempt)
            if delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
    }

    private func httpError(data: Data, response: HTTPURLResponse) -> APIError {
        let payload = try? decoder.decode(APIErrorPayload.self, from: data)
        return .http(status: response.statusCode,
                     code: payload?.error.code,
                     message: payload?.error.message)
    }

    /// Logs path, status, size and duration. The query string is deliberately
    /// omitted so search terms never reach the diagnostic log.
    private func record(_ request: URLRequest,
                        status: Int,
                        bytes: Int,
                        milliseconds: Int,
                        error: APIError? = nil) async {
        let path = request.url?.path ?? "?"
        let detail = error.map { " · \($0.localizedDescription)" } ?? ""
        await Diagnostics.shared.log("api",
                                     "\(request.httpMethod ?? "GET") \(path) → \(status) · \(bytes) B · \(milliseconds) ms\(detail)",
                                     level: error == nil ? "info" : "warning")
    }
}
