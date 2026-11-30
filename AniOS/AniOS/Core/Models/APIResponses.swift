import Foundation

/// A page of search results. The API returns `data` plus `page`, `limit`, `total` and `hasMore`.
struct SearchPage: Decodable, Sendable {
    let data: [AnimeTitle]
    let page: Int
    let limit: Int
    let total: Int
    let hasMore: Bool
}

/// A page of `/recent`.
struct RecentPage: Decodable, Sendable {
    let data: [RecentEpisode]
    let page: Int
    let limit: Int
    let total: Int?
    let hasMore: Bool?
}

/// `/titles/{id}/episodes` returns the rows and a total.
struct EpisodePage: Decodable, Sendable {
    let data: [AnimeEpisode]
    let title: String?
    let total: Int?
}

/// Envelopes used by the API: `{ "data": … }` and `{ "error": { … } }`.
struct DataEnvelope<Value: Decodable & Sendable>: Decodable, Sendable {
    let data: Value
}

struct APIErrorPayload: Decodable, Sendable {
    struct Detail: Decodable, Sendable {
        let code: String?
        let message: String?
    }

    let error: Detail
}

enum TopRange: String, CaseIterable, Codable, Sendable {
    case today
    case week
    case month
    case all

    var displayName: String {
        switch self {
        case .today: return "Today"
        case .week: return "This week"
        case .month: return "This month"
        case .all: return "All time"
        }
    }
}

enum AnimeFormat: String, CaseIterable, Sendable {
    case tv = "TV"
    case movie = "MOVIE"
    case ova = "OVA"
    case ona = "ONA"
    case special = "SPECIAL"

    var displayName: String { rawValue.capitalized }
}
