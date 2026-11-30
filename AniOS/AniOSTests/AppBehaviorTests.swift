import XCTest
@testable import AniOS

// MARK: - Domains

final class DomainConfigurationTests: XCTestCase {
    func testEveryServiceFollowsTheSelectedHost() {
        XCTAssertEqual(DomainConfiguration.apiBase(host: "ani.pm").absoluteString,
                       "https://ani.pm/api/partner/v1")
        XCTAssertEqual(DomainConfiguration.apiBase(host: "ani.vg").absoluteString,
                       "https://ani.vg/api/partner/v1")
        XCTAssertEqual(DomainConfiguration.origin("ani.nz").absoluteString, "https://ani.nz")
        XCTAssertEqual(DomainConfiguration.embedBase(host: "ani.nz").absoluteString,
                       "https://ani.nz/embed")
        XCTAssertEqual(DomainConfiguration.website(host: "ani.vg", path: "/developers").absoluteString,
                       "https://ani.vg/developers")
        XCTAssertEqual(DomainConfiguration.developersURL(host: "ani.nz").absoluteString,
                       "https://ani.nz/developers")
    }

    func testArtworkIsRepointedAtTheSelectedMirror() {
        let raw = "https://ani.pm/api/covers/123.jpg"
        XCTAssertEqual(DomainConfiguration.artwork(raw, host: "ani.vg")?.absoluteString,
                       "https://ani.vg/api/covers/123.jpg")
        // A non-API asset keeps its own host rather than being rewritten blindly.
        let external = "https://cdn.example.com/poster.jpg"
        XCTAssertEqual(DomainConfiguration.artwork(external, host: "ani.vg")?.absoluteString, external)
    }

    func testEmbedURLRejectsUnrelatedHosts() {
        XCTAssertNil(DomainConfiguration.embedURL("https://evil.example/embed/ani/1", host: "ani.pm"))
        XCTAssertEqual(DomainConfiguration.embedURL("https://ani.pm/embed/ani/1?episode=2",
                                                    host: "ani.vg")?.absoluteString,
                       "https://ani.vg/embed/ani/1?episode=2")
    }

    func testCustomHostValidationAcceptsOnlyBareDNSNames() {
        XCTAssertEqual(DomainConfiguration.validatedHost("  Mirror.Example.COM "), "mirror.example.com")
        XCTAssertNil(DomainConfiguration.validatedHost("http://ani.pm"))
        XCTAssertNil(DomainConfiguration.validatedHost("ani.pm/path"))
        XCTAssertNil(DomainConfiguration.validatedHost("ani.pm:8080"))
        XCTAssertNil(DomainConfiguration.validatedHost("user@ani.pm"))
        XCTAssertNil(DomainConfiguration.validatedHost("localhost"))
        XCTAssertNil(DomainConfiguration.validatedHost("-bad.example.com"))
    }

    func testCustomHostRequiresTheExplicitSwitch() {
        var settings = DomainSettings()
        settings.domain = .custom
        settings.customHost = "mirror.example.com"
        XCTAssertEqual(DomainConfiguration.host(for: settings), "ani.pm",
                       "an unapproved custom host must never be used")

        settings.allowCustomHost = true
        XCTAssertEqual(DomainConfiguration.host(for: settings), "mirror.example.com")
    }

    func testUnsupportedHostIsNotUsedAsAFallback() {
        XCTAssertFalse(DomainConfiguration.isSupported("evil.example"))
        XCTAssertTrue(DomainConfiguration.isSupported("ANI.VG"))
        XCTAssertEqual(DomainConfiguration.choice(for: "ani.nz"), .nz)
        XCTAssertEqual(DomainConfiguration.choice(for: "unknown.example"), .primary)
    }
}

// MARK: - Settings

@MainActor
final class SettingsModelTests: XCTestCase {
    private func suite() -> (UserDefaults, String) {
        let name = "AniOSTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return (defaults, name)
    }

    func testUnknownEnumValueFallsBackInsteadOfDiscardingSettings() throws {
        let decoded = try JSONDecoder().decode(AppAppearance.self, from: Data("\"neon\"".utf8))
        XCTAssertEqual(decoded, .system)

        let motion = try JSONDecoder().decode(MotionPreference.self, from: Data("\"warp\"".utf8))
        XCTAssertEqual(motion, .system)
    }

