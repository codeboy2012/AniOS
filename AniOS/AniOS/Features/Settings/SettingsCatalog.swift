import SwiftUI

// MARK: - Actions and destinations

/// A screen the Settings tab can push to.
enum SettingsDestination: String, Hashable {
    case domains, diagnostics, storage, about, licences
}

/// Something the Settings screen performs with the stores it already has.
enum SettingsAction: String {
    case clearImageCache
    case clearTemporaryFiles
    case clearSearchHistory
    case clearHistory
    case clearFavorites
    case exportDiagnostics
    case exportLibrary
    case resetAll
    case clearAllLocalData
}

// MARK: - Row model

enum SettingsRowKind {
    case toggle
    case choice
    case number
    case text
    case action
    case navigation
    case link
    case information
}

/// One user-facing setting, described in plain language.
///
/// `summary` says what the setting changes; `details` explains why someone would
/// use it and any limitation. Both are written from the code that reads the
/// value, not from the setting's name. `id` is stable so search and tests can
/// find exactly one row and nothing can be silently lost.
struct SettingsRow: Identifiable {
    let id: String
    let title: String
    let summary: String
    let details: String
    let keywords: String
    let kind: SettingsRowKind
    var content: (@MainActor (SettingsStore) -> AnyView)?
    var valueText: (@MainActor (SettingsStore) -> String?)?
    var action: SettingsAction?
    var destination: SettingsDestination?
    var linkPath: String?
    var destructive = false

    var isControl: Bool {
        switch kind {
        case .toggle, .choice, .number, .text: return true
        case .action, .navigation, .link, .information: return false
        }
    }

    /// Names, descriptions and the original technical term all help search.
    var searchText: String {
        let technical = id.replacingOccurrences(of: ".", with: " ")
        return [id, technical, title, summary, details, keywords]
            .joined(separator: " ")
            .lowercased()
    }
}

struct SettingsSection: Identifiable {
    let id: String
    let title: String?
    let summary: String?
    let rows: [SettingsRow]
}

struct SettingsCategory: Identifiable {
    let id: String
    let title: String
    let summary: String
    let symbol: String
    let sections: [SettingsSection]

    var rows: [SettingsRow] { sections.flatMap(\.rows) }
}

struct SettingsSearchResult: Identifiable {
    let id: String
    let category: SettingsCategory
    let sectionTitles: [String]
    let rows: [SettingsRow]
}

// MARK: - Catalog

/// The user-facing settings inventory, grouped the way a viewer thinks about
/// the app rather than the way the model is stored.
///
/// Internal tuning values still exist in `AppSettings` so existing installations
/// keep decoding and their stored choices are not discarded. Those legacy values
/// are not listed here unless they remain useful to a viewer; controls that were
/// only useful for development live in the Developer category.
@MainActor
enum SettingsCatalog {
    static let categories: [SettingsCategory] = [
        appearance, playback, home, discoverSearch, storage,
        privacy, accessibility, developer, about
    ]

    static var allRows: [SettingsRow] { categories.flatMap(\.rows) }

    static var controlCount: Int { allRows.filter(\.isControl).count }

    static func row(id: String) -> SettingsRow? {
        allRows.first { $0.id == id }
    }

    static func search(_ raw: String) -> [SettingsSearchResult] {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard query.count >= 1 else { return [] }

        var results: [SettingsSearchResult] = []
        for category in categories {
            let categoryMatches = category.title.lowercased().contains(query)
                || category.summary.lowercased().contains(query)
            var matched: [SettingsRow] = []
            var sectionTitles: [String] = []

            for section in category.sections {
                let sectionMatches = section.title?.lowercased().contains(query) ?? false
                let rows = section.rows.filter { $0.searchText.contains(query) }
                if categoryMatches || sectionMatches {
                    matched.append(contentsOf: section.rows)
                    if let title = section.title { sectionTitles.append(title) }
                } else if !rows.isEmpty {
                    matched.append(contentsOf: rows)
                    if let title = section.title { sectionTitles.append(title) }
                }
            }

            if !matched.isEmpty {
                results.append(SettingsSearchResult(id: category.id,
                                                    category: category,
                                                    sectionTitles: sectionTitles,
                                                    rows: matched))
            }
        }
        return results
    }

    // MARK: Appearance

