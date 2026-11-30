# AniOS

A native SwiftUI client for [Ani.pm](https://ani.pm), built independently from
the existing Ani iOS, tvOS and Android apps in this repository.

AniOS is not a website wrapper: browsing, search, discovery, details, favourites,
history and settings are native SwiftUI backed by Ani.pm's public Partner API.
Only the video itself is web content, because Ani.pm serves its documented
player embed and never exposes a media URL that `AVPlayer` could use.

- Stable bundle identifier: `com.anipm.anios` (app name **Ani**)
- Pre-release bundle identifier: `com.anipm.anios.beta` (app name **AniOS Beta**)
- Deployment targets: iOS 17.0 (iPhone and iPad), macOS 14.0 (Universal 2)
- Swift 5 / SwiftUI / Swift Concurrency, no third-party dependencies

## Release channels

AniOS ships as two independent applications from one permanent sideloading
source:

| | AniOS Stable | AniOS Pre-Release |
| --- | --- | --- |
| Bundle ID | `com.anipm.anios` | `com.anipm.anios.beta` |
| Display name | Ani | AniOS Beta |
| Xcode configuration | `Release` | `Release-Beta` |
| Contents | Verified stable releases | Beta, development and RC builds |
| Source entry | AniOS | AniOS Pre-Release |

They can be installed together. Different bundle identifiers give each app its
own sandbox, settings and library, and neither uses App Groups or shared
defaults. The two release pipelines update only their own source entry; a beta
build never replaces the stable install. Choose Stable for everyday use and
Pre-Release only for testing. Switching means installing the other app; there is
no in-app channel toggle and no cross-channel data sync. See
[`docs/`](../docs/) and the website's `/docs/channels/` page for the
full guidance, including beta bug reports.

## Features

| Area | What is implemented |
| --- | --- |
| Home | Featured title, Trending (week), Popular (all time), Recently updated, Airing this week (only titles playable on Ani.pm), Continue watching |
| Discover | Range filter (today/week/month/all), genre chips derived from the catalogue, format filter, tolerant of `/top` having no pagination |
| Search | Debounced (300 ms), minimum two characters, paginated with duplicate protection, empty/loading/error states preserved across tab switches |
| Details | Poster, banner, native title, synopsis, score, year/season, format, status, studios, genres, episode list with per-episode audio availability, favourite toggle, recommendation-free related titles from the same genres |
| Player | Two control modes (Settings → Player): the Ani.pm embed's own controls, or AniOS's native transport. Both keep source menu/fallback, retry, episode stepping, progress and history |
| Library | Local favourites and viewing history, resume positions, one "continue watching" entry per title, clear actions |
| Settings | Nine searchable categories: Appearance, Playback, Home Screen, Discover & Search, Storage & Data, Privacy, Accessibility, Developer and About. Typed controls, one adult-content master switch, local-data actions, service-host diagnostics and schema migration |

## Playback: what it really is

Ani.pm runs **one** player. Its embed API exposes audio/subtitle *variants* per
episode — `sub`, `dub`, `subHard`, `dubHard` — not multiple providers. AniOS
therefore implements:

- **Automatic selection** of the preferred variant, with hardsub preference.
- **Automatic fallback** to another advertised variant (for example Dub → Sub,
  soft → burned-in) when the player reports an error or does not become ready
  within 30 seconds — switchable in Settings.
- **Manual selection** from the player's source menu, plus **retry**.
- Clear, separate messages for "no playable source", "player error",
  "timed out", and "offline".

The app frames the embed inside a local shell page because requesting the embed
URL as a top-level document redirects to the title page (see
[`docs/architecture/RESEARCH.md`](../docs/architecture/RESEARCH.md) §3.2). `play`, `pause`, `seek` and
`setMuted` are relayed to the player over its documented `postMessage` protocol
and were verified against the live player.

### Control modes

Settings → Player → Playback Controls decides who owns playback:

- **Ani.pm Player Controls** (default) — the embed is full-bleed and its own bar
  is the only control surface; AniOS floats just a close button, so nothing is
  shown twice. Timeline, volume, subtitles, quality and the episode browser are
  the player's.
- **AniOS Controls** — the app draws play/pause, ±10 s, episode stepping,
  progress, source menu and mute; it sends `play`/`pause`/`seek`/`setMuted` and
  mirrors the clock, quality, subtitle track, mute and episode neighbours from
  the player's state events. Touch inside the frame is off so the two bars
  cannot both be operated, and the documented `episodes=0` parameter removes
  the embed's episode browser.

Ani.pm documents no parameter or command that hides its own control bar, so in
AniOS Controls mode the embed can still paint its bar (most visibly while
paused). AniOS does not hide it with CSS, opaque overlays or DOM access; see
[`docs/architecture/RESEARCH.md`](../docs/architecture/RESEARCH.md) §3.6.

## Build and run

Requirements: Xcode 16 or newer with the iOS 17+ SDK. No signing identity is
needed for the simulator or for an unsigned device build.

```bash
# Simulator
xcodebuild -project AniOS/AniOS.xcodeproj -scheme AniOS -configuration Debug \
  -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath AniOS/build CODE_SIGNING_ALLOWED=NO build

# Run it
xcrun simctl boot "iPhone 17 Pro"
xcrun simctl install booted AniOS/build/Build/Products/Debug-iphonesimulator/AniOS.app
xcrun simctl launch booted com.anipm.anios

# Device builds (unsigned)
./AniOS/tools/make_ipa.sh stable   # Release, com.anipm.anios
./AniOS/tools/make_ipa.sh beta     # Release-Beta, com.anipm.anios.beta

# The script also accepts VERSION and BUILD overrides for CI:
VERSION=2.2 BUILD=5 ./AniOS/tools/make_ipa.sh beta
```

Open `AniOS/AniOS.xcodeproj` in Xcode for device deployment with your own team in
the signing settings. Select the `Release-Beta` configuration to run the beta
identity; the shared `AniOS` scheme serves both.

### Tests

```bash
xcodebuild test -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath AniOS/build CODE_SIGNING_ALLOWED=NO
```

The suite has 76 tests; 73 run without a network and three opt-in integration
tests talk to the live API and player. The live tests are skipped unless
explicitly enabled:

```bash
TEST_RUNNER_ANiOS_LIVE_CHECK=1 xcodebuild test -project AniOS/AniOS.xcodeproj \
  -scheme AniOS -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath AniOS/build CODE_SIGNING_ALLOWED=NO
```

## Project layout

```text
AniOS/
├── AniOS.xcodeproj/            generated; shared scheme "AniOS"
├── AniOS/                      app sources (App, Core, Features, DesignSystem, Resources)
├── AniOSTests/                 unit tests and opt-in live tests
├── Branding/                   master art and generated platform icon sets
├── tools/                      project generator, IPA/DMG scripts,
│                               brand and beta-icon generators
├── build*/                     local derived data (ignored)
└── dist/                       local IPA/DMG output (ignored)

../docs/                        architecture, development, distribution, licensing,
                                platform and release documentation
../website/                     official static site, manifests and release pipeline
```

After adding or removing a Swift file, re-run `python3 AniOS/tools/generate_xcodeproj.py`.

## Website and releases

The official site lives in [`website/`](../website/README.md). It is a static Astro
build with no UI framework: fifteen pages covering the product, both download
channels, platform status, separate stable and pre-release histories, the
dashboard, changelog, installation, channel guidance, sideloading, FAQ, privacy
and project information. It uses the app's ink/bone/yuzu palette and real simulator
screenshots.

The site is **not deployed**: the repository is public but GitHub Pages is not
enabled. Its canonical origin is the `SITE_ORIGIN` build input, defaulting to
`https://codeboy2012.github.io/AniOS`.

One release file (`website/src/data/releases.json`) drives both channel histories
and the download, release and changelog pages. Two manifests are generated from
a real IPA and validated before publication; each contains both apps:

- `/apps.json` — AltStore and LiveContainer (full AltSource).
- `/apps-sidestore.json` — SideStore's stricter, closed schema.

```bash
cd website
npm install

# Stable (preserves the existing beta entry)
CHANNEL=stable IPA_PATH=../AniOS/dist/AniOS-2.0-unsigned.ipa \
  DMG_PATH=../AniOS/dist/Ani.dmg node scripts/generate-source.mjs

# Pre-release (preserves the existing stable entry)
CHANNEL=beta IPA_PATH=../AniOS/dist/AniOS-2.1-beta-unsigned.ipa \
  node scripts/generate-source.mjs

node scripts/validate-source.mjs
npm run build
```

`AniOS/tools/make_ipa.sh` produces either unsigned arm64 IPA. Two workflows keep
the channels separate: `.github/workflows/anios-website.yml` publishes stable
releases and `.github/workflows/anios-prerelease.yml` builds and publishes
pre-releases. Each workflow downloads the other channel's current IPA (and the
stable DMG) so a Pages deployment keeps both downloads working, validates both
bundle identifiers, versions, sizes and SHA-256 values, and deploys only after
the site passes. Every build is unsigned; the sideloader signs it with the user's
Apple ID. No App Store or TestFlight channel exists.

