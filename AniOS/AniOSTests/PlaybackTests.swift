import XCTest
@testable import AniOS

final class PlaybackPlanTests: XCTestCase {
    private func episode(sub: Bool, dub: Bool, subHard: Bool = false, dubHard: Bool = false) -> AnimeEpisode {
        AnimeEpisode(number: 1,
                     title: nil,
                     runtimeSeconds: 1440,
                     aired: nil,
                     thumbnail: nil,
                     available: .init(sub: sub, dub: dub, subHard: subHard, dubHard: dubHard),
                     embed: nil)
    }

    func testDubFirstThenSubWhenFallbackEnabled() {
        let sources = PlaybackPlan.sources(for: episode(sub: true, dub: true),
                                           preferred: .dub,
                                           preferHardsub: false,
                                           fallbackEnabled: true)
        XCTAssertEqual(sources, [PlaybackSource(language: .dub, hardsub: false),
                                 PlaybackSource(language: .sub, hardsub: false)])
    }

    func testFallbackDisabledKeepsOnlyPreferred() {
        let sources = PlaybackPlan.sources(for: episode(sub: true, dub: true),
                                           preferred: .dub,
                                           preferHardsub: false,
                                           fallbackEnabled: false)
        XCTAssertEqual(sources, [PlaybackSource(language: .dub, hardsub: false)])
    }

    func testMissingPreferredLanguageStartsWithAvailableOne() {
        let sources = PlaybackPlan.sources(for: episode(sub: true, dub: false),
                                           preferred: .dub,
                                           preferHardsub: false,
                                           fallbackEnabled: true)
        XCTAssertEqual(sources, [PlaybackSource(language: .sub, hardsub: false)])
    }

    func testHardsubPreferredOrder() {
        let sources = PlaybackPlan.sources(for: episode(sub: true, dub: false, subHard: true),
                                           preferred: .sub,
                                           preferHardsub: true,
                                           fallbackEnabled: true)
        XCTAssertEqual(sources, [PlaybackSource(language: .sub, hardsub: true),
                                 PlaybackSource(language: .sub, hardsub: false)])
    }

    func testNoAvailabilityReportsUnavailable() {
        let row = episode(sub: false, dub: false)
        XCTAssertTrue(PlaybackPlan.isUnavailable(row))
        XCTAssertTrue(PlaybackPlan.sources(for: row, preferred: .sub, preferHardsub: false, fallbackEnabled: true).isEmpty)
    }
}

final class EmbedURLTests: XCTestCase {
    func testEmbedPathAndParameters() throws {
        let url = try XCTUnwrap(EmbedURLBuilder.url(anilistId: 154587,
                                                     episode: 3,
                                                     source: PlaybackSource(language: .dub, hardsub: false),
                                                     autoplay: true,
                                                     autoNext: false,
                                                     includeAdult: false,
                                                     startAt: 120))
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.host, "ani.pm")
        XCTAssertEqual(components.path, "/embed/ani/154587/3/dub")
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value) })
        XCTAssertEqual(items["autoplay"], "1")
        XCTAssertEqual(items["autonext"], "0")
        XCTAssertEqual(items["adult"], "0")
        XCTAssertEqual(items["start"], "120")
        XCTAssertNil(items["hardsub"])
    }

    func testHardsubParameterAndShortStartOmitted() throws {
        let url = try XCTUnwrap(EmbedURLBuilder.url(anilistId: 1,
                                                     episode: 1,
                                                     source: PlaybackSource(language: .sub, hardsub: true),
                                                     startAt: 5))
        let items = Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value) })
        XCTAssertEqual(items["hardsub"], "1")
        XCTAssertNil(items["start"])
    }

    func testInvalidIdentifiers() {
        XCTAssertNil(EmbedURLBuilder.url(anilistId: 0, episode: 1, source: PlaybackSource(language: .sub, hardsub: false)))
        XCTAssertNil(EmbedURLBuilder.url(anilistId: 1, episode: 0, source: PlaybackSource(language: .sub, hardsub: false)))
    }

    func testOnlyAniHostsAreAccepted() {
        XCTAssertNotNil(EmbedURLBuilder.validated("https://ani.pm/embed/ani/1/1/sub"))
        XCTAssertNotNil(EmbedURLBuilder.validated("https://ani.nz/embed/ani/1/1/sub"))
        XCTAssertNil(EmbedURLBuilder.validated("https://evil.example/embed/ani/1/1/sub"))
        XCTAssertNil(EmbedURLBuilder.validated("http://ani.pm/embed/ani/1/1/sub"))
        XCTAssertNil(EmbedURLBuilder.validated(nil))
    }

    func testShellFramesTheEmbed() {
        let url = EmbedURLBuilder.url(anilistId: 154587, episode: 1, source: PlaybackSource(language: .sub, hardsub: false))!
        let html = EmbedShell.html(embedURL: url)
        XCTAssertTrue(html.contains("https://ani.pm/embed/ani/154587/1/sub"))
        XCTAssertTrue(html.contains("allowfullscreen"))
        XCTAssertTrue(html.contains("webkit.messageHandlers.aniPlayer"))
        XCTAssertTrue(html.contains("anipm.player"))
    }

    func testEpisodeBrowserParameterFollowsControlsMode() throws {
        func episodes(_ show: Bool) throws -> String? {
            let url = try XCTUnwrap(EmbedURLBuilder.url(anilistId: 154587,
                                                        episode: 2,
                                                        source: PlaybackSource(language: .sub, hardsub: false),
                                                        showEpisodeBrowser: show))
            let items = Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value) })
            return items["episodes"] ?? nil
        }
        XCTAssertEqual(try episodes(true), "1")
        XCTAssertEqual(try episodes(false), "0")
    }

    func testShellHandshakeQueuesCommandsAndChecksOrigin() {
        let url = EmbedURLBuilder.url(anilistId: 1, episode: 1, source: PlaybackSource(language: .sub, hardsub: false))!
        let html = EmbedShell.html(embedURL: url)
        XCTAssertTrue(html.contains("send('hello'"), "the shell must send the documented hello handshake")
        XCTAssertTrue(html.contains("queue.push"), "commands issued before load must be queued")
        XCTAssertTrue(html.contains("event.origin !== ORIGIN"), "relayed messages must be origin-checked")
    }
}