    private static var appearance: SettingsCategory {
        SettingsCategory(
            id: "appearance",
            title: "Appearance",
            summary: "Colour, artwork and spacing.",
            symbol: "paintbrush.fill",
            sections: [
                section("appearance.theme", "Theme", "How AniOS looks at a glance.", [
                    choice("appearance.mode", "Light or dark", "Chooses the colour scheme for the whole app.", "Automatic follows your device. Light and Dark keep AniOS in that scheme even when the device switches.", \.appearance.mode, keywords: "appearance theme dark light automatic system"),
                    choice("appearance.accent", "Accent colour", "Sets the highlight colour for selections, buttons and badges.", "Applies across the app, including tabs and Settings. The player can keep its own accent colour.", \.appearance.accent, keywords: "tint colour theme yuzu glacier ember iris mono"),
                    choice("appearance.background", "Background style", "Picks the backdrop behind every screen.", "Solid canvas is the calm default. Ambient gradient adds a soft glow from your accent. Midnight uses a near-black background.", \.appearance.background, keywords: "canvas gradient midnight wallpaper")
                ]),
                section("appearance.effects", "Motion and scrolling", "Small interactions.", [
                    toggle("appearance.animateCards", "Animate artwork cards", "Adds a small press response to artwork.", "Turning it off keeps cards still, which can help on older devices or when you prefer less movement.", \.appearance.animateCards, keywords: "animation hover press"),
                    toggle("appearance.showScrollIndicators", "Scroll bars", "Shows a scroll indicator while you move through a page.", "Hidden by default for a cleaner look. Showing them can help on long lists.", \.appearance.showScrollIndicators, keywords: "scrollbar indicator")
                ]),
                section("appearance.artwork", "Artwork", "How posters and covers are drawn.", [
                    choice("appearance.posterShape", "Artwork shape", "Chooses the shape used for posters and cards.", "Poster is the familiar 2:3 cover. Backdrop uses wide 16:9 art; Square suits compact grids.", \.appearance.posterShape, keywords: "aspect ratio poster backdrop square cover")
                ]),
                section("layout.cards", "Cards", "The text and badges under each poster.", [
                    toggle("appearance.cardShowsTitle", "Titles under artwork", "Shows the anime name beneath each card.", "Turning it off leaves only the artwork; names still appear on the details screen.", \.appearance.cardShowsTitle, keywords: "card title label"),
                    toggle("appearance.cardShowsMetadata", "Details under artwork", "Shows format and year beneath the title.", "Uses the title, format and year line. Hidden when titles are off.", \.appearance.cardShowsMetadata, keywords: "card metadata format year"),
                    toggle("appearance.cardShowsScore", "Scores on artwork", "Shows the Ani.pm score badge on posters.", "Badges appear where Ani.pm reports a score; titles without one show nothing.", \.appearance.cardShowsScore, keywords: "score rating badge")
                ]),
                section("layout.featured", "Featured banner", "The spotlight at the top of Home.", [
                    choice("appearance.heroStyle", "Featured layout", "Chooses how the spotlight title is presented.", "Full banner uses wide artwork; Poster beside copy puts the cover next to the text; Compact is a short row.", \.appearance.heroStyle, keywords: "hero banner split minimal featured")
                ]),
                section("layout.spacing", "Size and spacing", "Scale and the iPad section bar.", [
                    choice("appearance.density", "Layout density", "Scales artwork, spacing and corner rounding together.", "Compact fits more on screen; Spacious is easier to tap and read.", \.appearance.density, keywords: "compact comfortable spacious scale"),
                    toggle("appearance.showNavLabels", "Section names on iPad", "Shows the name beside each icon in the iPad section bar.", "Turn off for icons only, which is more compact but less explicit.", \.appearance.showNavLabels, keywords: "navigation labels ipad")
                ])
            ]
        )
    }

    // MARK: Playback