See [`docs/architecture/WEBSITE-RESEARCH.md`](../docs/architecture/WEBSITE-RESEARCH.md),
[`docs/development/DEPLOYMENT.md`](../docs/development/DEPLOYMENT.md),
[`docs/distribution/SIDELOADING.md`](../docs/distribution/SIDELOADING.md),
[`docs/releases/RELEASE-PROCESS.md`](../docs/releases/RELEASE-PROCESS.md) and
[`website/docs/GITHUB-STATS.md`](../website/docs/GITHUB-STATS.md).

## Privacy and security

- No account, no analytics, no telemetry, no third-party SDKs.
- Favourites, history and preferences stay on the device (Application Support and
  `UserDefaults`).
- No API keys are embedded; only Ani.pm's key-less public endpoints are used.
- The web view may only navigate its main frame to `ani.pm`; any attempt to open
  another page is cancelled and offered to the user as an external Safari link.
- Embed URLs are validated against an allow-list of Ani.pm hosts before loading.

## Known limitations

- Favourites and history cannot sync; the public API has no accounts.
- Fallback is between audio/subtitle variants only — Ani.pm has no provider picker.
- Discover is limited to the size of a single `/top` response because the
  endpoint ignores `page`.
- Genres are derived from returned titles; there is no genre endpoint.
- The player shows Ani.pm's own ads/overlays; they are part of the embed, and
  tapping inside it can trigger Ani.pm's ad popover (AniOS blocks the navigation
  and offers to open it in Safari).
