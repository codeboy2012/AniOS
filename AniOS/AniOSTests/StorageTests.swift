import XCTest
@testable import AniOS

@MainActor
final class StorageTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AniOSTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func title(_ id: Int, name: String = "Frieren") -> AnimeTitle {
        AnimeTitle(anilistId: id, malId: nil, title: name, nativeTitle: nil, format: "TV",
                   status: nil, year: nil, season: nil, score: nil, rating: nil,
                   durationMinutes: nil, episodes: nil, genres: [], studios: [],
                   adult: false, synopsis: nil, poster: "https://ani.pm/p.jpg", banner: nil,
                   url: nil, embed: nil, views: nil)
    }

    private func episode(_ number: Int) -> AnimeEpisode {
        AnimeEpisode(number: number, title: nil, runtimeSeconds: 1440, aired: nil,
                     thumbnail: nil, available: .init(sub: true), embed: nil)
    }

    func testFavouriteTogglePersistsAcrossInstances() {
        let store = FileStore(directory: directory)
        let library = LibraryStore(store: store)

        XCTAssertFalse(library.isFavorite(154587))
        XCTAssertTrue(library.toggleFavorite(title(154587)))
        XCTAssertTrue(library.isFavorite(154587))

        let reloaded = LibraryStore(store: store)
        XCTAssertTrue(reloaded.isFavorite(154587))
        XCTAssertEqual(reloaded.favorites.first?.title, "Frieren")

        XCTAssertFalse(reloaded.toggleFavorite(title(154587)))
        XCTAssertFalse(LibraryStore(store: store).isFavorite(154587))
    }

    func testHistoryRecordsAndResumes() {
        let store = FileStore(directory: directory)
        let library = LibraryStore(store: store)

        library.record(title: title(1), episode: episode(2), position: 300, duration: 1440, language: .dub)

        XCTAssertEqual(library.history.count, 1)
        let resume = library.resumePosition(anilistId: 1, episode: 2)
        XCTAssertEqual(resume?.position, 300)
        XCTAssertEqual(library.history.first?.progress ?? 0, 300.0 / 1440.0, accuracy: 0.0001)

        let reloaded = LibraryStore(store: store)
        XCTAssertEqual(reloaded.resumePosition(anilistId: 1, episode: 2)?.position, 300)
    }

    func testHistoryReplacesSameEpisodeAndKeepsOneContinueEntryPerTitle() {
        let library = LibraryStore(store: FileStore(directory: directory))
        library.record(title: title(1), episode: episode(1), position: 10, duration: 1440, language: .sub)
        library.record(title: title(1), episode: episode(2), position: 20, duration: 1440, language: .sub)
        library.record(title: title(1), episode: episode(1), position: 40, duration: 1440, language: .sub)

        XCTAssertEqual(library.history.count, 2)
        XCTAssertEqual(library.continueWatching.count, 1)
        XCTAssertEqual(library.continueWatching.first?.episode, 1)
    }

    func testNearFinishedEpisodeIsNotResumedOrContinued() {
        let library = LibraryStore(store: FileStore(directory: directory))
        library.record(title: title(1), episode: episode(1), position: 1430, duration: 1440, language: .sub)
        XCTAssertNil(library.resumePosition(anilistId: 1, episode: 1))
        XCTAssertTrue(library.continueWatching.isEmpty)
    }

    func testClearingLibrary() {
        let library = LibraryStore(store: FileStore(directory: directory))
        library.toggleFavorite(title(1))
        library.record(title: title(1), episode: episode(1), position: 100, duration: 1440, language: .sub)
        library.clearHistory()
        library.clearFavorites()
        XCTAssertTrue(library.history.isEmpty)
        XCTAssertTrue(library.favorites.isEmpty)
    }

    func testSettingsDefaultsAndPersistence() {
        let suite = "AniOSTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)

        let settings = SettingsStore(defaults: defaults)
        XCTAssertEqual(settings.appearance, .system)
        XCTAssertEqual(settings.preferredAudio, .sub)
        XCTAssertTrue(settings.automaticFallback)
        XCTAssertFalse(settings.includeAdult)
        XCTAssertTrue(settings.autoplayNext)
        XCTAssertTrue(settings.saveWatchHistory)
        XCTAssertFalse(settings.preferHardsub)
        XCTAssertEqual(settings.playerControls, .embedded, "the embed owns the controls until the viewer chooses otherwise")

        settings.appearance = .dark
        settings.preferredAudio = .dub
        settings.automaticFallback = false
        settings.preferHardsub = true
        settings.includeAdult = true
        settings.playerControls = .native

        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.appearance, .dark)
        XCTAssertEqual(reloaded.preferredAudio, .dub)
        XCTAssertFalse(reloaded.automaticFallback)
        XCTAssertTrue(reloaded.preferHardsub)
        XCTAssertTrue(reloaded.includeAdult)
        XCTAssertEqual(reloaded.playerControls, .native)

        defaults.removePersistentDomain(forName: suite)
    }
}