    private static var playback: SettingsCategory {
        SettingsCategory(
            id: "playback",
            title: "Playback",
            summary: "Player, sound, subtitles and progress.",
            symbol: "play.rectangle.fill",
            sections: [
                section("playback.player", "Player and quality", "Which player you use and the video it asks for.", [
                    choice("playback.controls", "Player controls", "Chooses between the player's own controls and AniOS controls.", "Ani.pm Player Controls keeps the official interface untouched. AniOS Controls adds a native transport driven through the player's documented commands.", \.playback.controlsMode, keywords: "native embedded controls player"),
                    rawChoice("playback.quality", "Preferred video quality", "Asks the player for a quality when one is available.", "Auto lets the player choose. A specific height is only applied if the player offers it.", \.playback.quality, options: PlayerQuality.allCases, label: \.displayName, keywords: "quality 1080 720 480 resolution"),
                    toggle("playback.automaticFallback", "Try another source if playback fails", "Moves to another available version of the episode when one fails.", "Uses your audio and subtitle preferences. Turn off to see the failure and choose manually.", \.playback.automaticFallback, keywords: "fallback source retry")
                ]),
                section("playback.sound", "Sound", "Audio language and volume behaviour.", [
                    choice("playback.audio", "Preferred audio", "Prefers subtitled or dubbed versions when both exist.", "Used when choosing a source and for new episodes. Titles with only one audio track ignore it.", \.playback.audio, keywords: "sub dub language audio"),
                    toggle("playback.startMuted", "Start muted", "Opens the player with sound off.", "Some browsers block sound on autoplay, so this can make playback start reliably.", \.playback.startMuted, keywords: "muted silent autoplay"),
                    toggle("playback.rememberMute", "Remember my mute choice", "Keeps the last mute setting for the next video.", "Only when you change mute yourself.", \.playback.rememberMute, keywords: "mute remember")
                ]),
                section("playback.speed", "Speed and skipping", "Playback rate and automatic skipping.", [
                    double("playback.rate", "Starting playback speed", "Sets the speed used when playback begins.", "Between 0.25× and 2×. You can still change speed inside the player.", \.playback.playbackRate, 0.25...2, unit: "×", keywords: "speed rate 1.5x"),
                    toggle("playback.autoSkipIntros", "Skip intros and outros", "Asks the player to skip opening and ending sequences.", "Uses the player's documented autoskip option. It has no effect where the player has no markers.", \.playback.autoSkipIntros, keywords: "intro outro skip")
                ]),
                section("playback.resume", "Resume and progress", "Where playback continues.", [
                    toggle("playback.resumeEnabled", "Resume where I stopped", "Continues an episode from your last position.", "Uses positions saved on this device. History has to be on for positions to be stored.", \.playback.resumeEnabled, keywords: "resume continue position"),
                    toggle("playback.startOverOnRewatch", "Restart finished episodes", "Starts from the beginning when you reopen an episode you nearly finished.", "Treats 90% or more as finished. Turn off to resume at the very end.", \.playback.startOverOnRewatch, keywords: "rewatch restart finished")
                ]),
                section("playback.episodes", "Episodes", "What happens between episodes.", [
                    toggle("playback.autoplayNext", "Play the next episode automatically", "Continues to the next episode when one ends.", "Uses the episode order the player reports, then AniOS's own list.", \.playback.autoplayNext, keywords: "autoplay next episode"),
                    toggle("playback.autoplayOnOpen", "Start playing when the player opens", "Begins playback as soon as you choose an episode.", "Turn off to open paused so you can set things up first.", \.playback.autoplayOnOpen, keywords: "autoplay open start"),
                    choice("playback.closeAction", "When you close the player", "Chooses what the close button does.", "Close the player returns to browsing; Play the next episode advances when another episode exists.", \.playback.closeAction, keywords: "close action next episode"),
                    toggle("playback.confirmClose", "Ask before closing", "Shows a confirmation before the player closes.", "Useful if you often tap close by accident. It appears only when you close the player yourself.", \.playback.confirmBeforeClosing, keywords: "confirm close")
                ]),
                section("playback.onscreen", "On-screen controls", "The bar and indicators over the video.", [
                    toggle("playback.showRemainingTime", "Show time remaining", "Shows how much time is left instead of the total.", "The scrubber still shows your position; only the label changes.", \.playback.showRemainingTime, keywords: "remaining time duration"),
                    toggle("playback.keepAwake", "Keep the screen awake", "Prevents the display from sleeping while the player is open.", "Only while the player is visible; normal sleep returns when you leave.", \.playback.keepScreenAwake, keywords: "screen awake idle timer"),
                    toggle("playback.pauseOnBackground", "Pause when leaving the app", "Stops playback when AniOS goes to the background.", "Turn off to keep audio playing while you switch apps, where the player supports it.", \.playback.pauseOnBackground, keywords: "background pause"),
                    toggle("playback.showEpisodeTitle", "Episode title in the player", "Shows the current episode's name in the top bar.", "Turn off to show only the series name and episode number.", \.playback.showEpisodeTitle, keywords: "episode title bar")
                ]),
                section("player.menus", "Menus", "Optional pickers inside the player.", [
                    toggle("playback.qualityMenu", "Quality menu", "Shows a quality picker in the player.", "Only appears when the player reports more than one quality.", \.playback.showQualityMenu, keywords: "quality menu"),
                    toggle("playback.speedMenu", "Speed menu", "Shows a playback speed picker.", "Lets you change speed without leaving the player.", \.playback.showSpeedMenu, keywords: "speed menu"),
                    toggle("playback.subtitleMenu", "Subtitle menu", "Shows subtitle choices in the player.", "Appears only when the player reports subtitle tracks.", \.playback.showSubtitleMenu, keywords: "subtitle menu captions"),
                    toggle("playback.sourceMenu", "Source menu", "Shows the available versions and a retry action.", "Useful when a source fails or you want a different audio or subtitle track.", \.playback.showSourceMenu, keywords: "source renderer menu retry")
                ]),
                section("player.gestures", "Gestures", "Skip amounts and tapping.", [
                    int("playback.seekStep", "Skip amount", "Sets how many seconds the skip buttons move.", "Applies to the skip buttons and double-tap seeking.", \.playback.seekStep, 5...60, unit: " s", keywords: "seek skip seconds"),
                    toggle("playback.doubleTapSeek", "Double-tap to skip", "Double-tapping the left or right side of the video skips.", "Works in AniOS Controls mode; in Ani.pm mode the player owns taps.", \.playback.doubleTapSeek, keywords: "double tap gesture seek")
                ]),
                section("player.episodes", "Episodes in the player", "Switching episodes.", [
                    toggle("playback.episodeBrowser", "Episode list in the player", "Shows Ani.pm's own episode picker inside the player.", "Only in Ani.pm Player Controls. AniOS Controls uses its own episode buttons.", \.playback.showEpisodeBrowser, keywords: "episode browser list")
                ]),
                section("player.look", "Player appearance", "Theatre and colour.", [
                    toggle("playback.theaterOnOpen", "Open in theater mode", "Starts the player in its wider theater layout.", "You can still change theater mode inside the player.", \.playback.theaterOnOpen, keywords: "theater open"),
                    choice("playback.accent", "Player accent", "Chooses the colour the player uses for its interface.", "Ani.pm default lets the service choose. Custom uses the colour below.", \.playback.accent, keywords: "player colour accent"),
                    text("playback.customAccentHex", "Custom player colour", "Sets a six-digit colour for the player interface.", "Enter hex digits without #, for example c8ff4d. Invalid values fall back to the default.", \.playback.customAccentHex, placeholder: "c8ff4d", keywords: "hex colour custom accent")
                ]),
                section("player.reliability", "Reliability", "Links inside the player.", [
                    choice("playback.navigationPolicy", "Links inside the player", "Chooses whether links open straight away or ask first.", "The player can open ads or outside pages. Ask before leaving is safer.", \.playback.navigationPolicy, keywords: "links navigation popup ads")
                ]),
                section("subtitles.preference", "Subtitles", "Which captions AniOS asks for.", [
                    choice("playback.subtitles", "Subtitle preference", "Chooses whether subtitles start on, off, or follow the player.", "Player default lets Ani.pm decide. English requests English tracks when offered.", \.playback.subtitles, keywords: "subtitles captions english off language"),
                    toggle("playback.preferHardsub", "Prefer burned-in subtitles", "Chooses versions with subtitles drawn into the video when available.", "Useful when soft subtitles fail to appear; burned-in text cannot be turned off.", \.playback.preferHardsub, keywords: "hardsub burned subtitles")
                ])
            ]
        )
    }

