import Foundation
import Observation

/// Playback state machine for one title.
///
/// It owns the ordered list of renditions for the current episode, the iframe
/// document handed to the web view, and the decision of when a failure should
/// move to the next rendition or be reported to the viewer. Audio recovery and
/// quality/speed application use only documented commands.
@MainActor
@Observable
final class PlayerViewModel {
    enum PlaybackFailure: Equatable {
        case noPlayableSource
        case embed(code: String, message: String)
        case timedOut
        case offline

        var message: String {
            switch self {
            case .noPlayableSource:
                return "This episode has no available video on Ani.pm."
            case let .embed(_, message):
                return message
            case .timedOut:
                return "The player did not start in time."
            case .offline:
                return "The connection dropped while the player was loading."
            }
        }

        var canRetry: Bool {
            if case .noPlayableSource = self { return false }
            return true
        }
    }

    let series: AnimeSeries
    private(set) var episode: AnimeEpisode
    private(set) var preferences: PlaybackPreferences

    private(set) var sources: [PlaybackSource] = []
    private(set) var sourceIndex = 0
    private(set) var phase: Phase = .preparing
    private(set) var position: Double = 0
    private(set) var duration: Double = 0
    private(set) var reloadToken = 0
    private(set) var statusMessage: String?
    private(set) var didFallBack = false
    private(set) var isPaused = true
    private(set) var qualityHeight: Int?
    private(set) var subtitleLabel: String?
    private(set) var isMuted = false

    // Documented player state the app mirrors for its own controls.
    private(set) var qualities: [Int] = []
    private(set) var subtitleTracks: [String] = []
    private(set) var playbackRate: Double = 1
    private(set) var isTheater = false
    private(set) var isBuffering = false
    private(set) var awaitingPress = false

    /// Episode neighbours as the player itself reports them; AniOS's own
    /// episode list is the fallback until the embed has spoken.
    private var embedHasNext: Bool?
    private var embedHasPrevious: Bool?

    var onProgress: ((Double, Double) -> Void)?
    /// Called when the viewer deliberately changes mute, so the preference can
    /// be remembered only when they asked for that.
    var onMutePreference: ((Bool) -> Void)?
    weak var commandSink: (any PlayerCommandSink)?

    enum Phase: Equatable {
        case preparing
        case playing
        case ended
        case failed(PlaybackFailure)
    }

    private var readyWatchdog: Task<Void, Never>?
    private var lastProgressReport = Date.distantPast
    private var exhausted: Set<String> = []
    private var didAutoUnmute = false
    private var didApplyQuality = false
    private var didApplyRate = false
    private var didApplyTheater = false

    init(context: PlayerContext, preferences: PlaybackPreferences = .default) {
        self.series = context.series
        self.episode = context.episode
        self.preferences = preferences
        self.isMuted = preferences.startMuted
    }

    var currentSource: PlaybackSource? {
        sources.indices.contains(sourceIndex) ? sources[sourceIndex] : nil
    }

    var controlsMode: PlayerControlsMode { preferences.controlsMode }

    /// True when AniOS draws the transport instead of leaving the embed's bar as
    /// the only control surface.
    var showsNativeControls: Bool { preferences.controlsMode == .native }

    var embedURL: URL? {
        guard let source = currentSource else { return nil }
        return EmbedURLBuilder.url(anilistId: series.title.anilistId,
                                   episode: episode.number,
                                   source: source,
                                   host: preferences.host,
                                   autoplay: preferences.autoplay,
                                   autoNext: preferences.autoplayNext,
                                   autoSkip: preferences.autoSkip,
                                   theater: preferences.theater,
                                   includeAdult: preferences.includeAdult,
                                   startAt: preferences.startAt,
                                   showEpisodeBrowser: preferences.showEpisodeBrowser && preferences.controlsMode == .embedded,
                                   subtitles: preferences.subtitles,
                                   accentHex: preferences.accentHex,
                                   muted: preferences.startMuted)
    }