- Ani.pm exposes no way to hide its own control bar, so AniOS Controls mode
  cannot remove the embed's chrome entirely (see
  [`docs/architecture/RESEARCH.md`](../docs/architecture/RESEARCH.md) §3.6).
- Playback was verified in the iOS Simulator (see below), not on a physical
  device.

## Verification status

Performed on 2026-11-25/26 with Xcode 26 and an iPhone 17 Pro simulator:

- Debug simulator build: succeeded.
- Unsigned Release device build: succeeded (compiles for `iphoneos`; not installed
  on hardware).
- Unit tests: 69 executed, 3 live tests skipped, 0 failures.
- Live integration tests: 3 passed — search/series/top responses, the embed
  reaching `ready` and playing inside `WKWebView` (Frieren ep. 1, 1080p, English
  subtitles, `timeupdate` advancing), and `pause`/`seek`/`play` commands.
- Both control modes exercised in the simulator with a UI probe: Ani.pm mode
  shows no native transport; AniOS mode paused (clock froze), seeked, unmuted
  through `setMuted`, advanced to episode 2, and laid out correctly in portrait
  and landscape.
- App launched in the simulator and loaded live data (Home featured title,
  Trending row, tab bar).
- Stable and beta installed together on the same iPhone 17 Pro simulator:
  separate bundle identifiers, separate data containers, both launched. The
  beta build reported `AniOS Beta`, version 2.1 (3). Physical-device
  coexistence and an actual AltStore/SideStore install remain unverified.