    func testSanitizeClampsOutOfRangeValues() {
        var settings = AppSettings()
        settings.appearance.posterCorner = 999
        settings.appearance.gridMaxWidth = 1
        settings.playback.seekStep = 1
        settings.playback.playbackRate = 99
        settings.network.retryCount = 50
        settings.accessibility.subtitleScale = 10
        settings.sanitize()

        XCTAssertEqual(settings.appearance.posterCorner, 28)
        XCTAssertEqual(settings.appearance.gridMaxWidth, 104)
        XCTAssertEqual(settings.playback.seekStep, 5)
        XCTAssertEqual(settings.playback.playbackRate, 4)
        XCTAssertEqual(settings.network.retryCount, 5)
        XCTAssertEqual(settings.accessibility.subtitleScale, 2)
    }

    func testLegacyKeysAreMigratedIntoTheBlobOnce() {
        let (defaults, name) = suite()
        defaults.set("dark", forKey: "ani.settings.appearance")
        defaults.set("dub", forKey: "ani.settings.preferredAudio")
        defaults.set(false, forKey: "ani.settings.includeAdult")
        defaults.set("native", forKey: "ani.settings.playerControls")

        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.values.appearance.mode, .dark)
        XCTAssertEqual(store.values.playback.audio, .dub)
        XCTAssertTrue(store.values.discover.hideAdult)
        XCTAssertEqual(store.values.playback.controlsMode, .native)

        // The second launch reads the blob, not the legacy keys.
        defaults.set("light", forKey: "ani.settings.appearance")
        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.values.appearance.mode, .dark)
        defaults.removePersistentDomain(forName: name)
    }

    func testOnePrivacySwitchControlsAdultTitlesEverywhere() {
        let (defaults, name) = suite()
        let store = SettingsStore(defaults: defaults)
        XCTAssertFalse(store.allowsAdultDiscovery, "18+ titles are hidden by default")
        XCTAssertFalse(store.allowsAdultSearch)

        store.values.privacy.hideAdultEverywhere = false
        XCTAssertTrue(store.allowsAdultDiscovery)
        XCTAssertTrue(store.allowsAdultSearch)

        store.values.privacy.hideAdultEverywhere = true
        XCTAssertFalse(store.allowsAdultDiscovery)
        XCTAssertFalse(store.allowsAdultSearch)
        defaults.removePersistentDomain(forName: name)
    }

    func testSchemaTwoDuplicatePreferencesMigrateToTheRemainingControls() throws {
        var old = AppSettings()
        old.schemaVersion = 2
        old.appearance.typeScale = .large
        old.appearance.animationSpeed = .reduced
        old.appearance.useGlass = false
        old.discover.hideAdult = true
        old.privacy.hideAdultEverywhere = false
        old.domains.verifyOnLaunch = true

        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(old))
        XCTAssertEqual(decoded.schemaVersion, AppSettings.currentSchemaVersion)
        XCTAssertEqual(decoded.accessibility.dynamicType, .large)
        XCTAssertEqual(decoded.accessibility.reduceMotion, .reduced)
        XCTAssertTrue(decoded.accessibility.reduceTransparency)
        XCTAssertTrue(decoded.privacy.hideAdultEverywhere)
        XCTAssertTrue(decoded.domains.autoFallback)
    }

    func testResetRestoresDefaultsAndPersists() {
        let (defaults, name) = suite()
        let store = SettingsStore(defaults: defaults)
        store.values.playback.controlsMode = .native
        store.values.appearance.accent = .iris
        store.resetAll()

        XCTAssertEqual(store.values.playback.controlsMode, .embedded)
        XCTAssertEqual(store.values.appearance.accent, .yuzu)
        XCTAssertEqual(SettingsStore(defaults: defaults).values.appearance.accent, .yuzu)
        defaults.removePersistentDomain(forName: name)
    }
}

// MARK: - Settings catalog