    var html: String? {
        embedURL.map(EmbedShell.html)
    }

    var embedOrigin: URL {
        DomainConfiguration.origin(preferences.host)
    }

    var allowedFrameHosts: Set<String> {
        DomainConfiguration.allowedFrameHosts(selectedHost: preferences.host)
    }

    var availableEpisodes: [AnimeEpisode] {
        series.episodes.filter { !PlaybackPlan.isUnavailable($0) }
    }

    var hasNextEpisode: Bool {
        if let embedHasNext { return embedHasNext }
        return localHasNextEpisode
    }

    var hasPreviousEpisode: Bool {
        if let embedHasPrevious { return embedHasPrevious }
        return localHasPreviousEpisode
    }

    private var localHasNextEpisode: Bool {
        guard let index = availableEpisodes.firstIndex(where: { $0.number == episode.number }) else { return false }
        return index + 1 < availableEpisodes.count
    }

    private var localHasPreviousEpisode: Bool {
        guard let index = availableEpisodes.firstIndex(where: { $0.number == episode.number }) else { return false }
        return index > 0
    }

    var progressFraction: Double {
        guard duration > 0 else { return 0 }
        return min(max(position / duration, 0), 1)
    }

    // MARK: - Lifecycle

    func apply(_ preferences: PlaybackPreferences) {
        self.preferences = preferences
    }

    func start() {
        sources = PlaybackPlan.sources(for: episode,
                                       preferred: preferences.preferredAudio,
                                       preferHardsub: preferences.preferHardsub,
                                       fallbackEnabled: preferences.automaticFallback)
        guard !sources.isEmpty else {
            phase = .failed(.noPlayableSource)
            return
        }
        exhausted.removeAll()
        sourceIndex = 0
        didFallBack = false
        embedHasNext = nil
        embedHasPrevious = nil
        qualityHeight = nil
        subtitleLabel = nil
        qualities = []
        subtitleTracks = []
        position = 0
        duration = 0
        isMuted = preferences.startMuted
        resetDocumentedState()
        loadCurrentSource()
    }

    func retry() {
        exhausted = exhausted.filter { $0 != currentSource?.id }
        resetDocumentedState()
        loadCurrentSource()
    }

    func switchTo(_ source: PlaybackSource) {
        guard let index = sources.firstIndex(of: source) else { return }
        sourceIndex = index
        resetDocumentedState()
        loadCurrentSource()
    }

    func loadEpisode(number: Int) {
        guard let next = series.episodes.first(where: { $0.number == number }),
              !PlaybackPlan.isUnavailable(next) else { return }
        episode = next
        preferences.startAt = nil
        start()
    }

    func playNextEpisode() {
        guard let next = neighbouringEpisode(offset: 1) else { return }
        advance(to: next)
    }

    func playPreviousEpisode() {
        guard let previous = neighbouringEpisode(offset: -1) else { return }
        advance(to: previous)
    }

    private func neighbouringEpisode(offset: Int) -> AnimeEpisode? {
        let list = availableEpisodes
        guard let index = list.firstIndex(where: { $0.number == episode.number }),
              list.indices.contains(index + offset) else { return nil }
        return list[index + offset]
    }

    /// The documentary `loadEpisode` command changes episodes inside the same
    /// player, so the web view is not rebuilt and playback keeps its session.
    /// The viewer can turn this off if a particular title misbehaves.
    private func advance(to next: AnimeEpisode) {
        if preferences.inPlaceEpisodeChange, phase == .playing {
            let previous = episode.number
            episode = next
            preferences.startAt = nil
            position = 0
            duration = 0
            isPaused = false
            embedHasNext = nil
            embedHasPrevious = nil
            // The player keeps its own mute and quality state across episodes.
            didAutoUnmute = true
            didApplyQuality = true
            didApplyRate = true
            send("loadEpisode", arguments: ["episode": next.number])
            log("episode \(previous) → \(next.number) via loadEpisode")
            return
        }
        loadEpisode(number: next.number)
    }

