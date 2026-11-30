import Foundation

/// A catalogue title as returned by `ani.pm/api/partner/v1`.
///
/// Fields are optional wherever the live API can omit them: `/top` adds `views`,
/// search results and `/titles/{id}` do not, and several metadata fields are null
/// for freshly added titles.
struct AnimeTitle: Codable, Identifiable, Hashable, Sendable {
    let anilistId: Int
    let malId: Int?
    let title: String
    let nativeTitle: String?
    let format: String?
    let status: String?
    let year: Int?
    let season: String?
    let score: Double?
    let rating: String?
    let durationMinutes: Int?
    let episodes: EpisodeCounts?
    let genres: [String]
    let studios: [String]
    let adult: Bool
    let synopsis: String?
    let poster: String?
    let banner: String?
    let url: String?
    let embed: String?
    let views: Int?

    var id: Int { anilistId }

    var posterURL: URL? { poster.flatMap(URL.init(string:)) }
    var bannerURL: URL? { banner.flatMap(URL.init(string:)) }
    var siteURL: URL? { url.flatMap(URL.init(string:)) }

    /// "TV · 2023 · 28 episodes", skipping the parts the API did not provide.
    var metadataLine: String {
        [format, year.map(String.init)]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    struct EpisodeCounts: Codable, Hashable, Sendable {
        let total: Int?
        let sub: Int?
        let dub: Int?

        var bestTotal: Int? { total ?? sub ?? dub }
    }
}

/// One episode row from `/series/{id}` or `/titles/{id}/episodes`.
struct AnimeEpisode: Codable, Identifiable, Hashable, Sendable {
    struct Availability: Codable, Hashable, Sendable {
        let sub: Bool
        let dub: Bool
        let subHard: Bool
        let dubHard: Bool

        init(sub: Bool = false, dub: Bool = false, subHard: Bool = false, dubHard: Bool = false) {
            self.sub = sub
            self.dub = dub
            self.subHard = subHard
            self.dubHard = dubHard
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            sub = try c.decodeIfPresent(Bool.self, forKey: .sub) ?? false
            dub = try c.decodeIfPresent(Bool.self, forKey: .dub) ?? false
            subHard = try c.decodeIfPresent(Bool.self, forKey: .subHard) ?? false
            dubHard = try c.decodeIfPresent(Bool.self, forKey: .dubHard) ?? false
        }
    }

    struct EmbedLinks: Codable, Hashable, Sendable {
        let sub: String?
        let dub: String?
        let subHard: String?
        let dubHard: String?

        func url(for language: AudioLanguage, hardsub: Bool) -> URL? {
            let raw: String?
            switch (language, hardsub) {
            case (.sub, false): raw = sub
            case (.dub, false): raw = dub
            case (.sub, true): raw = subHard ?? sub
            case (.dub, true): raw = dubHard ?? dub
            }
            return raw.flatMap(URL.init(string:))
        }
    }

    let number: Int
    let title: String?
    let runtimeSeconds: Int?
    let aired: String?
    let thumbnail: String?
    let available: Availability
    let embed: EmbedLinks?

    var id: Int { number }

    var thumbnailURL: URL? { thumbnail.flatMap(URL.init(string:)) }

    var durationLabel: String? {
        guard let runtimeSeconds, runtimeSeconds > 0 else { return nil }
        return Duration.seconds(runtimeSeconds).formatted(.time(pattern: .minuteSecond))
    }

    var displayTitle: String { title ?? "Episode \(number)" }
}

/// `/series/{id}` returns the flat title object plus `episodeList`.
struct AnimeSeries: Decodable, Sendable {
    let title: AnimeTitle
    let episodes: [AnimeEpisode]

    private enum CodingKeys: String, CodingKey {
        case episodeList
    }

    init(from decoder: Decoder) throws {
        title = try AnimeTitle(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        episodes = try c.decodeIfPresent([AnimeEpisode].self, forKey: .episodeList) ?? []
    }

    init(title: AnimeTitle, episodes: [AnimeEpisode]) {
        self.title = title
        self.episodes = episodes
    }
}

enum AudioLanguage: String, SettingEnum {
    case sub
    case dub

    static let fallback: AudioLanguage = .sub

    var displayName: String {
        switch self {
        case .sub: return "Sub"
        case .dub: return "Dub"
        }
    }
}