    // MARK: Home

    private static var home: SettingsCategory {
        SettingsCategory(
            id: "home",
            title: "Home Screen",
            summary: "What Home shows and how it is arranged.",
            symbol: "house.fill",
            sections: [
                section("home.sections", "Sections", "Which rows appear on Home.", [
                    toggle("home.showHero", "Featured spotlight", "Shows a large banner for one highlighted anime.", "Picks the title set by Spotlight source. Turning it off starts Home with the next visible section.", \.home.showHero, keywords: "hero featured banner spotlight"),
                    toggle("home.showContinueWatching", "Continue watching", "Shows titles you have started but not finished.", "Uses this device's history. It stays empty until you have watched something.", \.home.showContinueWatching, keywords: "continue watching history"),
                    toggle("home.showTrending", "Trending", "Shows what Ani.pm viewers are watching this week.", "Names come from Ani.pm's weekly chart.", \.home.showTrending, keywords: "trending popular week"),
                    toggle("home.showPopular", "Popular", "Shows all-time favourites from Ani.pm.", "Based on Ani.pm's all-time list.", \.home.showPopular, keywords: "popular all time"),
                    toggle("home.showRecentlyUpdated", "Recently updated", "Shows the newest episodes added to Ani.pm.", "Uses Ani.pm's recent episode feed.", \.home.showRecentlyUpdated, keywords: "recent new episodes"),
                    toggle("home.showAiring", "Airing this week", "Shows episodes scheduled in the next few days.", "Only titles Ani.pm says are already playable are included.", \.home.showAiring, keywords: "airing schedule calendar")
                ]),
                section("home.arrangement", "Arrangement", "Order, spotlight choice and row style.", [
                    choice("home.order", "Section order", "Chooses how Home sections are arranged.", "Editorial leads with trending; Discovery leads with new episodes; Library leads with your history.", \.home.order, keywords: "order sections layout"),
                    choice("home.heroSource", "Spotlight source", "Chooses which list the featured title comes from.", "Trending, all-time popular, or the newest episode.", \.home.heroSource, keywords: "hero source featured"),
                    toggle("home.useRails", "Horizontal rows", "Shows each collection as a sideways-scrolling row.", "Turn off to use a wrapping grid instead.", \.home.useRails, keywords: "rails rows horizontal")
                ]),
                section("home.progress", "Continue watching", "How progress is shown.", [
                    toggle("home.showContinueProgress", "Progress bars", "Shows how far you are through each title.", "Only in Continue watching, based on saved positions.", \.home.showContinueProgress, keywords: "progress bar continue")
                ])
            ]
        )
    }

    // MARK: Discover and Search