@MainActor
final class SettingsCatalogTests: XCTestCase {
    func testEverySettingIsPresentExactlyOnce() {
        let rows = SettingsCatalog.allRows
        XCTAssertEqual(rows.count, 108)
        XCTAssertEqual(Set(rows.map(\.id)).count, 108)
        XCTAssertEqual(rows.filter(\.isControl).count, 90)
        XCTAssertEqual(SettingsCatalog.categories.count, 9)

        for category in SettingsCatalog.categories {
            XCTAssertFalse(category.title.isEmpty, category.id)
            XCTAssertFalse(category.summary.isEmpty, category.id)
            XCTAssertFalse(category.symbol.isEmpty, category.id)
            XCTAssertFalse(category.sections.isEmpty, category.id)
            XCTAssertFalse(category.rows.isEmpty, category.id)
        }
    }

    func testEveryRowIsDescribed() {
        for row in SettingsCatalog.allRows {
            XCTAssertFalse(row.title.isEmpty, row.id)
            XCTAssertFalse(row.summary.isEmpty, row.id)
            XCTAssertFalse(row.details.isEmpty, row.id)
            XCTAssertNotEqual(row.title, row.summary, row.id)
            XCTAssertNotEqual(row.summary, row.details, row.id)
            XCTAssertTrue(row.searchText.contains(row.id.lowercased()), row.id)
        }
    }

    func testEveryRowHasControlMetadata() {
        for row in SettingsCatalog.allRows {
            switch row.kind {
            case .toggle, .choice, .number, .text:
                XCTAssertNotNil(row.content, row.id)
                XCTAssertNotNil(row.valueText, row.id)
            case .action:
                XCTAssertNotNil(row.action, row.id)
            case .navigation:
                XCTAssertNotNil(row.destination, row.id)
            case .link:
                XCTAssertNotNil(row.linkPath, row.id)
            case .information:
                XCTAssertNotNil(row.valueText, row.id)
            }
        }
    }

    func testSearchFindsPlainAndTechnicalTerms() {
        func ids(_ query: String) -> Set<String> {
            Set(SettingsCatalog.search(query).flatMap { $0.rows.map(\.id) })
        }

        XCTAssertTrue(ids("motion").contains("a11y.motion"))
        XCTAssertTrue(ids("reduce motion").contains("a11y.motion"))
        XCTAssertTrue(ids("artwork cache").contains("network.clearImage"))
        XCTAssertTrue(ids("skip").contains("playback.seekStep"))
        XCTAssertTrue(ids("subtitles").contains("playback.subtitles"))
        XCTAssertTrue(ids("host").contains("domains.manage"))
        XCTAssertTrue(ids("no-such-setting-xyz").isEmpty)
    }

    func testInternalAndDuplicateControlsAreNotExposed() {
        let removed = [
            "account.label", "appearance.typeScale", "appearance.animationSpeed",
            "appearance.useGlass", "search.debounceMilliseconds", "search.hideAdult",
            "discover.hideAdult", "domains.customHost", "network.retryCount",
            "storage.breakdown", "advanced.retention"
        ]
        for id in removed {
            XCTAssertNil(SettingsCatalog.row(id: id), id)
        }
    }

    func testSearchResultsKeepCategoryContext() {
        let results = SettingsCatalog.search("cache")
        XCTAssertFalse(results.isEmpty)
        for result in results {
            XCTAssertFalse(result.category.title.isEmpty)
            XCTAssertFalse(result.sectionTitles.isEmpty)
            XCTAssertFalse(result.rows.isEmpty)
        }
    }
}

// MARK: - Player audio

@MainActor
final class PlayerAudioTests: XCTestCase {
    @MainActor
    private final class RecordingSink: PlayerCommandSink {
        var commands: [(String, [String: Any])] = []
        func send(_ command: String, arguments: [String: Any]) {
            commands.append((command, arguments))
        }
    }

    private func model(startMuted: Bool, autoUnmute: Bool) -> (PlayerViewModel, RecordingSink) {
        let title = AnimeTitle(anilistId: 1, malId: nil, title: "Frieren", nativeTitle: nil,
                               format: "TV", status: nil, year: nil, season: nil, score: nil,
                               rating: nil, durationMinutes: nil, episodes: nil, genres: [],
                               studios: [], adult: false, synopsis: nil, poster: nil, banner: nil,
                               url: nil, embed: nil, views: nil)
        let episode = AnimeEpisode(number: 1, title: nil, runtimeSeconds: 1440, aired: nil,
                                   thumbnail: nil, available: .init(sub: true), embed: nil)
        let series = AnimeSeries(title: title, episodes: [episode])
        let preferences = PlaybackPreferences(startMuted: startMuted, autoUnmute: autoUnmute)
        let model = PlayerViewModel(context: PlayerContext(series: series, episode: episode),
                                    preferences: preferences)
        let sink = RecordingSink()
        model.commandSink = sink
        model.start()
        return (model, sink)
    }

