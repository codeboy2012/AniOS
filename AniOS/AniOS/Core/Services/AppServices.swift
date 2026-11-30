import Foundation

/// One catalog and one search history per app run, reshaped when the viewer
/// changes a domain or a network preference.
@MainActor
enum AppServices {
    /// The catalogue's state lives inside its own actor, so the handle does not
    /// need the main actor. Keeping it `nonisolated` lets view models expose it
    /// as a default argument that is evaluated from SwiftUI's nonisolated
    /// property initialisers.
    nonisolated static let catalog = AnimeCatalog()
    static let searchHistory = SearchHistoryStore(store: .applicationSupport())
    private static var didClearArtwork = false

    /// Applies the configuration that lives outside SwiftUI: the API host,
    /// retries, image cache limits and the diagnostics switches.
    static func apply(_ settings: SettingsStore) {
        let host = settings.activeHost
        let policy = settings.networkPolicy
        let network = settings.values.network
        let advanced = settings.values.advanced
        let privacy = settings.values.privacy
        let stale = Double(settings.values.home.staleMinutes) * 60

        Task {
            await catalog.reconfigure(host: host,
                                      policy: policy,
                                      cacheLifetime: stale)
            await PosterLoader.shared.configure(host: host,
                                                countLimit: network.imageCountLimit,
                                                memoryMB: network.memoryCacheMB,
                                                diskMB: network.diskCacheMB,
                                                cacheOnDisk: network.cacheArtworkOnDisk && !network.lowDataMode,
                                                timeout: network.artworkTimeout,
                                                retries: network.imageRetries,
                                                rewriteArtwork: settings.values.domains.rewriteArtwork)
            await Diagnostics.shared.configure(apiLogging: advanced.apiLogging,
                                               playerLogging: advanced.playerLogging,
                                               limit: advanced.diagnosticsRetention,
                                               redactTitles: privacy.redactTitlesInLogs)
        }

        searchHistory.configure(isEnabled: privacy.saveSearchHistory,
                                limit: settings.values.search.historyLimit)

        if network.clearImageCacheOnLaunch, !didClearArtwork {
            didClearArtwork = true
            Task { await PosterLoader.shared.clear() }
        }
    }
}
