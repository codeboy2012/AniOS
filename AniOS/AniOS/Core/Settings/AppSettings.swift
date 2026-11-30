import Foundation
import SwiftUI

// MARK: - Lenient choice decoding

/// A string-backed enum used in settings.
///
/// Decoding never throws for an unknown raw value: a settings file written by a
/// newer build (or a renamed case) falls back to a documented default instead of
/// discarding every other preference in the blob.
protocol SettingEnum: RawRepresentable, Codable, CaseIterable, Hashable, Sendable where RawValue == String {
    static var fallback: Self { get }
    var displayName: String { get }
}

extension SettingEnum {
    var displayName: String { rawValue.capitalized }

    init(from decoder: Decoder) throws {
        let container = try? decoder.singleValueContainer()
        let raw = (try? container?.decode(String.self)) ?? ""
        self = Self(rawValue: raw) ?? Self.fallback
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

// MARK: - Enumerations

enum AppAppearance: String, SettingEnum {
    case system, light, dark

    static let fallback: AppAppearance = .system

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AccentChoice: String, SettingEnum {
    case yuzu, glacier, ember, iris, mono

    static let fallback: AccentChoice = .yuzu

    var displayName: String {
        switch self {
        case .yuzu: return "Yuzu"
        case .glacier: return "Glacier"
        case .ember: return "Ember"
        case .iris: return "Iris"
        case .mono: return "Monochrome"
        }
    }

    /// Hex used for the accent. `nil` means the system tint.
    var hex: UInt32? {
        switch self {
        case .yuzu: return 0xC8FF4D
        case .glacier: return 0x7FD8FF
        case .ember: return 0xFF8A5B
        case .iris: return 0xA79BFF
        case .mono: return 0xE6E6E6
        }
    }
}

enum Density: String, SettingEnum {
    case compact, comfortable, spacious

    static let fallback: Density = .comfortable

    var displayName: String { rawValue.capitalized }

    var scale: CGFloat {
        switch self {
        case .compact: return 0.86
        case .comfortable: return 1
        case .spacious: return 1.16
        }
    }
}

enum CornerStyle: String, SettingEnum {
    case continuous, circular

    static let fallback: CornerStyle = .continuous

    var displayName: String {
        switch self {
        case .continuous: return "Continuous"
        case .circular: return "Circular"
        }
    }
}

enum PosterShape: String, SettingEnum {
    case poster, backdrop, square

    static let fallback: PosterShape = .poster

    var displayName: String {
        switch self {
        case .poster: return "Poster (2:3)"
        case .backdrop: return "Backdrop (16:9)"
        case .square: return "Square"
        }
    }

    var aspectRatio: CGFloat {
        switch self {
        case .poster: return 2.0 / 3.0
        case .backdrop: return 16.0 / 9.0
        case .square: return 1
        }
    }
}

enum BackgroundStyle: String, SettingEnum {
    case canvas, gradient, midnight

    static let fallback: BackgroundStyle = .canvas

    var displayName: String {
        switch self {
        case .canvas: return "Solid canvas"
        case .gradient: return "Ambient gradient"
        case .midnight: return "Midnight"
        }
    }
}

enum HeroStyle: String, SettingEnum {
    case banner, split, minimal

    static let fallback: HeroStyle = .banner

    var displayName: String {
        switch self {
        case .banner: return "Full banner"
        case .split: return "Poster beside copy"
        case .minimal: return "Compact"
        }
    }
}

enum HomeOrder: String, SettingEnum {
    case editorial, discovery, library

    static let fallback: HomeOrder = .editorial

    var displayName: String {
        switch self {
        case .editorial: return "Editorial (trending first)"
        case .discovery: return "Discovery (recent first)"
        case .library: return "Library first"
        }
    }
}

enum HeroSource: String, SettingEnum {
    case trending, popular, recent

    static let fallback: HeroSource = .trending

    var displayName: String {
        switch self {
        case .trending: return "Trending this week"
        case .popular: return "All-time popular"
        case .recent: return "Newest episode"
        }
    }
}

enum ResultLayout: String, SettingEnum {
    case grid, list

    static let fallback: ResultLayout = .grid

    var displayName: String {
        switch self {
        case .grid: return "Grid"
        case .list: return "List"
        }
    }
}

enum SortOrder: String, SettingEnum {
    case relevance, score, newest, title

    static let fallback: SortOrder = .relevance

    var displayName: String {
        switch self {
        case .relevance: return "Default"
        case .score: return "Score"
        case .newest: return "Newest"
        case .title: return "Title A–Z"
        }
    }
}

enum MotionPreference: String, SettingEnum {
    case system, full, reduced

    static let fallback: MotionPreference = .system

    var displayName: String {
        switch self {
        case .system: return "Follow system"
        case .full: return "Always animate"
        case .reduced: return "Always reduce"
        }
    }

    var reducesMotion: Bool {
        switch self {
        case .reduced: return true
        case .full: return false
        case .system: return false
        }
    }

    var overridesSystem: Bool { self != .system }
}

enum TypeScaleChoice: String, SettingEnum {
    case system, small, large, extraLarge

    static let fallback: TypeScaleChoice = .system

    var displayName: String {
        switch self {
        case .system: return "System"
        case .small: return "Smaller"
        case .large: return "Larger"
        case .extraLarge: return "Extra large"
        }
    }

    var scale: CGFloat {
        switch self {
        case .small: return 0.92
        case .large: return 1.1
        case .extraLarge: return 1.22
        case .system: return 1
        }
    }
}

enum PlayerAccent: String, SettingEnum {
    case yuzu, aniPM, custom

    static let fallback: PlayerAccent = .yuzu

    var displayName: String {
        switch self {
        case .yuzu: return "Ani yuzu"
        case .aniPM: return "Ani.pm default"
        case .custom: return "Custom"
        }
    }

    /// `color` embed parameter: lowercase hex without `#`.
    func hex(custom: String) -> String? {
        switch self {
        case .yuzu: return "c8ff4d"
        case .aniPM: return nil
        case .custom: return Self.sanitizedHex(custom)
        }
    }

    static func sanitizedHex(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .lowercased()
        guard trimmed.count == 6,
              trimmed.allSatisfy({ $0.isHexDigit }) else { return nil }
        return trimmed
    }
}

enum PlayerQuality: Int, Codable, CaseIterable, Sendable {
    case automatic = 0
    case p480 = 480
    case p720 = 720
    case p1080 = 1080

    var displayName: String {
        switch self {
        case .automatic: return "Auto"
        case .p480: return "480p"
        case .p720: return "720p"
        case .p1080: return "1080p"
        }
    }
}

enum SubtitlePreference: String, SettingEnum {
    case player, off, english

    static let fallback: SubtitlePreference = .player

    var displayName: String {
        switch self {
        case .player: return "Player default"
        case .off: return "Off"
        case .english: return "English"
        }
    }

    /// Value for the documented `subtitles` embed parameter.
    var embedValue: String? {
        switch self {
        case .player: return nil
        case .off: return "off"
        case .english: return "English"
        }
    }
}

enum LogLevel: String, SettingEnum {
    case minimal, standard, verbose

    static let fallback: LogLevel = .standard

    var displayName: String { rawValue.capitalized }
}

enum PlayerControlsMode: String, SettingEnum, Identifiable {
    /// The embed's own timeline, volume, subtitle, quality and episode controls.
    case embedded
    /// AniOS's transport, driving the embed through its documented message API.
    case native

    static let fallback: PlayerControlsMode = .embedded

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .embedded: return "Ani.pm Player Controls"
        case .native: return "AniOS Controls"
        }
    }

    var shortName: String {
        switch self {
        case .embedded: return "Ani.pm"
        case .native: return "AniOS"
        }
    }
}

enum PlayerNavigationPolicy: String, SettingEnum {
    case ask, allow