    private static var discoverSearch: SettingsCategory {
        SettingsCategory(
            id: "discoverSearch",
            title: "Discover & Search",
            summary: "Finding titles and how results appear.",
            symbol: "magnifyingglass",
            sections: [
                section("discover.filters", "Discover", "Filters for browsing.", [
                    text("discover.excludedGenres", "Genres to hide", "Removes titles with these genres from Discover.", "Comma-separated and case-insensitive, for example Ecchi, Horror.", \.discover.excludedGenres, placeholder: "Ecchi, Horror", keywords: "exclude genres block"),
                    double("discover.minimumScore", "Minimum score", "Hides titles below a score.", "0 turns the filter off. Ani.pm must report a score for the filter to compare.", \.discover.minimumScore, 0...9.5, unit: "", keywords: "minimum score rating"),
                    choice("discover.sort", "Order Discover by", "Chooses how Discover results are ordered.", "Default keeps Ani.pm's order. Score, newest and title sort the results AniOS received.", \.discover.sort, keywords: "sort order"),
                    toggle("discover.rememberFilters", "Remember my filters", "Keeps the last range, genre and format for next time.", "Updates the starting filters as you change them.", \.discover.rememberFilters, keywords: "remember filters"),
                    toggle("discover.onlyPlayable", "Only playable titles", "Hides titles Ani.pm has no working player for.", "Uses the playable marker from Ani.pm's catalogue.", \.discover.onlyPlayable, keywords: "playable filter")
                ]),
                section("search.results", "Search results", "Typing and how matches are shown.", [
                    toggle("search.autocorrect", "Autocorrection", "Lets the keyboard correct spelling while you search.", "Off is better for anime titles, which keyboards often rewrite.", \.search.autocorrect, keywords: "autocorrect spelling keyboard"),
                    choice("search.resultLayout", "Results layout", "Chooses a grid of posters or a compact list.", "A list shows more titles per screen; a grid is more visual.", \.search.resultLayout, keywords: "grid list layout"),
                    choice("search.sort", "Order results by", "Sorts the results AniOS received.", "Ani.pm has no sort option, so this orders only the loaded page.", \.search.sort, keywords: "sort order"),
                    toggle("search.keepQuery", "Keep my search when I leave", "Restores the last query when you return to Search.", "Turn off for a fresh search field each visit.", \.search.keepQuery, keywords: "keep query")
                ]),
                section("search.suggestions", "Suggestions", "What appears before you search.", [
                    toggle("search.showSuggestions", "Suggestions", "Shows recent searches and favourites before you type.", "Turn off to open a plain search screen.", \.search.showSuggestions, keywords: "suggestions"),
                    choice("search.suggestionSource", "Where suggestions come from", "Chooses recent searches, favourites, or both.", "Favourites are read from your library on this device.", \.search.suggestionSource, keywords: "suggestion source favourites")
                ]),
                section("search.history", "History", "Local search history.", [
                    action("search.clearHistory", "Clear search history", "Removes recent searches from this device.", "Favourites and viewing history are not affected.", .clearSearchHistory, destructive: true, keywords: "clear search history")
                ])
            ]
        )
    }

    // MARK: Storage

    private static var storage: SettingsCategory {
        SettingsCategory(
            id: "storage",
            title: "Storage & Data",
            summary: "Space, caches and clean-up.",
            symbol: "internaldrive.fill",
            sections: [
                section("storage.space", "Space", "What AniOS keeps and where.", [
                    navigation("storage.usage", "Storage details", "Opens a breakdown of what AniOS keeps on this device.", "Shows library files, cached artwork, favourites and history together, with clean-up actions.", .storage, keywords: "storage usage size")
                ]),
                section("storage.history", "History limits", "How much viewing history is kept.", [
                    int("storage.maxHistory", "History entries kept", "Sets the maximum number of viewing history entries.", "Older entries are removed as new ones arrive.", \.storage.maxHistoryEntries, 50...1000, unit: "", keywords: "history entries limit"),
                    toggle("storage.pruneFinished", "Drop finished episodes", "Removes episodes you have finished from history.", "Frees space and keeps Continue watching focused.", \.storage.pruneFinished, keywords: "prune finished episodes"),
                    toggle("storage.autoPrune", "Tidy history at launch", "Applies your retention rules when AniOS starts.", "Uses the entry limit and finished-episode rule above.", \.storage.autoPruneOnLaunch, keywords: "prune launch")
                ]),
                section("storage.artwork", "Artwork cache", "Posters kept on disk.", [
                    toggle("network.cacheArtworkOnDisk", "Keep artwork between launches", "Saves posters to disk so they reload quickly.", "Turning it off saves space but re-downloads artwork each launch.", \.network.cacheArtworkOnDisk, keywords: "artwork disk cache"),
                    toggle("network.prefetch", "Load artwork ahead", "Fetches posters before you scroll to them.", "Makes browsing feel faster at the cost of extra data.", \.network.prefetch, keywords: "prefetch images"),
                    toggle("network.lowDataMode", "Low data mode", "Avoids prefetching and disk artwork to save data.", "Artwork still loads when visible; it is just not kept ahead of time.", \.network.lowDataMode, keywords: "cellular data saver")
                ]),
                section("storage.cleanup", "Clean-up", "Removing temporary data.", [
                    action("network.clearImage", "Clear artwork cache", "Removes cached posters and images from this device.", "Artwork downloads again as you browse. Favourites and history stay.", .clearImageCache, keywords: "clear artwork cache"),
                    action("storage.clearTemp", "Clear temporary files", "Deletes temporary files AniOS created.", "Safe to use at any time; the app recreates what it needs.", .clearTemporaryFiles, keywords: "temporary files")
                ])
            ]
        )
    }

    // MARK: Privacy

