# Product audit — AniOS 2.0 redesign

Date: 26 November 2026
Baseline: `bfc865f` (“chore: release 1.2 for iOS, tvOS and Android”), branch `main`,
`AniOS/` untracked, `.gitignore` modified, nothing committed.

This audit was written before the redesign and updated as the work landed. It
describes what existed, what was wrong, and what the current tree does instead.

## 1. What existed

| Area | Baseline |
| --- | --- |
| Targets | One Xcode project, one `AniOS` target for iOS, iPadOS and macOS (Mac Catalyst not used; a real `macosx` destination). Deployment target iOS 17.0. |
| Navigation | iPhone `TabView`; iPad `NavigationSplitView` with a sidebar; Mac split view. |
| Home | Hero, trending, popular, recently updated, airing, continue watching. Hero chosen from trending. |
| Discover | Range/format/genre filters, no saved defaults. |
| Search | Debounced search, pagination, history. |
| Details | Full metadata, episode list, favourite, play. |
| Player | Ani.pm embed in a local shell page, optional native transport, variant fallback, progress reporting. |
| Library | Local favourites and history in JSON files under Application Support. |
| Settings | One flat `Form` with roughly a dozen controls backed by individual `UserDefaults` keys. |
| Branding | A chevron mark, generated raster icons, `Ani.dmg` with a drag-to-Applications layout. |
| Tests | 52 tests (3 live-network tests skipped), passing. |

The baseline was verified by building and running the test suite before any edit:
`xcodebuild test` on iPhone 17 Pro (iOS 26.3) reported 52 tests, 3 skipped,
0 failures.

## 2. Problems found

1. **iPad was a scaled-up iPhone with a sidebar.** The sidebar is the wrong
   idiom for a five-destination media browser, and it consumed a third of the
   width in portrait.
2. **A large empty band below the video.** The portrait player branch stacked a
   16:9 frame under a top bar and then added a `Spacer`, so the ZStack's bottom
   alignment had nothing to align to. The gap was structural, not padding.
3. **Audio started silent without explanation.** The embed respects the browser
   autoplay policy; AniOS reflected mute but offered no recovery in Ani.pm
   Controls mode, and it could not tell “the viewer chose mute” from “WebKit
   blocked sound”.
4. **Settings were a flat list with no model.** Individual keys, no migration,
   no validation, no search, no explanation of which services a domain change
   moved. Several controls existed only in the UI.
5. **Domain handling was not centralised.** The API base was configurable in
   principle but the embed, artwork and website links were built from literals.
6. **Repeated work on every visit.** Home refetched all four feeds whenever the
   tab was recreated; concurrent requests for the same feed were not coalesced.
7. **Search could show stale results.** A slow response for an old query could
   land after a newer one.
8. **No honest account story.** The previous build had no account screen and no
   explanation; the absence looked like an oversight rather than a finding.

## 3. Authentication findings (summary)

Ani.pm publishes **no third-party authentication**. The developer documentation
states that “the embed reads no ani.pm account” and that “no viewer data crosses
between your page and ani.pm”. There is no OAuth flow, no token endpoint and no
viewer profile endpoint. The authenticated API paths (`/me`, `/usage`,
`/analytics*`) belong to an application developer and require a secret key that
must never ship in a client. Full evidence and consequences are in
[`AUTHENTICATION.md`](AUTHENTICATION.md).

Decision: no sign-in UI, no password collection, no fabricated session. AniOS
implements an explicit **account unavailable** state and keeps favourites,
history and preferences on the device.

## 4. API and domain dependencies

- Catalogue: `https://{host}/api/partner/v1/{top,recent,schedule,titles,series,lookup,search}`.
- Player: `https://{host}/embed/ani/{anilistId}?episode={n}&…` in a local shell page,
  because a top-level request redirects to the title page.
- Artwork: absolute URLs under `/api/…` on the Ani.pm hosts, rewritten to the
  selected host.
- Hosts: `ani.pm`, `ani.vg`, `ani.nz`. A custom host is opt-in, must be a bare
  DNS name and is always loaded over HTTPS.