    static let fallback: PlayerNavigationPolicy = .ask

    var displayName: String {
        switch self {
        case .ask: return "Ask before leaving"
        case .allow: return "Open automatically"
        }
    }
}

enum PlayerCloseAction: String, SettingEnum {
    case dismiss, nextEpisode

    static let fallback: PlayerCloseAction = .dismiss

    var displayName: String {
        switch self {
        case .dismiss: return "Close the player"
        case .nextEpisode: return "Play the next episode"
        }
    }
}

// MARK: - Sections

struct AppearanceSettings: Codable, Equatable, Sendable {
    var mode: AppAppearance = .system
    var accent: AccentChoice = .yuzu
    var density: Density = .comfortable
    var typeScale: TypeScaleChoice = .system

    var cornerStyle: CornerStyle = .continuous
    var posterCorner: Double = 12
    var posterShape: PosterShape = .poster
    var posterBorder = true
    var posterShadow = true
    var gridMaxWidth: Double = 160

    var cardShowsTitle = true
    var cardShowsMetadata = true
    var cardShowsScore = true
    var scoreDecimals = 1

    var heroStyle: HeroStyle = .banner
    var heroShowsSynopsis = true
    var heroShowsScore = true
    var heroFullBleed = true

    var background: BackgroundStyle = .canvas
    var useGlass = true
    var materialIntensity: Double = 0.72