@MainActor
final class PlayerViewModelTests: XCTestCase {
    private func makeSeries(sub: Bool = true, dub: Bool = true) -> AnimeSeries {
        let title = AnimeTitle(anilistId: 154587, malId: 52991, title: "Frieren", nativeTitle: nil,
                               format: "TV", status: nil, year: 2023, season: nil, score: nil,
                               rating: nil, durationMinutes: nil, episodes: nil, genres: [],
                               studios: [], adult: false, synopsis: nil, poster: nil, banner: nil,
                               url: nil, embed: nil, views: nil)
        let episodes = (1...3).map { number in
            AnimeEpisode(number: number, title: nil, runtimeSeconds: 1440, aired: nil,
                         thumbnail: nil,
                         available: .init(sub: sub, dub: dub && number != 3),
                         embed: nil)
        }
        return AnimeSeries(title: title, episodes: episodes)
    }

    func testStartBuildsFallbackListAndLoadsFirstSource() {
        let series = makeSeries()
        let model = PlayerViewModel(context: PlayerContext(series: series, episode: series.episodes[0]),
                                    preferences: PlaybackPreferences(preferredAudio: .dub,
                                                                     automaticFallback: true,
                                                                     includeAdult: false))
        model.start()
        XCTAssertEqual(model.sources, [PlaybackSource(language: .dub, hardsub: false),
                                       PlaybackSource(language: .sub, hardsub: false)])
        XCTAssertEqual(model.currentSource?.language, .dub)
        XCTAssertEqual(model.phase, .preparing)
        XCTAssertEqual(model.reloadToken, 1)
    }

    func testFailureFallsBackToNextSource() {
        let series = makeSeries()
        let model = PlayerViewModel(context: PlayerContext(series: series, episode: series.episodes[0]),
                                    preferences: PlaybackPreferences(preferredAudio: .dub,
                                                                     automaticFallback: true))
        model.start()
        model.handle(PlayerEvent(kind: .error(code: "media-unavailable", message: "Stream failed")))
        XCTAssertEqual(model.currentSource?.language, .sub)
        XCTAssertEqual(model.phase, .preparing)
        XCTAssertTrue(model.didFallBack)
    }

    func testExhaustedSourcesReportFailure() {
        let series = makeSeries()
        let model = PlayerViewModel(context: PlayerContext(series: series, episode: series.episodes[0]),
                                    preferences: PlaybackPreferences(preferredAudio: .dub,
                                                                     automaticFallback: true))
        model.start()
        model.handle(PlayerEvent(kind: .error(code: "media-unavailable", message: "Stream failed")))
        model.handle(PlayerEvent(kind: .error(code: "media-unavailable", message: "Still failing")))
        guard case .failed(let failure) = model.phase else {
            return XCTFail("Expected a failure after every source was tried")
        }
        XCTAssertEqual(failure.message, "Still failing")
    }

    func testFallbackDisabledFailsImmediately() {
        let series = makeSeries()
        let model = PlayerViewModel(context: PlayerContext(series: series, episode: series.episodes[0]),
                                    preferences: PlaybackPreferences(preferredAudio: .dub,
                                                                     automaticFallback: false))
        model.start()
        XCTAssertEqual(model.sources.count, 1)
        model.handle(PlayerEvent(kind: .error(code: "source-absent", message: "No dub")))
        guard case .failed = model.phase else { return XCTFail("Expected immediate failure") }
    }

    func testReadyMarksPlayingAndTracksProgress() {
        let series = makeSeries()
        let model = PlayerViewModel(context: PlayerContext(series: series, episode: series.episodes[0]))
        var saved: (Double, Double)?
        model.onProgress = { saved = ($0, $1) }
        model.start()
        model.handle(PlayerEvent(kind: .ready))
        model.handle(PlayerEvent(kind: .timeUpdate(position: 90, duration: 1440, paused: false)))
        XCTAssertEqual(model.phase, .playing)
        XCTAssertFalse(model.isPaused)
        XCTAssertEqual(model.position, 90, accuracy: 0.001)
        model.flushProgress()
        XCTAssertEqual(saved?.0, 90)
        XCTAssertEqual(saved?.1, 1440)
    }