    func send(_ command: String, arguments: [String: Any] = [:]) {
        commandSink?.send(command, arguments: arguments)
        log("→ \(command) \(arguments)")
    }

    func seek(to time: Double) {
        let clamped = max(0, min(time, duration > 0 ? duration : time))
        position = clamped
        send("seek", arguments: ["time": clamped])
    }

    func seekBy(_ delta: Double) {
        seek(to: position + delta)
    }

    /// The embed starts muted when the system blocks audible autoplay. AniOS
    /// Controls mode turns off touch inside the frame, so the app must offer a
    /// way back to sound; this uses the documented `setMuted` command.
    func toggleMute() {
        let muted = !isMuted
        isMuted = muted
        send("setMuted", arguments: ["muted": muted])
        onMutePreference?(muted)
    }

    func setQuality(_ height: Int) {
        didApplyQuality = true
        if height <= 0 { return }
        send("setQuality", arguments: ["height": height])
    }

    func setPlaybackRate(_ rate: Double) {
        let clamped = min(max(rate, 0.25), 4)
        playbackRate = clamped
        didApplyRate = true
        send("setPlaybackRate", arguments: ["rate": clamped])
    }

    func setSubtitle(_ label: String?) {
        if let label {
            send("setSubtitles", arguments: ["enabled": true, "label": label])
        } else {
            send("setSubtitles", arguments: ["enabled": false])
        }
    }

    func toggleTheater() {
        isTheater.toggle()
        didApplyTheater = true
        send("setTheater", arguments: ["on": isTheater])
    }

    // MARK: - Events

    func handle(_ event: PlayerEvent) {
        switch event.kind {
        case .shellFrameLoaded, .loaded:
            statusMessage = nil
        case .ready:
            readyWatchdog?.cancel()
            phase = .playing
            statusMessage = nil
            isPaused = false
            isBuffering = false
            awaitingPress = false
        case .playing:
            readyWatchdog?.cancel()
            phase = .playing
            isPaused = false
            isBuffering = false
            statusMessage = nil
        case .waiting:
            isBuffering = true
        case let .paused(paused):
            isPaused = paused
            isBuffering = false
        case let .timeUpdate(position, duration, paused):
            self.position = position
            self.duration = duration
            self.isPaused = paused
            reportProgressIfNeeded(force: false)
        case .ended:
            reportProgressIfNeeded(force: true)
            phase = .ended
            isBuffering = false
            log("ended ep \(episode.number)")
        case .sourceChanged:
            statusMessage = nil
        case .episodeChanged:
            statusMessage = nil
            position = 0
        case .qualityChanged, .subtitleChanged, .theaterChanged:
            break
        case .autoplayBlocked:
            awaitingPress = true
            isPaused = true
            statusMessage = "Press play to start with sound"
            log("autoplay blocked by the browser", level: "warning")
        case let .error(code, message):
            fail(.embed(code: code, message: message))
        case .unknown:
            break
        }

        guard let state = event.state else {
            applyDocumentedPreferences()
            return
        }
        position = state.currentTime
        if state.duration > 0 { duration = state.duration }
        isPaused = state.paused
        if let height = state.qualityHeight { qualityHeight = height }
        if !state.qualities.isEmpty { qualities = state.qualities }
        if !state.subtitleTracks.isEmpty { subtitleTracks = state.subtitleTracks }
        if let rate = state.playbackRate, rate > 0 { playbackRate = rate }
        subtitleLabel = state.subtitleLabel
        if let next = state.hasNext { embedHasNext = next }
        if let previous = state.hasPrevious { embedHasPrevious = previous }
        if let muted = state.muted { isMuted = muted }
        if let theater = state.theater { isTheater = theater }
        if let awaiting = state.awaitingPress { awaitingPress = awaiting }
        if let buffering = state.buffering { isBuffering = buffering }
        reportProgressIfNeeded(force: false)
        applyDocumentedPreferences()
    }