    var gutter: Double = 20
    var railSpacing: Double = 12
    var sectionSpacing: Double = 34
    var hairlineOpacity: Double = 0.55
    var showDividers = true
    var uppercaseSectionHeaders = false

    var animateCards = true
    var animationSpeed: MotionPreference = .system
    var showScrollIndicators = false

    var showWordmark = true
    var compactNavBar = false
    var showNavLabels = true

    mutating func sanitize() {
        posterCorner = posterCorner.clamped(0, 28)
        gridMaxWidth = gridMaxWidth.clamped(104, 240)
        scoreDecimals = scoreDecimals.clamped(0, 2)
        materialIntensity = materialIntensity.clamped(0.3, 1)
        gutter = gutter.clamped(12, 32)
        railSpacing = railSpacing.clamped(6, 24)
        sectionSpacing = sectionSpacing.clamped(18, 52)
        hairlineOpacity = hairlineOpacity.clamped(0.1, 1)
    }
}

struct HomeSettings: Codable, Equatable, Sendable {
    var showHero = true
    var showContinueWatching = true
    var showTrending = true
    var showPopular = true
    var showRecentlyUpdated = true
    var showAiring = true

    var order: HomeOrder = .editorial
    var heroSource: HeroSource = .trending

    var trendingCount = 20
    var popularCount = 20
    var recentCount = 10
    var airingCount = 7
    var continueCount = 12

    var useRails = true
    var showEmptySections = false
    var refreshOnAppear = true
    var staleMinutes = 15
    var showTimestamps = true
    var compactRows = false
    var airingDaysAhead = 7
    var showViews = false
    var showContinueProgress = true

    mutating func sanitize() {
        trendingCount = trendingCount.clamped(4, 40)
        popularCount = popularCount.clamped(4, 40)
        recentCount = recentCount.clamped(3, 30)
        airingCount = airingCount.clamped(3, 20)
        continueCount = continueCount.clamped(3, 30)
        staleMinutes = staleMinutes.clamped(0, 240)
        airingDaysAhead = airingDaysAhead.clamped(1, 7)
    }
}

struct DiscoverSettings: Codable, Equatable, Sendable {
    var defaultRange: TopRange = .week
    var defaultFormat: String = ""
    var defaultGenre = ""
    var excludedGenres = ""
    var hideAdult = true
    var minimumScore: Double = 0
    var sort: SortOrder = .relevance
    var limit = 60
    var gridColumns = 0
    var showScore = true
    var showViews = false
    var showFormatChips = true
    var rememberFilters = true
    var autoLoad = true
    var showResultCount = true
    var onlyPlayable = true
    var showGenreChips = true
    var showSortMenu = true

    mutating func sanitize() {
        minimumScore = minimumScore.clamped(0, 9.5)
        limit = limit.clamped(12, 100)
        gridColumns = gridColumns.clamped(0, 8)
    }

