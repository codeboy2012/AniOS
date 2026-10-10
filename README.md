# Ani for iOS

Ani.pm as a native iOS shell (WKWebView-based, GoNative/Median runtime).

## Compatibility

**Minimum iOS: 15.5** (device build, arm64, `com.ani.pm.ios`). The target is not raised to make compilation easier; every newer API call is availability-gated with an iOS 15.5-compatible fallback.

### Compatibility matrix (tested via 4-device CI matrix + 12-test suite)

| Capability | iOS 15 | iOS 16 | iOS 17 | iOS 18 | iOS 19+ | iOS 26+ |
|---|---|---|---|---|---|---|
| App launch / initialization | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Root controller / navigation | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| WKWebView creation/config | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Media playback (`WKAudiovisualMediaTypeNone` pin) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Fullscreen video (Element Fullscreen) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Touch interaction | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Rotation / landscape | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Safe areas / Dynamic Island (full-bleed, `viewport-fit=cover` preserved) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Downloads / popups / external links | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| JavaScript bridges / messaging | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Content blocking (WKContentRuleList, iOS 10+ API) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Background/foreground quiescence | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Auth/session persistence | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Liquid Glass title (iOS 26 UI) | ❌ n/a | ❌ n/a | ❌ n/a | ❌ n/a | ❌ n/a | ✅ (compat mode honored via `UIDesignRequiresCompatibility`) |

Device classes: iPhone SE (non-notch), Home-button iPhones, notch iPhones, Dynamic Island iPhones (all Pro sizes), iPads (portrait + landscape + split view). Top-area and Dynamic Island behavior is geometry-adaptive — the shell never assumes an island or notch exists (see `LEANSafeAreaDiagnostics`).