    private static var privacy: SettingsCategory {
        SettingsCategory(
            id: "privacy",
            title: "Privacy",
            summary: "What stays on this device.",
            symbol: "hand.raised.fill",
            sections: [
                section("privacy.local", "On this device", "History and retention.", [
                    toggle("privacy.saveHistory", "Save viewing history", "Remembers what you watched and where you stopped.", "Turning it off stops new history; existing entries stay until you clear them.", \.privacy.saveHistory, keywords: "history save"),
                    toggle("privacy.saveSearch", "Save search history", "Remembers recent searches for suggestions.", "Used by Search and the suggestion chips.", \.privacy.saveSearchHistory, keywords: "search history save"),
                    int("privacy.retainResume", "Forget history after", "Automatically removes viewing history older than this.", "0 keeps history until you clear it.", \.privacy.retainResumeDays, 0...365, unit: " days", keywords: "retention history days")
                ]),
                section("privacy.content", "Hidden content", "Keeping titles private on screen.", [
                    toggle("privacy.blurPosters", "Blur history posters", "Hides artwork in your library behind a blur.", "Useful on a shared screen; titles remain visible unless you hide them too.", \.privacy.blurHistoryPosters, keywords: "blur posters privacy"),
                    toggle("privacy.hideTitles", "Hide titles in history", "Replaces episode names with a neutral label in your library.", "Poster blur and this switch can be used together.", \.privacy.hideTitlesInHistory, keywords: "hide titles privacy"),
                    toggle("privacy.hideAdult", "Hide 18+ titles", "Removes adult titles throughout AniOS.", "A single switch for Discover, Search and playback.", \.privacy.hideAdultEverywhere, keywords: "adult 18 mature global")
                ]),
                section("privacy.safety", "Safety", "Confirmations.", [
                    toggle("privacy.confirmDestructive", "Confirm destructive actions", "Asks before clearing history, favourites or all data.", "Recommended if you keep data you would not want to lose by accident.", \.privacy.confirmDestructive, keywords: "confirm delete")
                ]),
                section("privacy.data", "Your data", "Clearing and exporting.", [
                    action("privacy.clearHistory", "Clear viewing history", "Removes every saved position and watched episode.", "Favourites are kept.", .clearHistory, destructive: true, keywords: "clear history"),
                    action("privacy.clearFavorites", "Clear favourites", "Removes every title from your favourites.", "History is kept.", .clearFavorites, destructive: true, keywords: "clear favourites"),
                    action("privacy.clearAll", "Clear all local data", "Removes favourites, history, search history and logs.", "Settings are kept. Ani.pm is not affected.", .clearAllLocalData, destructive: true, keywords: "clear all data reset local"),
                    action("privacy.exportLibrary", "Export library", "Saves favourites and history as a JSON file.", "The file is created only when you choose where to save it.", .exportLibrary, keywords: "export library backup")
                ])
            ]
        )
    }

    // MARK: Accessibility

    private static var accessibility: SettingsCategory {
        SettingsCategory(
            id: "accessibility",
            title: "Accessibility",
            summary: "Text, contrast, motion and controls.",
            symbol: "accessibility",
            sections: [
                section("a11y.text", "Text and colour", "Reading comfort.", [
                    choice("a11y.dynamicType", "Text size", "Overrides your device's text size inside AniOS.", "System follows the device. Smaller through Extra large apply only to AniOS.", \.accessibility.dynamicType, keywords: "dynamic type font size"),
                    toggle("a11y.bold", "Bold text", "Makes text heavier throughout the app.", "Works alongside the system bold text setting.", \.accessibility.boldText, keywords: "bold weight"),
                    toggle("a11y.contrast", "Increase contrast", "Strengthens text and border contrast.", "Adds contrast on top of your device setting.", \.accessibility.increaseContrast, keywords: "contrast")
                ]),
                section("a11y.motion", "Motion and effects", "Reducing movement and blur.", [
                    choice("a11y.motion", "Reduce motion", "Turns off most animations.", "System follows your device. Always reduce also stops card and player animations.", \.accessibility.reduceMotion, keywords: "reduce motion animation"),
                    toggle("a11y.transparency", "Reduce transparency", "Uses solid panels instead of frosted glass.", "Improves readability over busy backgrounds and helps where blur is hard to see.", \.accessibility.reduceTransparency, keywords: "transparency blur glass"),
                    toggle("a11y.differentiate", "Differentiate without colour", "Adds shapes and markers instead of relying on colour.", "Watched episodes gain a visible marker so colour is not the only cue.", \.accessibility.differentiateWithoutColor, keywords: "colour color blind differentiate")
                ]),
                section("a11y.controls", "Controls and playback", "Larger targets and spoken changes.", [
                    toggle("a11y.tapTargets", "Larger controls", "Makes buttons and controls bigger and easier to hit.", "Applies to buttons, menus and pickers across the app.", \.accessibility.largerTapTargets, keywords: "tap target size"),
                    toggle("a11y.largePlayerControls", "Large player controls", "Enlarges the play and skip buttons in the player.", "Useful on small screens or with limited dexterity.", \.accessibility.largePlayerControls, keywords: "large player controls"),
                    toggle("a11y.announce", "Announce playback changes", "Speaks when playback starts.", "Uses VoiceOver announcements when VoiceOver is on.", \.accessibility.announcePlayback, keywords: "voiceover announce playback")
                ])
            ]
        )
    }

    // MARK: Developer

