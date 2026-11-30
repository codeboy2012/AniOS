import Foundation

/// One playable rendition of an episode.
///
/// ani.pm runs a single player; its embed API exposes audio/subtitle variants
/// (`sub`, `dub`, and burned-in "hard" versions) rather than third-party providers.
/// A `PlaybackSource` is therefore a variant of the one player, and "fallback"
/// means moving to another variant the API reports as available.
struct PlaybackSource: Hashable, Identifiable, Sendable {
    let language: AudioLanguage
    let hardsub: Bool

    var id: String { "\(language.rawValue)-\(hardsub ? "hard" : "soft")" }

    var displayName: String {
        switch (language, hardsub) {
        case (.sub, false): return "Sub"
        case (.dub, false): return "Dub"
        case (.sub, true): return "Sub (burned-in)"
        case (.dub, true): return "Dub (burned-in)"
        }
    }

    var shortName: String {
        switch (language, hardsub) {
        case (.sub, false): return "SUB"
        case (.dub, false): return "DUB"
        case (.sub, true): return "SUB·H"
        case (.dub, true): return "DUB·H"
        }
    }
}

/// Decides which renditions to try, in order, for one episode.
enum PlaybackPlan {
    /// Every variant the episode advertises, preferred one first.
    ///
    /// - Parameters:
    ///   - preferred: the viewer's audio choice.
    ///   - preferHardsub: whether burned-in subtitles should win over soft ones.
    ///   - fallbackEnabled: when false only the best available variant of the
    ///     preferred language is returned, so a failure is reported instead of
    ///     silently switching language.
    static func sources(for episode: AnimeEpisode,
                        preferred: AudioLanguage,
                        preferHardsub: Bool,
                        fallbackEnabled: Bool) -> [PlaybackSource] {
        let availability = episode.available
        var ordered: [PlaybackSource] = []

        func append(_ language: AudioLanguage) {
            let hard = language == .sub ? availability.subHard : availability.dubHard
            let soft = language == .sub ? availability.sub : availability.dub
            if preferHardsub, hard { ordered.append(PlaybackSource(language: language, hardsub: true)) }
            if soft { ordered.append(PlaybackSource(language: language, hardsub: false)) }
            if !preferHardsub, hard { ordered.append(PlaybackSource(language: language, hardsub: true)) }
        }

        append(preferred)

        if ordered.isEmpty {
            // The requested language is missing; the player itself falls back to
            // sub, so start there rather than reporting a failure.
            append(preferred == .dub ? .sub : .dub)
        }

        guard fallbackEnabled else { return Array(ordered.prefix(1)) }

        if !ordered.contains(where: { $0.language != preferred }) {
            append(preferred == .dub ? .sub : .dub)
        }

        var seen = Set<String>()
        return ordered.filter { seen.insert($0.id).inserted }
    }

    /// True when the episode has nothing to play at all.
    static func isUnavailable(_ episode: AnimeEpisode) -> Bool {
        let a = episode.available
        return !a.sub && !a.dub && !a.subHard && !a.dubHard
    }
}

/// The documented embed URL, built only from documented parameters.
///
/// `https://{host}/embed/ani/{anilistId}/{episode}/{sub|dub}` plus documented
/// query parameters. The host comes from the app's single domain configuration.
enum EmbedURLBuilder {
    static var origin: URL { DomainConfiguration.origin(DomainConfiguration.primaryHost) }

    static func url(anilistId: Int,
                    episode: Int,
                    source: PlaybackSource,
                    host: String = DomainConfiguration.primaryHost,
                    autoplay: Bool = true,
                    autoNext: Bool = true,
                    autoSkip: Bool = false,
                    theater: Bool = false,
                    includeAdult: Bool = false,
                    startAt: Int? = nil,
                    showEpisodeBrowser: Bool = true,
                    subtitles: String? = nil,
                    accentHex: String? = nil,
                    muted: Bool = false) -> URL? {
        guard anilistId > 0, episode > 0 else { return nil }
        let path = "embed/ani/\(anilistId)/\(episode)/\(source.language.rawValue)"
        var components = URLComponents(url: DomainConfiguration.origin(host).appendingPathComponent(path),
                                       resolvingAgainstBaseURL: false)
        var items = [
            URLQueryItem(name: "autoplay", value: autoplay ? "1" : "0"),
            URLQueryItem(name: "autonext", value: autoNext ? "1" : "0"),
            // `episodes` is documented: 0 hides the player's episode browser,
            // which is what AniOS Controls mode replaces with its own stepper.
            URLQueryItem(name: "episodes", value: showEpisodeBrowser ? "1" : "0"),
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "adult", value: includeAdult ? "1" : "0")
        ]
        if source.hardsub { items.append(URLQueryItem(name: "hardsub", value: "1")) }
        if autoSkip { items.append(URLQueryItem(name: "autoskip", value: "1")) }
        if theater { items.append(URLQueryItem(name: "theater", value: "1")) }
        if muted { items.append(URLQueryItem(name: "muted", value: "1")) }
        if let startAt, startAt > 30 { items.append(URLQueryItem(name: "start", value: String(startAt))) }
        if let subtitles, !subtitles.isEmpty { items.append(URLQueryItem(name: "subtitles", value: subtitles)) }
        if let accentHex, !accentHex.isEmpty { items.append(URLQueryItem(name: "color", value: accentHex)) }
        components?.queryItems = items
        return components?.url
    }

    /// Embed links arrive from the API as absolute URLs; only Ani.pm hosts are
    /// accepted, and the selected host always wins.
    static let allowedEmbedHosts: Set<String> = DomainConfiguration.supportedHosts

    static func validated(_ raw: String?, host: String = DomainConfiguration.primaryHost) -> URL? {
        guard let raw, let url = URL(string: raw), let urlHost = url.host?.lowercased() else { return nil }
        guard allowedEmbedHosts.contains(urlHost), url.scheme == "https" else { return nil }
        guard url.path.hasPrefix("/embed/") else { return nil }
        return DomainConfiguration.embedURL(raw, host: host)
    }
}