    func testEpisodeNavigationSkipsUnplayable() {
        let series = makeSeries(sub: true, dub: true)
        let model = PlayerViewModel(context: PlayerContext(series: series, episode: series.episodes[1]))
        XCTAssertTrue(model.hasNextEpisode)
        model.playNextEpisode()
        XCTAssertEqual(model.episode.number, 3)
        XCTAssertFalse(model.hasNextEpisode)
        model.playPreviousEpisode()
        XCTAssertEqual(model.episode.number, 2)
    }

    func testUnavailableEpisodeFailsWithNoSource() {
        let series = AnimeSeries(title: makeSeries().title,
                                 episodes: [AnimeEpisode(number: 1, title: nil, runtimeSeconds: nil,
                                                         aired: nil, thumbnail: nil,
                                                         available: .init(), embed: nil)])
        let model = PlayerViewModel(context: PlayerContext(series: series, episode: series.episodes[0]))
        model.start()
        XCTAssertEqual(model.phase, .failed(.noPlayableSource))
        XCTAssertNil(model.html)
    }

    func testNativeControlsModeRequestsEmbedWithoutItsEpisodeBrowser() {
        let series = makeSeries()
        let preferences = PlaybackPreferences(preferredAudio: .sub, controlsMode: .native)
        let model = PlayerViewModel(context: PlayerContext(series: series, episode: series.episodes[0]),
                                    preferences: preferences)
        model.start()
        XCTAssertTrue(model.showsNativeControls)
        XCTAssertEqual(model.controlsMode, .native)
        XCTAssertTrue(model.html?.contains("episodes=0") ?? false)
    }

    func testEmbeddedControlsModeLeavesThePlayerSelfContained() {
        let series = makeSeries()
        let model = PlayerViewModel(context: PlayerContext(series: series, episode: series.episodes[0]))
        model.start()
        XCTAssertFalse(model.showsNativeControls)
        XCTAssertEqual(model.controlsMode, .embedded)
        XCTAssertTrue(model.html?.contains("episodes=1") ?? false)
    }

    func testPlayerStateSyncsClockQualityTracksAndNeighbours() {
        let series = makeSeries()
        let model = PlayerViewModel(context: PlayerContext(series: series, episode: series.episodes[0]))
        model.start()
        model.handle(PlayerEvent(kind: .paused(paused: true),
                                 state: PlayerState(currentTime: 75,
                                                    duration: 1440,
                                                    paused: true,
                                                    qualityHeight: 1080,
                                                    subtitleLabel: "English",
                                                    hasNext: true,
                                                    hasPrevious: false)))
        XCTAssertEqual(model.position, 75, accuracy: 0.001)
        XCTAssertEqual(model.duration, 1440, accuracy: 0.001)
        XCTAssertTrue(model.isPaused)
        XCTAssertEqual(model.qualityHeight, 1080)
        XCTAssertEqual(model.subtitleLabel, "English")
        XCTAssertTrue(model.hasNextEpisode)
        XCTAssertFalse(model.hasPreviousEpisode)
    }

    func testMuteFollowsPlayerStateAndSendsDocumentedCommand() {
        let series = makeSeries()
        let model = PlayerViewModel(context: PlayerContext(series: series, episode: series.episodes[0]))
        let sink = RecordingCommandSink()
        model.commandSink = sink
        model.start()

        model.handle(PlayerEvent(kind: .ready,
                                 state: PlayerState(currentTime: 0, duration: 1440, paused: false, muted: true)))
        XCTAssertTrue(model.isMuted, "the player's muted state must be mirrored")

        model.toggleMute()
        XCTAssertFalse(model.isMuted)
        XCTAssertEqual(sink.commands.last?.command, "setMuted")
        XCTAssertEqual(sink.commands.last?.arguments["muted"] as? Bool, false)
    }

    func testReadyPayloadOfTheDocumentedShapeParsesState() throws {
        let json = #"{"ns":"anipm.player","v":1,"event":"ready","data":{"currentTime":12.5,"duration":1560,"paused":false,"quality":{"height":1080,"auto":true},"subtitles":{"enabled":true,"label":"English"},"hasNext":true,"hasPrevious":false}}"#
        let event = try XCTUnwrap(PlayerEvent.parse(json: json))
        XCTAssertEqual(event.kind, .ready)
        XCTAssertEqual(event.state?.currentTime, 12.5)
        XCTAssertEqual(event.state?.qualityHeight, 1080)
        XCTAssertEqual(event.state?.subtitleLabel, "English")
        XCTAssertEqual(event.state?.hasNext, true)
    }
}

@MainActor
private final class RecordingCommandSink: PlayerCommandSink {
    var commands: [(command: String, arguments: [String: Any])] = []

    func send(_ command: String, arguments: [String: Any]) {
        commands.append((command, arguments))
    }
}