    var excludedGenreList: [String] {
        excludedGenres
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

struct SearchSettings: Codable, Equatable, Sendable {
    var minimumQueryLength = 2
    var debounceMilliseconds = 350
    var pageSize = 24
    var showHistory = true
    var historyLimit = 10
    var showSuggestions = true
    var suggestionSource: SuggestionSource = .both
    var resultLayout: ResultLayout = .grid
    var gridColumns = 0
    var sort: SortOrder = .relevance
    var hideAdult = true
    var keepQuery = true
    var showResultCount = true
    var filterFormat: String = ""
    var showPosterScores = true
    var submitOnReturn = true
    var showFilters = true
    var autocorrect = false

    enum SuggestionSource: String, SettingEnum {
        case history, favourites, both

        static let fallback: SuggestionSource = .both

        var displayName: String {
            switch self {
            case .history: return "Recent searches"
            case .favourites: return "Favourites"
            case .both: return "Both"
            }
        }
    }

    mutating func sanitize() {
        minimumQueryLength = minimumQueryLength.clamped(1, 5)
        debounceMilliseconds = debounceMilliseconds.clamped(0, 1200)
        pageSize = pageSize.clamped(8, 50)
        historyLimit = historyLimit.clamped(3, 30)
        gridColumns = gridColumns.clamped(0, 8)
    }
}

struct PlaybackSettings: Codable, Equatable, Sendable {
    var controlsMode: PlayerControlsMode = .embedded
    var audio: AudioLanguage = .sub
    var preferHardsub = false
    var automaticFallback = true
    var autoplayNext = true
    var autoSkipIntros = false

    var autoplayOnOpen = true
    var startMuted = false
    var rememberMute = true
    var autoUnmute = true

    var resumeEnabled = true
    var resumeThreshold = 30
    var progressInterval = 10
    var startOverOnRewatch = true

    var quality: PlayerQuality = .automatic
    var subtitles: SubtitlePreference = .player

    var playbackRate: Double = 1
    var theaterOnOpen = false
    var ambientGlow = false

    var accent: PlayerAccent = .yuzu
    var customAccentHex = "c8ff4d"
    var showEpisodeBrowser = true
    var inPlaceEpisodeChange = true
    var episodeAdvanceDelay: Double = 0

    var seekStep = 10
    var doubleTapSeek = true
    var showRemainingTime = false
    var keepScreenAwake = true
    var pauseOnBackground = true
    var closeAction: PlayerCloseAction = .dismiss

    var readyTimeout = 30
    var retryCount = 2
    var retryDelay: Double = 1.5
    var showDiagnostics = false

    var showQualityMenu = true
    var showSubtitleMenu = true
    var showSpeedMenu = true
    var showTheaterButton = true
    var showMuteButton = true
    var showSourceMenu = true
    var showPlaybackRateBadge = true
    var showBufferIndicator = true
    var dimControls = false

    var navigationPolicy: PlayerNavigationPolicy = .ask
    var showEpisodeTitle = true
    var confirmBeforeClosing = false
    var rememberTheater = false
    var rememberSpeed = false
    var qualityFallback = true

    mutating func sanitize() {
        resumeThreshold = resumeThreshold.clamped(5, 300)
        progressInterval = progressInterval.clamped(5, 120)
        playbackRate = playbackRate.clamped(0.25, 4)
        episodeAdvanceDelay = episodeAdvanceDelay.clamped(0, 15)
        seekStep = seekStep.clamped(5, 60)
        readyTimeout = readyTimeout.clamped(10, 120)
        retryCount = retryCount.clamped(0, 5)
        retryDelay = retryDelay.clamped(0.2, 8)
        customAccentHex = PlayerAccent.sanitizedHex(customAccentHex) ?? "c8ff4d"
    }
}

struct NetworkSettings: Codable, Equatable, Sendable {
    var requestTimeout: Double = 20
    var resourceTimeout: Double = 45
    var retryCount = 2
    var retryDelay: Double = 0.6
    var retryOnTimeout = true
    var deduplicateWindow = 2

    var imageCountLimit = 300
    var memoryCacheMB = 24
    var diskCacheMB = 128
    var cacheArtworkOnDisk = true

    var prefetch = true
    var prefetchAhead = 8
    var prefetchOnCellular = true
    var lowDataMode = false

    var backgroundRefresh = true
    var healthChecks = false
    var healthInterval = 60
    var connectionTimeout: Double = 8
    var showNetworkStatus = false
    var artworkTimeout: Double = 20
    var imageRetries = 1
    var clearImageCacheOnLaunch = false

    mutating func sanitize() {
        requestTimeout = requestTimeout.clamped(5, 120)
        resourceTimeout = resourceTimeout.clamped(15, 300)
        retryCount = retryCount.clamped(0, 5)
        retryDelay = retryDelay.clamped(0.1, 8)
        deduplicateWindow = deduplicateWindow.clamped(0, 30)
        imageCountLimit = imageCountLimit.clamped(50, 800)
        memoryCacheMB = memoryCacheMB.clamped(8, 256)
        diskCacheMB = diskCacheMB.clamped(0, 1024)
        prefetchAhead = prefetchAhead.clamped(2, 30)
        healthInterval = healthInterval.clamped(15, 600)
        connectionTimeout = connectionTimeout.clamped(3, 60)
        artworkTimeout = artworkTimeout.clamped(5, 60)
        imageRetries = imageRetries.clamped(0, 3)
    }
}

struct DomainSettings: Codable, Equatable, Sendable {
    var domain: AniDomainChoice = .primary
    var customHost = ""
    var autoFallback = false
    var rewriteArtwork = true
    var verifyOnLaunch = false
    var showActiveDomain = true
    var rememberLastGood = true
    var allowCustomHost = false

    mutating func sanitize() {
        customHost = customHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let scheme = customHost.range(of: "://") {
            customHost = String(customHost[scheme.upperBound...])
        }
        customHost = customHost.split(separator: "/").first.map(String.init) ?? customHost
        if !allowCustomHost { domain = domain == .custom ? .primary : domain }
    }
}

enum AniDomainChoice: String, SettingEnum, Identifiable {
    case primary, vg, nz, custom

    static let fallback: AniDomainChoice = .primary

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .primary: return "ani.pm"
        case .vg: return "ani.vg"
        case .nz: return "ani.nz"
        case .custom: return "Custom host"
        }
    }