    private static var developer: SettingsCategory {
        SettingsCategory(
            id: "developer",
            title: "Developer",
            summary: "Troubleshooting and service host. Not needed for normal use.",
            symbol: "hammer.fill",
            sections: [
                section("developer.logs", "Diagnostics", "Local logs for reporting playback or connection problems.", [
                    toggle("advanced.apiLogging", "Record network activity", "Logs catalogue and artwork requests for troubleshooting.", "Stays on this device. Includes request types and timings, never tokens or cookies.", \.advanced.apiLogging, keywords: "logging api requests"),
                    toggle("advanced.playerLogging", "Record player activity", "Logs commands and events from the player.", "Helpful when playback misbehaves. Logs are local only.", \.advanced.playerLogging, keywords: "logging player events"),
                    choice("advanced.logLevel", "Log detail", "Chooses how much detail the log keeps.", "Minimal keeps warnings only; Standard and Verbose keep more.", \.advanced.logLevel, keywords: "log level verbose"),
                    toggle("playback.showDiagnostics", "Playback overlay", "Shows technical playback details over the video.", "Intended for troubleshooting; leave it off in normal use.", \.playback.showDiagnostics, keywords: "diagnostics overlay debug"),
                    navigation("advanced.inspector", "Request inspector", "Opens the list of recent app activity.", "Shows the log, lets you clear it and exports it as JSON.", .diagnostics, keywords: "inspector diagnostics requests"),
                    action("advanced.exportDiagnostics", "Export diagnostics", "Saves the local log as a JSON file.", "Useful when reporting a problem. Nothing is uploaded automatically.", .exportDiagnostics, keywords: "export diagnostics")
                ]),
                section("developer.host", "Service host", "Which Ani.pm address the app talks to.", [
                    information("domains.active", "Current host", "The Ani.pm address in use right now.", "Changing the host moves the catalogue, player, artwork and links together. Favourites and history stay on this device."),
                    navigation("domains.manage", "Hosts and connection details", "Opens the host picker and connection tests.", "Choose between Ani.pm hosts, test them, or restore the primary host.", .domains, keywords: "domains host server custom")
                ]),
                section("developer.reset", "Reset", "Starting over.", [
                    action("advanced.resetAll", "Reset all settings", "Returns every preference to its default.", "Favourites and history are not touched.", .resetAll, destructive: true, keywords: "reset defaults")
                ])
            ]
        )
    }

    // MARK: About

    private static var about: SettingsCategory {
        SettingsCategory(
            id: "about",
            title: "About",
            summary: "Version, credits and service information.",
            symbol: "info.circle.fill",
            sections: [
                section("about.info", "About AniOS", "Version, service and credits.", [
                    navigation("about.app", "About AniOS", "Version, build and credits.", "Opens the full about screen, including data handling and service details.", .about, keywords: "about app version"),
                    navigation("about.licences", "Licences", "Third-party notices.", "AniOS contains no third-party libraries; this screen lists the frameworks and content terms.", .licences, keywords: "licences licenses credits"),
                    link("about.developers", "Ani.pm developer docs", "Opens Ani.pm's developer documentation.", "The source for the catalogue and player behaviour AniOS relies on.", path: "developers", keywords: "developer docs api"),
                    link("about.terms", "Terms", "Opens Ani.pm's terms of use.", "These apply to the service, not to this independent app.", path: "terms", keywords: "terms"),
                    link("about.privacy", "Privacy", "Opens Ani.pm's privacy page.", "AniOS itself has no accounts and collects no analytics.", path: "privacy", keywords: "privacy policy")
                ])
            ]
        )
    }

    // MARK: - Builders

    private static func section(_ id: String,
                                _ title: String?,
                                _ summary: String? = nil,
                                _ rows: [SettingsRow]) -> SettingsSection {
        SettingsSection(id: id, title: title, summary: summary, rows: rows)
    }

    private static func toggle(_ id: String,
                               _ title: String,
                               _ summary: String,
                               _ details: String,
                               _ keyPath: WritableKeyPath<AppSettings, Bool>,
                               keywords: String = "") -> SettingsRow {
        SettingsRow(id: id, title: title, summary: summary, details: details, keywords: keywords,
                    kind: .toggle,
                    content: { store in
                        AnyView(
                            Toggle("", isOn: store.binding(keyPath))
                                .labelsHidden()
                                .accessibilityLabel(title)
                                .accessibilityHint(summary)
                        )
                    },
                    valueText: { store in store.values[keyPath: keyPath] ? "On" : "Off" })
    }