    func testViewerMuteChangeIsSentThroughTheDocumentedCommand() {
        let (model, sink) = model(startMuted: false, autoUnmute: true)
        var remembered: Bool?
        model.onMutePreference = { remembered = $0 }

        model.toggleMute()
        XCTAssertTrue(model.isMuted)
        XCTAssertEqual(sink.commands.last?.0, "setMuted")
        XCTAssertEqual(sink.commands.last?.1["muted"] as? Bool, true)
        XCTAssertEqual(remembered, true)
    }

    func testBrowserMutedStartRecoversOnceWhenTheViewerDidNotAskToMute() {
        let (model, sink) = model(startMuted: false, autoUnmute: true)
        model.handle(PlayerEvent(kind: .ready, state: PlayerState(muted: true)))

        let unmutes = sink.commands.filter { $0.0 == "setMuted" }
        XCTAssertEqual(unmutes.count, 1)
        XCTAssertEqual(unmutes.first?.1["muted"] as? Bool, false)
    }

    func testAnExplicitMutePreferenceIsRespected() {
        let (model, sink) = model(startMuted: true, autoUnmute: true)
        model.handle(PlayerEvent(kind: .ready, state: PlayerState(muted: true)))
        XCTAssertTrue(sink.commands.filter { $0.0 == "setMuted" }.isEmpty,
                      "a viewer who asked to start muted must stay muted")
    }

    func testAutomaticUnmuteCanBeTurnedOff() {
        let (model, sink) = model(startMuted: false, autoUnmute: false)
        model.handle(PlayerEvent(kind: .ready, state: PlayerState(muted: true)))
        XCTAssertTrue(sink.commands.filter { $0.0 == "setMuted" }.isEmpty)
    }
}

// MARK: - Catalogue coalescing

final class CatalogCoalescingTests: XCTestCase {
    private actor CountingClient: HTTPFetching {
        private var requests = 0

        func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            requests += 1
            let path = request.url?.path ?? ""
            let body = path.hasSuffix("/recent")
                ? #"{"data":[],"page":1,"limit":20,"total":0,"hasMore":false}"#
                : #"{"data":[]}"#
            let response = HTTPURLResponse(url: request.url!,
                                           statusCode: 200,
                                           httpVersion: nil,
                                           headerFields: ["Content-Type": "application/json"])!
            return (Data(body.utf8), response)
        }

        func count() -> Int { requests }
    }

    func testConcurrentHomeRequestsShareOneFlightAndOneCacheEntry() async throws {
        let client = CountingClient()
        let catalog = AnimeCatalog(client: client, host: "ani.pm", policy: .default)

        async let first = catalog.homeFeeds(includeAdult: false)
        async let second = catalog.homeFeeds(includeAdult: false)
        _ = try await (first, second)

        let afterConcurrent = await client.count()
        XCTAssertEqual(afterConcurrent, 4, "four feeds, one request each, shared by both callers")

        _ = try await catalog.homeFeeds(includeAdult: false)
        let afterCached = await client.count()
        XCTAssertEqual(afterCached, 4, "the cached feed must not hit the network again")
    }

    func testDomainReconfigurationDropsTheCache() async throws {
        let client = CountingClient()
        let catalog = AnimeCatalog(client: client, host: "ani.pm", policy: .default)
        _ = try await catalog.homeFeeds(includeAdult: false)

        await catalog.reconfigure(host: "ani.vg", policy: .default, cacheLifetime: 120)
        _ = try await catalog.homeFeeds(includeAdult: false)

        let calls = await client.count()
        XCTAssertEqual(calls, 8)
        let host = await catalog.activeHost
        XCTAssertEqual(host, "ani.vg")
    }
}