    var host: String? {
        switch self {
        case .primary: return "ani.pm"
        case .vg: return "ani.vg"
        case .nz: return "ani.nz"
        case .custom: return nil
        }
    }
}

struct PrivacySettings: Codable, Equatable, Sendable {
    var saveHistory = true
    var saveSearchHistory = true
    var confirmDestructive = true
    var blurHistoryPosters = false
    var hideAdultEverywhere = true
    var diagnosticsLogging = false
    var retainResumeDays = 0
    var shareDiagnostics = false
    var redactTitlesInLogs = true
    var hideTitlesInHistory = false

    mutating func sanitize() {
        retainResumeDays = retainResumeDays.clamped(0, 365)
    }
}

struct AccessibilitySettings: Codable, Equatable, Sendable {
    var dynamicType: TypeScaleChoice = .system
    var boldText = false
    var increaseContrast = false
    var reduceMotion: MotionPreference = .system
    var reduceTransparency = false
    var differentiateWithoutColor = false
    var largerTapTargets = false
    var focusRing = true
    var voiceOverHints = true
    var keyboardShortcuts = true
    var announcePlayback = false
    var subtitleScale: Double = 1
    var subtitleBackgroundOpacity: Double = 0.6
    var minimumSecondaryContrast = false
    var largePlayerControls = false

    mutating func sanitize() {
        subtitleScale = subtitleScale.clamped(0.8, 2)
        subtitleBackgroundOpacity = subtitleBackgroundOpacity.clamped(0, 1)
    }
}

struct StorageSettings: Codable, Equatable, Sendable {
    var maxHistoryEntries = 300
    var pruneFinished = false
    var autoPruneOnLaunch = false
    var cacheThumbnails = true
    var showStorageBreakdown = true
    var warnAboveMegabytes = 512

    mutating func sanitize() {
        maxHistoryEntries = maxHistoryEntries.clamped(50, 1000)
        warnAboveMegabytes = warnAboveMegabytes.clamped(128, 4096)
    }
}

struct AdvancedSettings: Codable, Equatable, Sendable {
    var apiLogging = false
    var playerLogging = false
    var logLevel: LogLevel = .standard
    var showRequestInspector = false
    var diagnosticsRetention = 300
    var showBuildStamp = false
    var verbosePlaybackTrace = false