    private static func choice<T: SettingEnum & Hashable>(_ id: String,
                                                          _ title: String,
                                                          _ summary: String,
                                                          _ details: String,
                                                          _ keyPath: WritableKeyPath<AppSettings, T>,
                                                          keywords: String = "") -> SettingsRow {
        SettingsRow(id: id, title: title, summary: summary, details: details, keywords: keywords,
                    kind: .choice,
                    content: { store in
                        AnyView(
                            Picker("", selection: store.binding(keyPath)) {
                                ForEach(Array(T.allCases), id: \.self) { value in
                                    Text(value.displayName).tag(value)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .tint(Color.aniInk)
                            .accessibilityLabel(title)
                            .accessibilityHint(summary)
                        )
                    },
                    valueText: { store in store.values[keyPath: keyPath].displayName })
    }

    private static func rawChoice<T: Hashable>(_ id: String,
                                               _ title: String,
                                               _ summary: String,
                                               _ details: String,
                                               _ keyPath: WritableKeyPath<AppSettings, T>,
                                               options: [T],
                                               label: @escaping (T) -> String,
                                               keywords: String = "") -> SettingsRow {
        SettingsRow(id: id, title: title, summary: summary, details: details, keywords: keywords,
                    kind: .choice,
                    content: { store in
                        AnyView(
                            Picker("", selection: store.binding(keyPath)) {
                                ForEach(options, id: \.self) { value in
                                    Text(label(value)).tag(value)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .tint(Color.aniInk)
                            .accessibilityLabel(title)
                            .accessibilityHint(summary)
                        )
                    },
                    valueText: { store in label(store.values[keyPath: keyPath]) })
    }

    private static func int(_ id: String,
                            _ title: String,
                            _ summary: String,
                            _ details: String,
                            _ keyPath: WritableKeyPath<AppSettings, Int>,
                            _ range: ClosedRange<Int>,
                            unit: String = "",
                            keywords: String = "") -> SettingsRow {
        SettingsRow(id: id, title: title, summary: summary, details: details, keywords: keywords,
                    kind: .number,
                    content: { store in
                        AnyView(
                            HStack(spacing: 10) {
                                Text("\(store.values[keyPath: keyPath])\(unit)")
                                    .font(.callout.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                Stepper("", value: store.binding(keyPath), in: range)
                                    .labelsHidden()
                                    .accessibilityLabel(title)
                                    .accessibilityHint(summary)
                            }
                        )
                    },
                    valueText: { store in "\(store.values[keyPath: keyPath])\(unit)" })
    }

    private static func double(_ id: String,
                               _ title: String,
                               _ summary: String,
                               _ details: String,
                               _ keyPath: WritableKeyPath<AppSettings, Double>,
                               _ range: ClosedRange<Double>,
                               unit: String,
                               keywords: String = "") -> SettingsRow {
        SettingsRow(id: id, title: title, summary: summary, details: details, keywords: keywords,
                    kind: .number,
                    content: { store in
                        AnyView(
                            HStack(spacing: 12) {
                                Slider(value: store.binding(keyPath), in: range)
                                    .tint(Color.aniInk)
                                    .accessibilityLabel(title)
                                    .accessibilityHint(summary)
                                Text(Self.format(store.values[keyPath: keyPath]) + unit)
                                    .font(.callout.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(minWidth: 46, alignment: .trailing)
                            }
                        )
                    },
                    valueText: { store in Self.format(store.values[keyPath: keyPath]) + unit })
    }

    private static func text(_ id: String,
                             _ title: String,
                             _ summary: String,
                             _ details: String,
                             _ keyPath: WritableKeyPath<AppSettings, String>,
                             placeholder: String,
                             keywords: String = "") -> SettingsRow {
        SettingsRow(id: id, title: title, summary: summary, details: details, keywords: keywords,
                    kind: .text,
                    content: { store in
                        AnyView(
                            TextField(placeholder, text: store.binding(keyPath))
                                .textFieldStyle(.roundedBorder)
                                .autocorrectionDisabled()
                                .accessibilityLabel(title)
                                .accessibilityHint(summary)
                        )
                    },
                    valueText: { store in
                        let value = store.values[keyPath: keyPath]
                        return value.isEmpty ? "Empty" : value
                    })
    }

    private static func action(_ id: String,
                               _ title: String,
                               _ summary: String,
                               _ details: String,
                               _ action: SettingsAction,
                               destructive: Bool = false,
                               keywords: String = "") -> SettingsRow {
        SettingsRow(id: id, title: title, summary: summary, details: details, keywords: keywords,
                    kind: .action, action: action, destructive: destructive)
    }

    private static func navigation(_ id: String,
                                   _ title: String,
                                   _ summary: String,
                                   _ details: String,
                                   _ destination: SettingsDestination,
                                   keywords: String = "") -> SettingsRow {
        SettingsRow(id: id, title: title, summary: summary, details: details, keywords: keywords,
                    kind: .navigation, destination: destination)
    }

    private static func link(_ id: String,
                             _ title: String,
                             _ summary: String,
                             _ details: String,
                             path: String,
                             keywords: String = "") -> SettingsRow {
        SettingsRow(id: id, title: title, summary: summary, details: details, keywords: keywords,
                    kind: .link, linkPath: path)
    }

    private static func information(_ id: String,
                                    _ title: String,
                                    _ value: String,
                                    _ details: String) -> SettingsRow {
        SettingsRow(id: id, title: title, summary: value, details: details, keywords: "",
                    kind: .information,
                    valueText: { _ in value })
    }

    private static func format(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        return String(format: "%.2f", rounded)
    }
}

extension Bundle {
    var appVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var appBuild: String {
        object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}