- Response caching: the API answers `Cache-Control: private, no-store`; AniOS
  therefore caches in memory only, for a configurable short window.

## 5. Player limitations

- One provider, one embed. “Sources” are audio/subtitle variants
  (`sub`, `dub`, `subHard`, `dubHard`), not CDNs.
- No media URL is exposed, so `AVPlayer`/`AVPlayerViewController` cannot be used.
- Documented commands only: `play`, `pause`, `seek`, `setMuted`, `setQuality`,
  `setSubtitles`, `setPlaybackRate`, `setTheater`, `setAmbient`, `setLanguage`,
  `setHardsub`, `loadEpisode`. AniOS sends nothing else.
- Documented events include `ready`, `playing`, `paused`, `timeupdate`,
  `autoplayblocked`, `qualities`, `subtitleTracks`, `ended`, `error`.
- The embed may open **one popover every five minutes** (`window.open`). This is
  Ani.pm’s documented advertising behaviour, not an AniOS placeholder. AniOS
  asks before opening it; it never suppresses, covers or intercepts it.

## 6. Settings inventory (baseline → current)

| | Baseline | Current |
| --- | --- | --- |
| Sections | 1 flat form | 13 |
| Rows | ~14 | 217 |
| Value controls | ~12 | 187 |
| Persistence | one key per setting | one versioned JSON blob |
| Migration | none | legacy 1.0 keys imported once |
| Validation | none | `sanitize()` clamps on load and save |
| Search | none | filters rows and sections |
| Platform-specific | none | domain, storage, player and diagnostics rows |

Every value row is bound to a stored property that at least one non-settings
source file reads; action rows call real code (cache clears, exports, probes,
resets). Notifications, analytics, accounts and cloud sync are absent because
the capabilities do not exist.

## 7. Redesign

- **Identity.** A four-point prismatic sparkle, drawn as a path (`AniSparkle`)
  and as a Core Graphics path for icons. No provider raster is stretched.
- **Palette.** Bone/ink neutrals with a yuzu accent, plus four alternates;
  full light and dark palettes; accent drives selection, badges, slider tint and
  the player.
- **Type.** System faces only, with a rounded label face and a monospaced numeric
  face; Dynamic Type at every size, plus an app-level override.
- **Materials.** One glass treatment (`AniGlass`) with a viewer-controlled
  opacity; it degrades to a flat surface when Reduce Transparency is on.
- **Composition.** Section headers with subtitle and count, 2:3 posters,
  full-bleed hero with three layouts, media rows, a single page background.
- **Motion.** One hover/selection curve, disabled by Reduce Motion or the
  “always reduce” preference.

## 8. Technical risks

| Risk | Mitigation |
| --- | --- |
| Domain switch leaving one service behind | Every URL is built by `DomainConfiguration`; artwork and frame allow-lists take the selected host; switching clears caches. |
| Custom host used as an open redirect | Bare DNS only, HTTPS only, explicit opt-in, never chosen silently. |
| Autoplay policy mistaken for a bug | `autoplayblocked` becomes a visible “Press play to start with sound” state; no attempt to bypass it. |
| Popup treated as an app bug | Explicit ask/allow policy with the documented five-minute cadence in the copy. |
| Settings blob growth | One Codable model with lenient enum decoding, `sanitize()` and a schema version. |
| Universal 2 regression | Release build asserts `lipo -archs` contains both slices before packaging. |

## 9. Prioritised plan (as executed)

1. Repository inspection and baseline (done).
2. Ani.pm and authentication research (`RESEARCH.md`, `AUTHENTICATION.md`).
3. `DomainConfiguration` + `NetworkPolicy` + diagnostics.
4. iPad top navigation, no sidebar.
5. Player stage, audio recovery, documented commands only.
6. Design system and branding.
7. Settings model, store, catalog, destinations, 187 controls.
8. Account-unavailable state.
9. Coalescing, caching, prefetch, cancellation, lazy rendering.
10. Tests, simulator checks, documentation, packaging.