    mutating func sanitize() {
        diagnosticsRetention = diagnosticsRetention.clamped(50, 2000)
    }
}

struct AccountSettings: Codable, Equatable, Sendable {
    /// A label for this device only. It is never sent anywhere and does not
    /// describe an Ani.pm account, which third-party apps cannot have.
    var localDeviceLabel = ""
    var showLocalDataScope = true
    var onboardingCompleted = false

    mutating func sanitize() {
        localDeviceLabel = String(localDeviceLabel.prefix(40))
    }
}

// MARK: - Root

struct AppSettings: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 3

    var schemaVersion = AppSettings.currentSchemaVersion
    var appearance = AppearanceSettings()
    var home = HomeSettings()
    var discover = DiscoverSettings()
    var search = SearchSettings()
    var playback = PlaybackSettings()
    var network = NetworkSettings()
    var domains = DomainSettings()
    var privacy = PrivacySettings()
    var accessibility = AccessibilitySettings()
    var storage = StorageSettings()
    var advanced = AdvancedSettings()
    var account = AccountSettings()

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let savedSchema = (try? container.decode(Int.self, forKey: .schemaVersion)) ?? 1
        schemaVersion = savedSchema
        appearance = (try? container.decode(AppearanceSettings.self, forKey: .appearance)) ?? AppearanceSettings()
        home = (try? container.decode(HomeSettings.self, forKey: .home)) ?? HomeSettings()
        discover = (try? container.decode(DiscoverSettings.self, forKey: .discover)) ?? DiscoverSettings()
        search = (try? container.decode(SearchSettings.self, forKey: .search)) ?? SearchSettings()
        playback = (try? container.decode(PlaybackSettings.self, forKey: .playback)) ?? PlaybackSettings()
        network = (try? container.decode(NetworkSettings.self, forKey: .network)) ?? NetworkSettings()
        domains = (try? container.decode(DomainSettings.self, forKey: .domains)) ?? DomainSettings()
        privacy = (try? container.decode(PrivacySettings.self, forKey: .privacy)) ?? PrivacySettings()
        accessibility = (try? container.decode(AccessibilitySettings.self, forKey: .accessibility)) ?? AccessibilitySettings()
        storage = (try? container.decode(StorageSettings.self, forKey: .storage)) ?? StorageSettings()
        advanced = (try? container.decode(AdvancedSettings.self, forKey: .advanced)) ?? AdvancedSettings()
        account = (try? container.decode(AccountSettings.self, forKey: .account)) ?? AccountSettings()
        if savedSchema < 3 {
            migrateToCurrentCatalog()
        }
        sanitize()
        schemaVersion = AppSettings.currentSchemaVersion
    }

    /// The catalog cleanup removed controls that duplicated another control.
    /// Carry the old choice into the remaining one so an upgrade does not change
    /// a viewer's text size, motion preference, panel style or adult filtering.
    private mutating func migrateToCurrentCatalog() {
        if accessibility.dynamicType == .system {
            accessibility.dynamicType = appearance.typeScale
        }
        if accessibility.reduceMotion == .system {
            accessibility.reduceMotion = appearance.animationSpeed
        }
        if !appearance.useGlass {
            accessibility.reduceTransparency = true
        }
        if discover.hideAdult || search.hideAdult {
            privacy.hideAdultEverywhere = true
        }
        if domains.verifyOnLaunch {
            domains.autoFallback = true
        }
    }

    mutating func sanitize() {
        appearance.sanitize()
        home.sanitize()
        discover.sanitize()
        search.sanitize()
        playback.sanitize()
        network.sanitize()
        domains.sanitize()
        privacy.sanitize()
        accessibility.sanitize()
        storage.sanitize()
        advanced.sanitize()
        account.sanitize()
    }

    /// The domain every service must derive from.
    var resolvedHost: String {
        DomainConfiguration.host(for: domains)
    }

    var accentColor: Color {
        guard let hex = appearance.accent.hex else { return .aniAccent }
        return Color(hex: hex)
    }
}

extension Comparable {
    func clamped(_ lower: Self, _ upper: Self) -> Self {
        min(max(self, lower), upper)
    }
}
