# Settings

AniOS 2.2 uses one typed, versioned model, one store and a declarative catalog.
This document is the reference for what exists, how it is stored, and what is
deliberately absent.

## 1. Numbers

| Metric | Value |
| --- | --- |
| Categories | 9 |
| Rows | 108 |
| Value controls (toggle, choice, number, text) | 90 |
| Action rows | 9 |
| Navigation rows | 5 |
| Information rows | 1 |
| External-link rows | 3 |

Per category:

| Category | Rows | Controls |
| --- | --- | --- |
| Appearance | 12 | 12 |
| Playback | 31 | 31 |
| Home Screen | 10 | 10 |
| Discover & Search | 12 | 11 |
| Storage & Data | 9 | 6 |
| Privacy | 11 | 7 |
| Accessibility | 9 | 9 |
| Developer | 9 | 4 |
| About | 5 | 0 |

A row is only present if something reads it. Action rows run real code: cache
clears, exports, library clears and resets. Technical values that no longer
have a user-facing control remain in the stored model so older installations
decode and migrate safely, but they are not listed in Settings.

## 2. Model

```
AppSettings
├── schemaVersion: Int = 3
├── appearance: AppearanceSettings
├── home: HomeSettings
├── discover: DiscoverSettings
├── search: SearchSettings
├── playback: PlaybackSettings
├── network: NetworkSettings
├── domains: DomainSettings
├── privacy: PrivacySettings
├── accessibility: AccessibilitySettings
├── storage: StorageSettings
├── advanced: AdvancedSettings
├── account: AccountSettings        // stored only; no account screen
└── sanitize()
```

- Every choice is a `String`-backed enum conforming to `SettingEnum`, which adds
  `displayName`, a documented `fallback`, and a **non-throwing decoder**: an
  unknown value from a newer build becomes the fallback instead of discarding
  the entire blob.
- `sanitize()` clamps every numeric range (corner radius, timeouts, retries,
  quality, subtitle scale, history caps, cache sizes) on load and before save.
  A hand-edited or corrupted blob cannot put the app into an invalid state.
- `AppSettings.accentColor` resolves the accent choice; `AppSettings.allowsAdult`
  equivalents live on the store so the privacy master switch is applied in one
  place.

## 3. Storage

One key, one blob:

| Key | Contents |
| --- | --- |
| `ani.settings.v2` | JSON-encoded `AppSettings` (blob key kept for compatibility) |
| `ani.settings.schema` | schema version, currently 3 |

Legacy 1.0 keys (`ani.settings.appearance`, `.preferredAudio`, `.automaticFallback`,
`.preferHardsub`, `.includeAdult`, `.autoplayNext`, `.saveHistory`,
`.playerControls`) are read once when no blob exists, mapped into the model
(including `includeAdult` → `discover.hideAdult`, `search.hideAdult` and
`privacy.hideAdultEverywhere`), then left untouched. The first launch after the
update writes the blob; later launches never consult the legacy keys, so a stale
legacy value cannot override a newer choice.

`SettingsStore` is `@MainActor @Observable`; it publishes `values`, persists on
every mutation, and exposes `binding(_:)` for any key path. Because there is one
value, a settings change is a single SwiftUI invalidation, not a fan-out of
independent `@AppStorage` observers.

Schema 2 to 3 moves duplicate values onto their remaining control: the old
appearance text scale becomes Accessibility text size, animation speed becomes
Reduce Motion, opaque panels become Reduce Transparency, either old adult filter
enables the single privacy master, and `verifyOnLaunch` becomes automatic host
fallback. Stored keys are not deleted.

## 4. Reactive behaviour

`RootView` observes `settings.values` once and calls a single
`applyConfiguration()`:

1. `AppServices.apply(settings)` reconfigures the catalogue (host, policy, feed
   lifetime), artwork loader (host, cache limits, timeouts, retries, rewrite
   policy, low-data mode), diagnostics (category switches, retention, title
   redaction) and search history (enabled, limit).
2. `LibraryStore.configure` applies history recording, retention days,
   finished-episode pruning, launch pruning and the entry cap.
