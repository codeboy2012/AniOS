import Foundation
import Observation

struct FavoriteTitle: Codable, Identifiable, Hashable, Sendable {
    let anilistId: Int
    let title: String
    let poster: String?
    let addedAt: Date

    var id: Int { anilistId }
    var posterURL: URL? { poster.flatMap(URL.init(string:)) }

    init(anilistId: Int, title: String, poster: String?, addedAt: Date = .now) {
        self.anilistId = anilistId
        self.title = title
        self.poster = poster
        self.addedAt = addedAt
    }
}

struct HistoryEntry: Codable, Identifiable, Hashable, Sendable {
    let anilistId: Int
    let title: String
    let poster: String?
    let episode: Int
    let episodeTitle: String?
    let language: AudioLanguage
    var position: Double
    var duration: Double
    var updatedAt: Date

    var id: String { "\(anilistId)-\(episode)" }
    var posterURL: URL? { poster.flatMap(URL.init(string:)) }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(max(position / duration, 0), 1)
    }
}

/// Favourites and viewing history, stored locally — no account is required
/// because ani.pm's public API has no user accounts to sign in to.
@MainActor
@Observable
final class LibraryStore {
    private enum Names {
        static let favorites = "favorites"
        static let history = "history"
    }

    private let store: FileStore
    private(set) var favorites: [FavoriteTitle] = []
    private(set) var history: [HistoryEntry] = []

    private var maxEntries = 300
    private var historyEnabled = true

    init(store: FileStore) {
        self.store = store
        favorites = store.load(Names.favorites, as: [FavoriteTitle].self) ?? []
        history = store.load(Names.history, as: [HistoryEntry].self) ?? []
    }

    /// Applies retention and privacy preferences. Pruning removes rows the
    /// viewer asked not to keep; it never rewrites favourites.
    func configure(settings: PrivacySettings, storage: StorageSettings) {
        maxEntries = max(1, storage.maxHistoryEntries)
        historyEnabled = settings.saveHistory

        var changed = false
        if !historyEnabled, !history.isEmpty {
            history = []
            changed = true
        }
        if storage.pruneFinished || storage.autoPruneOnLaunch {
            let kept = history.filter { $0.progress < 0.95 }
            if kept.count != history.count { history = kept; changed = true }
        }
        if settings.retainResumeDays > 0 {
            let cutoff = Calendar.current.date(byAdding: .day,
                                               value: -settings.retainResumeDays,
                                               to: .now) ?? .distantPast
            let kept = history.filter { $0.updatedAt >= cutoff }
            if kept.count != history.count { history = kept; changed = true }
        }
        if history.count > maxEntries {
            history = Array(history.prefix(maxEntries))
            changed = true
        }
        if changed { save() }
    }

    // MARK: Favourites

    func isFavorite(_ anilistId: Int) -> Bool {
        favorites.contains { $0.anilistId == anilistId }
    }

    @discardableResult
    func toggleFavorite(_ title: AnimeTitle) -> Bool {
        if isFavorite(title.anilistId) {
            favorites.removeAll { $0.anilistId == title.anilistId }
            save()
            return false
        }
        favorites.insert(FavoriteTitle(anilistId: title.anilistId,
                                       title: title.title,
                                       poster: title.poster), at: 0)
        save()
        return true
    }

    func removeFavorite(anilistId: Int) {
        favorites.removeAll { $0.anilistId == anilistId }
        save()
    }

    func clearFavorites() {
        favorites = []
        save()
    }

    // MARK: History

    /// Titles in "Continue watching" order: most recently played first.
    var continueWatching: [HistoryEntry] {
        var seen = Set<Int>()
        return history
            .sorted { $0.updatedAt > $1.updatedAt }
            .filter { seen.insert($0.anilistId).inserted }
            .filter { $0.progress < 0.95 || $0.position == 0 }
    }

    func record(title: AnimeTitle,
                episode: AnimeEpisode,
                position: Double,
                duration: Double,
                language: AudioLanguage) {
        guard historyEnabled, position.isFinite, duration.isFinite else { return }
        let entry = HistoryEntry(anilistId: title.anilistId,
                                 title: title.title,
                                 poster: title.poster,
                                 episode: episode.number,
                                 episodeTitle: episode.title,
                                 language: language,
                                 position: max(0, position),
                                 duration: max(0, duration),
                                 updatedAt: .now)
        history.removeAll { $0.anilistId == title.anilistId && $0.episode == episode.number }
        history.insert(entry, at: 0)
        if history.count > maxEntries { history = Array(history.prefix(maxEntries)) }
        save()
    }

    func resumePosition(anilistId: Int, episode: Int) -> (position: Double, duration: Double)? {
        guard let entry = history.first(where: { $0.anilistId == anilistId && $0.episode == episode }),
              entry.position > 30, entry.progress < 0.95 else { return nil }
        return (entry.position, entry.duration)
    }

    func removeHistory(id: String) {
        history.removeAll { $0.id == id }
        save()
    }

    func clearHistory() {
        history = []
        save()
    }

    func clearAll() {
        favorites = []
        history = []
        save()
    }

    /// A portable snapshot of everything this device stores. Used by the
    /// export action; it never leaves the device unless the viewer shares it.
    func exportJSON() -> String {
        struct Snapshot: Encodable {
            let favourites: [FavoriteTitle]
            let history: [HistoryEntry]
            let exportedAt: Date
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let snapshot = Snapshot(favourites: favorites, history: history, exportedAt: .now)
        guard let data = try? encoder.encode(snapshot),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    private func save() {
        store.save(favorites, as: Names.favorites)
        store.save(history, as: Names.history)
    }
}