    /// Applies the viewer's quality, speed and sound preferences through
    /// documented commands once the player has told us what it supports.
    private func applyDocumentedPreferences() {
        if preferences.autoUnmute, !preferences.startMuted, isMuted, !didAutoUnmute {
            didAutoUnmute = true
            send("setMuted", arguments: ["muted": false])
            log("automatic unmute after a muted start")
        }

        if !didApplyQuality, preferences.quality != 0 {
            let wanted = preferences.quality
            let target: Int?
            if qualities.contains(wanted) {
                target = wanted
            } else if preferences.qualityFallback {
                // The player's own reported ladder is the only source of truth;
                // choose the nearest rung it actually offers.
                target = qualities.min { abs($0 - wanted) < abs($1 - wanted) }
            } else {
                target = nil
            }
            if let target {
                didApplyQuality = true
                if target != wanted {
                    log("quality \(wanted)p unavailable, using \(target)p")
                }
                send("setQuality", arguments: ["height": target])
            }
        }

        if !didApplyRate, abs(preferences.playbackRate - 1) > 0.001,
           abs(playbackRate - preferences.playbackRate) > 0.01 {
            didApplyRate = true
            send("setPlaybackRate", arguments: ["rate": preferences.playbackRate])
        }

        if !didApplyTheater, preferences.theater, !isTheater {
            didApplyTheater = true
            send("setTheater", arguments: ["on": true])
        }
    }

    // MARK: - Internals

    private func resetDocumentedState() {
        didAutoUnmute = preferences.startMuted
        didApplyQuality = false
        didApplyRate = false
        didApplyTheater = false
        isBuffering = true
        awaitingPress = false
        statusMessage = nil
    }

    private func loadCurrentSource() {
        guard let source = currentSource else {
            phase = .failed(.noPlayableSource)
            return
        }
        phase = .preparing
        statusMessage = didFallBack ? "Trying \(source.displayName)…" : nil
        reloadToken += 1
        log("load ep \(episode.number) · \(source.displayName) · \(preferences.host)")
        startWatchdog()
    }

    private func startWatchdog() {
        readyWatchdog?.cancel()
        let timeout = max(10, preferences.readyTimeout)
        readyWatchdog = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(timeout) * 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            if self.phase == .preparing {
                self.fail(.timedOut)
            }
        }
    }

    /// Moves to the next rendition when fallback is allowed, otherwise reports.
    func fail(_ failure: PlaybackFailure) {
        readyWatchdog?.cancel()
        log("failure: \(failure.message)", level: "warning")
        guard let current = currentSource else {
            phase = .failed(failure)
            return
        }
        exhausted.insert(current.id)

        if preferences.automaticFallback {
            if let nextIndex = sources.indices.first(where: { index in
                index > sourceIndex && !exhausted.contains(sources[index].id)
            }) {
                sourceIndex = nextIndex
                didFallBack = true
                loadCurrentSource()
                return
            }
            // Try earlier renditions once if we started in the middle of the list.
            if let earlierIndex = sources.indices.first(where: { index in
                index < sourceIndex && !exhausted.contains(sources[index].id)
            }) {
                sourceIndex = earlierIndex
                didFallBack = true
                loadCurrentSource()
                return
            }
        }

        phase = .failed(failure)
    }

    /// Saves the current position once, for when the player is closed.
    func flushProgress() {
        reportProgressIfNeeded(force: true)
    }

    private func reportProgressIfNeeded(force: Bool) {
        guard position > 0, duration > 0 else { return }
        let now = Date()
        let interval = TimeInterval(max(5, preferences.progressInterval))
        guard force || now.timeIntervalSince(lastProgressReport) > interval else { return }
        lastProgressReport = now
        onProgress?(position, duration)
    }

    private func log(_ message: String, level: String = "info") {
        Task { await Diagnostics.shared.log("player", message, level: level) }
    }
}