Verifying on-device: install the unsigned IPA with [SideStore/AltStore](https://sidestore.io/), [LiveContainer](https://github.com/LiveContainer/LiveContainer), or a provisioned Xcode build.

## Releasing a new IPA (Build & Release workflow)

1. Go to **Actions → Build & Release IPA → Run workflow**
2. Enter:
   - `version` — e.g. `1.0.1` (must be X.Y.Z)
   - `build_number` — `auto` (derives from tags) or explicit integer
   - `release_notes` — text for the GitHub Release
   - `run_tests` — `true` (recommended) runs the 4-device test matrix first; the release aborts if any device fails
3. Click **Run workflow**.

The workflow regenerates the project via Tuist with the exact requested
`MARKETING_VERSION`/`CURRENT_PROJECT_VERSION`, builds a Release device
archive, packages and validates the IPA (bundle id, version/build
consistency, min OS 15.5, arm64), computes
the SHA-256, creates the `vX.Y.Z` tag and a GitHub Release containing the
IPA + `SHA256SUMS.txt` + notes (version, commit, expected checksum).

The tag, release, IPA filename, bundle values and SHA-256 are validated to
agree before anything is published; mismatches fail the build.

### Emergency / manual build (if Actions is unavailable)

On any macOS machine with Xcode + Tuist:

```bash
git clone https://github.com/codeboy2012/Ani.pm && cd Ani.pm
git checkout <release-tag>

# regenerate project with the versions you want:
TUIST_PROJECT_NAME=Ani TUIST_TARGET_NAME=Ani \
TUIST_BUNDLE_ID=com.ani.pm.ios \
TUIST_MARKETING_VERSION=1.0.1 TUIST_PROJECT_VERSION=5 \
TUIST_APP_NAME=Ani tuist generate

xcodebuild -workspace Ani.xcworkspace -scheme Ani -configuration Release \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  -derivedDataPath build

mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/Ani.app Payload/
zip -qry Ani-1.0.1.ipa Payload
shasum -a 256 Ani-1.0.1.ipa
```

Continuous (push-triggered) CI remains `Build unsigned IPA`
(`build-ipa.yml`), which also runs the test matrix on every push.

## Content blocking (native, built-in)

Implemented with **WKContentRuleList** (Apple's supported WebKit content-blocking API,
available since iOS 10, so it works on every supported iOS version). No page-modifying JavaScript is injected.

Categories (each a bundled JSON resource, independently toggleable, all default **ON**):

| Category | Resource | Targets |
|---|---|---|
| `ads` | `blocker-ads.json` | DoubleClick, AdSense/AdServices, PubMatic, Rubicon, Criteo, Taboola, Outbrain, Amazon ads, Adnxs, OpenX, and the ani.pm-observed popunder/redirect ad loader (`d318g7p3azvr44.cloudfront.net/?zapgd=…`, classified as advertising by the site's own loader script). |
| `trackers` | `blocker-trackers.json` | Google Analytics/Tag Manager, Cloudflare Insights beacon, Scorecard, QuantCast, Hotjar, Clarity, Mixpanel, Segment, Amplitude, Chartbeat, NewRelic, Sentry ingests, StatCounter etc. — cross-site analytics beacons. |
| `popups` | `blocker-popups.json` | Popup/popunder infrastructure domains (PopAds, PopCash, ExoClick, JuicyAds, Hilltop, Adcash, Adsterra, Monetag, TrafficJunky etc.). |

**Never blocked** (explicit runtime allowlist in `LEANContentBlocker`, enforced before any rule applies): anything on `ani.pm` (first-party API/auth/media/metadata) and `settlar.io` (the player integration the site's own CSP whitelists in `frame-src`). Every rule is domain-targeted (`if-domain`); there are no catch-all rules, so the anime player, subtitles, seeking, episode switching and login are structurally unaffected.

Toggles live in **sidebar → "Content Blocking"** (ads / trackers / popups), persist in `NSUserDefaults`, and apply instantly to all live web views by swapping rule lists — pages are never reloaded and cookies/storage are untouched, so logging in state and sessions survive toggling.

## Popup and new-window policy (native)

Page JavaScript is not patched: the bundled `customJS` no longer replaces
`window.open`, cancels anchor clicks, or deletes elements by name, so an
interstitial's own completion/close handlers are able to run.

What handles a new window depends on `general.enableWindowOpen` in
`appConfig.json` (currently `false` in the shipped config):

- **Shipped configuration (`enableWindowOpen: false`, single window):** WebKit
  cancels every `target=_blank`/`window.open` action in
  `decidePolicyForNavigationAction:`, and the shell routes the request through
  `handleNewWindowRequest:` → the app's own URL rules
  (`navigation.regexInternalExternal`, whose first rule blocks all non-`ani.pm`
  URLs). First-party destinations load in the shell; configured `blocked` rules
  are terminal, are never retried through the window handler, and cannot create
  a redirect loop.
- **`enableWindowOpen: true`:** new windows reach WebKit's UI-delegate boundary,
  where `LEANPopupGuard` decides. Script-initiated third-party windows are
  rejected without presenting an alert or changing the current page;
  first-party script windows route through the shell; user-activated new
  windows open one managed in-app browser at a time (5 allowed per rolling
  60 seconds). That browser shares the app's normal website data store but
  receives a fresh user-content controller with no Ani native bridge; HTTP(S)
  origins are confirmed before loading and again when the page navigates to
  another origin, and non-web schemes and popup chains are rejected. Screen
  Time restrictions remain enabled.

`LEANPopupGuard` is a policy-only object (it creates no WebKit objects), so its
full decision matrix is unit-tested directly; the managed-browser lifecycle is
tested through `LEANWindowsManager` even though the shipped config does not
select that path.

The loading spinner is presentation-only: it never disables web-view touches.
Successful loads, failures and cancellations all terminate the loading state;
slow requests retain the existing page's touch and accessibility behavior.

## Screen Time behavior and diagnostics

Ani uses a normal persistent `WKWebView` data store so login and site sessions
continue to work. Website usage attribution, website App Limits and Content &
Privacy restrictions are OS-managed; the app does not suppress usage recording,
change cookies/storage to affect attribution, disable restrictions, or infer a
restriction from undocumented WebKit error codes. The Settings UI may report a
website alongside the app, and Ani cannot promise app-only attribution.

`LEANScreenTimeReporter` records only public observable status: the iOS 26+
`WKWebView.isBlockedByScreenTime` signal when available, whether the data store
is persistent, and an unclassified navigation error domain/code. It never logs
full URLs or query strings. The Content Blocking menu's **About Screen Time**
item explains that restriction settings are managed by the authorized device
owner or guardian. Any App Limit or web-content filtering stays in force.

For physical-device verification, compare ordinary browsing with a website App
Limit configured by the device owner. Confirm the system-provided blocked state
and that the app does not attempt to bypass it. Screen Time usage attribution
itself cannot be verified or changed through this diagnostics API.

## Investigated console messages (dispositions)

| Console message | Verdict | Action |
|---|---|---|
| `ERR_BLOCKED_BY_CLIENT — static.cloudflareinsights.com/beacon.min.js` | Cross-site analytics beacon | Intentionally blocked by `blocker-trackers.json`. Not a bug. |
| `ERR_BLOCKED_BY_CLIENT — d318g7p3azvr44.cloudfront.net/?zapgd=…` | Popunder/ad loader the site itself injects (`window.__anipmPopAd=1`) | Intentionally blocked (`blocker-ads.json` + `blocker-popups.json`). Removing the block would restore popunders; won't do that. |
| `GET /api/manga/library 503` | **Server-side**: every UA gets identical `503 {"error":"Manga is down for maintenance","code":"MAINTENANCE"}` with `retry-after: 3600`; the anime feed endpoint returns 200 simultaneously | Not an app bug. Nothing for the shell to fix; the site will bring manga back. |
| `beforeinstallprompt … preventDefault()` | Originates from ani.pm's PWA code inside the web page | Harmless in a native app (no PWA install prompt exists on iOS); website-side. Left as is. |
| `Unrecognized feature: 'airplay'` | WebKit ignores an iframe `allow` permission it doesn't implement; playback unaffected | Harmless console noise; website-side. No native AirPlay code added. |
| `allow takes precedence over allowfullscreen` | iframe markup warning from the remote player | Website-side, no functional impact in-app. |
| `postMessage target origin ('https://embed.settlar.io') ≠ 'https://ani.pm'` | Player integration quirk inside the embedded player; WebKit logs it when the iframe posts to a mismatched window | Website-side. Deliberately NOT "worked around" by relaxing origin checks. |
| CSP violation for cloudflareinsights in embeds | The remote embed's own CSP blocks the beacon we already block at rule level | Intentional; no native change. |
| Preload warning (cover image) | Site's own `<link rel=preload>` heuristic warning | Harmless; website-side. |

## Test suite

The `AniTests` diagnostic suite runs on every push and every release against
the **live** `https://ani.pm` on a 4-device simulator matrix (Dynamic Island
iPhone, notch iPhone, non-notch phone, iPad). Markers in `test.log`:

- `[Perf]` launch milestones; `[PerfDiag]` perf evidence
- `[MediaDiag]` media/touch lifecycle (playback, touch matrix, fullscreen)
- `[CompatDiag]` web platform surface (storage, dialogs, fullscreen API)
- `[SafeAreaDiag]` safe-area/Dynamic Island geometry (env == native insets)
- `[LifeDiag]` idle quiescence (poller terminated, memory flat, cycles inert)
- `[BlockDiag]` popup policy matrix, rule-resource validation, allowlist, settings round-trip
- `[ScreenTimeDiag]` public App Limit status and persistent-store diagnostics; no attribution claim

## Security notes

- Secrets: none in the bundle. `GoogleService-Info.plist` is the site's public Firebase config (public by design, not a secret).
- Debug logging: lifecycle/blocker logs are prefixed and non-sensitive (URL paths, never cookies/tokens).
- The native JS bridge only accepts `median://`/`gonative://` navigations and script messages from web content; content blocking adds no new native surface.
- Automated push builds: every push to main touching the iOS project automatically tests, builds, validates and publishes an IPA (see the Auto IPA workflow; official versioned releases remain manual via Build & Release IPA).