Not verified: physical-device playback, AirPlay/PiP behaviour, and the
`vostfr`/`ended`/`episodechange` paths.

## Independence and licensing

AniOS lives entirely in `AniOS/` and does not modify the archived
`legacy/ios-v1.2/AniApp.xcodeproj`, the tvOS app, the Android app, shared
sources, or the published v1.2 release.

Original AniOS source is MIT licensed; see the root [`LICENSE`](../LICENSE) and
[`docs/licensing/LICENSE-AUDIT.md`](../docs/licensing/LICENSE-AUDIT.md).
AniOS includes no third-party libraries — Apple frameworks only (SwiftUI,
Foundation, WebKit, UIKit, AVFoundation). Catalogue data, artwork and playback
are provided by Ani.pm under its developer terms; AniOS is an independent client
and is not affiliated with Ani.pm.

---

## 2.0 redesign (November 2026)

This section supersedes the tables above where they differ. The full rationale
is in [`docs/architecture/PRODUCT-AUDIT.md`](../docs/architecture/PRODUCT-AUDIT.md).

### Navigation

- **iPhone** keeps the system tab bar and its five destinations.
- **iPad has no sidebar.** A single top section bar sits in the navigation bar's
  principal position: a glass capsule of the same five destinations, one
  independent navigation stack per section, visible while content scrolls, no
  `NavigationSplitView` anywhere on iOS.
- **macOS** keeps the native source list in the shared split view.

### Player

The portrait layout that produced the empty band below the video is gone. One
full-bleed stage fills the display in every orientation; the old seeded
`VStack` + `Spacer` was the cause, and no negative padding is used. Audio starts
unmuted after a viewer-initiated play; if WebKit blocks audible autoplay the app
shows a “Press play to start with sound” state and an unmute control instead of
silently muting. Mute is synchronised with the embed through the documented
`setMuted` command and its `muted` state; the preference is remembered only when
the viewer changes it deliberately. The popup policy is ask/allow (one popover
per five minutes is Ani.pm's documented cadence); nothing is suppressed.

### Settings

217 rows in 13 sections, 187 value controls, all bound to stored values with a
read site. One versioned JSON blob, lenient enum decoding, `sanitize()` clamps,
legacy-key migration, search, and real actions (cache clears, exports, probes,
resets). See [`docs/architecture/SETTINGS.md`](../docs/architecture/SETTINGS.md).

### Domains

One `DomainConfiguration` derives the API base, embed origin, artwork rewriting,
website links and probe URLs for `ani.pm`, `ani.vg` and `ani.nz`. A custom host
is opt-in and validated as a bare DNS name (HTTPS only). Switching hosts clears
the per-run catalogue cache and the artwork cache; favourites and history are
untouched.

### Account

Ani.pm publishes no third-party sign-in, so AniOS shows a clearly labelled
**account unavailable** state and stores the library locally. It never collects
an Ani.pm password and never claims synchronisation. See
[`docs/architecture/AUTHENTICATION.md`](../docs/architecture/AUTHENTICATION.md).

### Branding

The app mark is a four-point prismatic sparkle, drawn as a path in the interface
and as a Core Graphics path for every raster. The 1024 px master was regenerated
from that geometry (not stretched from the 512 px favicon) for iOS, iPadOS,
macOS, watchOS store art and Android legacy/adaptive icons. Ani.pm's own icon is
used for identification only and is not redistributed.

### Verification

- Unit tests: **69 executed, 3 skipped (live network), 0 failures** on
  iPhone 17 Pro (iOS 26.3).
- iPad: launched on iPad Pro 11-inch (M5), iOS 26.3; top section bar present,
  no sidebar, live catalogue rendered.
- macOS: Universal 2 release build produces `x86_64 arm64`.
- `Ani.dmg`: rebuilt, 4.3 MB, both architectures inside, Applications symlink
  and Finder layout verified.
- Not verified: physical devices, Apple Silicon execution, notarisation.