3. A domain change additionally invalidates the catalogue cache and the artwork
   memory cache, so no screen can show the previous host’s data under the new
   host’s name.

The design system reads a resolved `AniTheme` from the environment, so individual
components never query the store.

## 5. Validation rules worth knowing

| Domain | Rule |
| --- | --- |
| Custom domain | Bare DNS name only. `http://`, ports, paths, credentials, query strings and single-label hosts are rejected. HTTPS is always used. Opt-in switch required. |
| Supported fallback | Only `ani.pm`, `ani.vg`, `ani.nz`. A failed host is never replaced by an unrelated domain. |
| Retries | 0–5 for API, 0–3 for artwork; only retryable failures, with growing delay. |
| Cache | Memory 8–256 MB, disk 0–1024 MB, entries 50–800. A change rebuilds the artwork session and drops the old cache. |
| Resume | Positions below the threshold are ignored; an episode at ≥90 % restarts when “Restart finished episodes” is on. |
| History | 50–1000 entries; retention 0–365 days; optional prune of finished episodes on launch. |
| Subtitles | Scale 0.8–2.0, background opacity 0–1. |
| Player | Seek step 5–60 s, ready timeout 10–120 s, speed 0.25–4×, quality from the documented ladder only. |
| Diagnostics | 50–2000 entries, local memory only. |

## 6. Actions (all real)

| Row | Effect |
| --- | --- |
| Clear search history | Empties `SearchHistoryStore`. |
| Clear viewing history / favourites | Empties the local library file. |
| Clear artwork cache / URL cache | Drops the in-memory image cache and the shared `URLCache`, then reconfigures the artwork session. |
| Clear diagnostics | Empties the in-memory diagnostics actor. |
| Test the active host | One documented `/top?limit=1` probe with measured latency. |
| Restore the default host | Rewrites `domains` to defaults and clears caches. |
| Export diagnostics / settings / library | Produces JSON through `fileExporter`. |
| Reset all settings | Replaces `AppSettings` with defaults and persists. |
| Clear all local data | Library, search history and diagnostics; it never touches Ani.pm. |

## 7. Deliberately absent

The brief listed categories that Ani.pm cannot support. They are not shown as
disabled controls; there is no row at all, and this table is the explanation.

| Category | Why it is absent |
| --- | --- |
| Account / sign-in / sync | Ani.pm publishes no third-party authentication, so the former account placeholder was removed. See `AUTHENTICATION.md`. |
| Notifications | AniOS has no push registration or local scheduling; showing airing/quiet-hours switches would do nothing. |
| Analytics preferences | There is no analytics of any kind to opt out of. The Privacy footnote says so. |
| Cloud watch history / favourites | No viewer API exists. Local export is offered instead. |
| “Ad-free” toggle | Ani.pm offers no ad-free configuration for the embed; hiding the player’s own content is forbidden by its terms. The popup policy is a navigation policy, not an ad blocker. |
| Arbitrary API base URL | Only supported Ani.pm hosts or a validated custom DNS name; no insecure URLs. |

## 8. Platform notes

- iPhone: rows are full-width inside glass cards; the catalog is the only
  surface, so there is no second copy of a control.
- iPad: the catalog uses a readable max width (980 pt) and the same rows; the
  Settings section participates in the top section bar like every other section.
- macOS: the same rows appear in the detail pane of the split view; menu pickers
  and steppers use native AppKit-backed controls, keyboard navigation works, and
  the window has a sensible default size (1180 × 780).

## 9. Testing

`AniOSTests/AppBehaviorTests.swift` covers:

- lenient decoding of unknown enum values;
- `sanitize()` clamps for appearance, playback, network and accessibility;
- one-time legacy migration and blob precedence on the second launch;
- schema-2 to schema-3 migration of duplicated appearance, playback, adult and
  host preferences;
- catalog counts, unique IDs and the single privacy master switch;
- reset-to-defaults persistence.

`StorageTests` keeps the original favourites/history persistence tests, now
against the new library configuration.
