import Foundation
import SwiftUI

/// The single owner of every preference.
///
/// All settings live in one versioned `AppSettings` value, persisted as one JSON
/// blob. Nothing else in the app writes to `UserDefaults`, so a key cannot drift
/// out of sync with the model, and older builds' keys are migrated once.
@MainActor
@Observable
final class SettingsStore {
    private enum Storage {
        static let blob = "ani.settings.v2"
        static let schema = "ani.settings.schema"
    }

    /// Keys written by the 1.0 build, migrated into `AppSettings` on first launch.
    private enum Legacy {
        static let appearance = "ani.settings.appearance"
        static let preferredAudio = "ani.settings.preferredAudio"
        static let automaticFallback = "ani.settings.automaticFallback"
        static let preferHardsub = "ani.settings.preferHardsub"
        static let includeAdult = "ani.settings.includeAdult"
        static let autoplayNext = "ani.settings.autoplayNext"
        static let saveHistory = "ani.settings.saveHistory"
        static let playerControls = "ani.settings.playerControls"
    }

    private let defaults: UserDefaults
    private(set) var lastPersisted: Date?

    var values: AppSettings {
        didSet { persist() }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Storage.blob),
           var decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            decoded.sanitize()
            values = decoded
        } else {
            values = Self.migratedLegacyValues(from: defaults)
            if let data = try? JSONEncoder().encode(values) {
                defaults.set(data, forKey: Storage.blob)
            }
        }
        defaults.set(AppSettings.currentSchemaVersion, forKey: Storage.schema)
    }

    // MARK: - Bindings

    /// A two-way binding to any setting. The control's range is defined by the
    /// settings catalog, and the model sanitises values again when it loads.
    func binding<Value>(_ keyPath: WritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { self.values[keyPath: keyPath] },
            set: { self.values[keyPath: keyPath] = $0 }
        )
    }

    // MARK: - Derived values

    /// Legacy accessors kept so a screen can read one common preference
    /// without reaching into a section. Each is a direct view of the model.
    var appearance: AppAppearance {
        get { values.appearance.mode }
        set { values.appearance.mode = newValue }
    }

    var preferredAudio: AudioLanguage {
        get { values.playback.audio }
        set { values.playback.audio = newValue }
    }

    var automaticFallback: Bool {
        get { values.playback.automaticFallback }
        set { values.playback.automaticFallback = newValue }
    }

    var preferHardsub: Bool {
        get { values.playback.preferHardsub }
        set { values.playback.preferHardsub = newValue }
    }

    var includeAdult: Bool {
        get { !values.privacy.hideAdultEverywhere }
        set { values.privacy.hideAdultEverywhere = !newValue }
    }

    var autoplayNext: Bool {
        get { values.playback.autoplayNext }
        set { values.playback.autoplayNext = newValue }
    }

    var saveWatchHistory: Bool {
        get { values.privacy.saveHistory }
        set { values.privacy.saveHistory = newValue }
    }

    var playerControls: PlayerControlsMode {
        get { values.playback.controlsMode }
        set { values.playback.controlsMode = newValue }
    }

    /// The host every service currently derives from.
    var activeHost: String { DomainConfiguration.host(for: values.domains) }

    var activeAPIBaseURL: URL { DomainConfiguration.apiBase(host: activeHost) }

    var activeEmbedOrigin: URL { DomainConfiguration.origin(activeHost) }

    var networkPolicy: NetworkPolicy { NetworkPolicy(settings: values.network) }

    /// Combines the app's accessibility overrides with the system's own.
    var reducesMotion: Bool {
        switch values.accessibility.reduceMotion {
        case .reduced: return true
        case .full: return false
        case .system: return false
        }
    }

    var effectiveAccent: Color {
        values.accentColor
    }

    /// `nil` leaves the system Dynamic Type setting untouched.
    var dynamicTypeOverride: DynamicTypeSize? {
        switch values.accessibility.dynamicType {
        case .system: return nil
        case .small: return .small
        case .large: return .xLarge
        case .extraLarge: return .xxxLarge
        }
    }

    var increasesContrast: Bool {
        values.accessibility.increaseContrast || values.accessibility.minimumSecondaryContrast
    }

    /// One switch now controls adult titles everywhere.
    var allowsAdultDiscovery: Bool {
        !values.privacy.hideAdultEverywhere
    }

    var allowsAdultSearch: Bool {
        !values.privacy.hideAdultEverywhere
    }

    // MARK: - Mutation

    func resetAll() {
        values = AppSettings()
    }

    /// Clears the stored blob and the legacy keys. Used by "Reset everything".
    func eraseStorage() {
        defaults.removeObject(forKey: Storage.blob)
        for key in [Legacy.appearance, Legacy.preferredAudio, Legacy.automaticFallback,
                    Legacy.preferHardsub, Legacy.includeAdult, Legacy.autoplayNext,
                    Legacy.saveHistory, Legacy.playerControls] {
            defaults.removeObject(forKey: key)
        }
    }

    func exportJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(values),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    // MARK: - Persistence

    private func persist() {
        guard let data = try? JSONEncoder().encode(values) else { return }
        defaults.set(data, forKey: Storage.blob)
        lastPersisted = .now
    }

    private static func migratedLegacyValues(from defaults: UserDefaults) -> AppSettings {
        var settings = AppSettings()
        guard defaults.object(forKey: Legacy.appearance) != nil
                || defaults.object(forKey: Legacy.playerControls) != nil
                || defaults.object(forKey: Legacy.saveHistory) != nil else {
            return settings
        }
        if let raw = defaults.string(forKey: Legacy.appearance),
           let mode = AppAppearance(rawValue: raw) {
            settings.appearance.mode = mode
        }
        if let raw = defaults.string(forKey: Legacy.preferredAudio),
           let audio = AudioLanguage(rawValue: raw) {
            settings.playback.audio = audio
        }
        if let raw = defaults.string(forKey: Legacy.playerControls),
           let controls = PlayerControlsMode(rawValue: raw) {
            settings.playback.controlsMode = controls
        }
        if defaults.object(forKey: Legacy.automaticFallback) != nil {
            settings.playback.automaticFallback = defaults.bool(forKey: Legacy.automaticFallback)
        }
        if defaults.object(forKey: Legacy.preferHardsub) != nil {
            settings.playback.preferHardsub = defaults.bool(forKey: Legacy.preferHardsub)
        }
        if defaults.object(forKey: Legacy.autoplayNext) != nil {
            settings.playback.autoplayNext = defaults.bool(forKey: Legacy.autoplayNext)
        }
        if defaults.object(forKey: Legacy.includeAdult) != nil {
            let adult = defaults.bool(forKey: Legacy.includeAdult)
            settings.discover.hideAdult = !adult
            settings.search.hideAdult = !adult
            settings.privacy.hideAdultEverywhere = !adult
        }
        if defaults.object(forKey: Legacy.saveHistory) != nil {
            let save = defaults.bool(forKey: Legacy.saveHistory)
            settings.privacy.saveHistory = save
        }
        settings.sanitize()
        return settings
    }
}
