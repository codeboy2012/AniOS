import Foundation

/// A row from `/recent` (newest episodes added to ani.pm).
struct RecentEpisode: Codable, Identifiable, Hashable, Sendable {
    let anilistId: Int
    let title: String
    let poster: String?
    let episode: Int
    let episodeTitle: String?
    let sub: Bool
    let dub: Bool
    let addedAt: String
    let runtimeSeconds: Int?
    let adult: Bool
    let embed: String?

    var id: String { "\(anilistId)-\(episode)" }

    var posterURL: URL? { poster.flatMap(URL.init(string:)) }

    var addedDate: Date? {
        // The API sends ISO-8601 with fractional seconds ("2026-11-25T17:18:07.027Z").
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: addedAt) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: addedAt)
    }

    var availabilityLabel: String {
        switch (sub, dub) {
        case (true, true): return "Sub · Dub"
        case (true, false): return "Sub"
        case (false, true): return "Dub"
        case (false, false): return "Unavailable"
        }
    }
}

/// A row from `/schedule` (this week's releases, sub and dub).
struct ScheduleEntry: Codable, Identifiable, Hashable, Sendable {
    let anilistId: Int
    let title: String
    let episode: Int
    let kind: String
    let airingAt: String
    let final: Bool?
    let delayed: Bool?
    let onAniPm: Bool
    let adult: Bool
    let embed: String?

    var id: String { "\(anilistId)-\(episode)-\(kind)" }

    var airDate: Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: airingAt) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: airingAt)
    }

    var isDub: Bool { kind.lowercased() == "dub" }
}

/// `/lookup?anilist=…&mal=…` — up to 50 ids per call.
struct LookupResult: Codable, Sendable {
    let query: Query?
    let available: Bool
    let anilistId: Int?
    let malId: Int?
    let title: String?
    let episodes: AnimeTitle.EpisodeCounts?
    let embed: String?

    struct Query: Codable, Sendable {
        let anilist: String?
        let mal: String?
    }
}
