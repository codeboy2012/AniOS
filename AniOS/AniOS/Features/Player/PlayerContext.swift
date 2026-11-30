import Foundation
import Observation

struct PlayerContext: Identifiable {
    let id = UUID()
    let series: AnimeSeries
    let episode: AnimeEpisode
}

/// The parts of the user's settings the player needs, copied so the state
/// machine can be exercised in tests without a settings store.
struct PlaybackPreferences: Equatable, Sendable {
    var preferredAudio: AudioLanguage = .sub
    var preferHardsub = false
    var automaticFallback = true
    var autoplayNext = true
    var includeAdult = false
    var startAt: Int?
    var controlsMode: PlayerControlsMode = .embedded

    // Player behaviour, all from documented embed parameters or commands.
    var host: String = DomainConfiguration.primaryHost
    var autoplay = true
    var autoSkip = false
    var theater = false
    var subtitles: String?
    var accentHex: String?
    var startMuted = false
    var autoUnmute = true
    var quality: Int = 0
    var playbackRate: Double = 1
    var showEpisodeBrowser = true
    var inPlaceEpisodeChange = true
    var seekStep = 10
    var readyTimeout = 30
    var progressInterval = 10
    var ambientGlow = false
    var qualityFallback = true

    static let `default` = PlaybackPreferences()
}
