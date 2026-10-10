# Ani for iOS

Ani.pm as a native iOS shell (WKWebView-based, GoNative/Median runtime).

## Compatibility

**Minimum iOS: 15.5** (device build, arm64, `com.ani.pm.ios`). The target is not raised to make compilation easier; every newer API call is availability-gated with an iOS 15.5-compatible fallback.

### Compatibility matrix (tested via the 4-device CI simulator matrix)

| Capability | iOS 15 | iOS 16 | iOS 17 | iOS 18 | iOS 19+ | iOS 26+ |
|---|---|---|---|---|---|---|
| App launch / initialization | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Root controller / navigation | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| WKWebView creation/config | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Media playback (`WKAudiovisualMediaTypeNone` pin) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Fullscreen video (Element Fullscreen) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Touch interaction | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Rotation / landscape | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Safe areas / Dynamic Island (content below the system top area, `viewport-fit=cover` preserved) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Downloads / popups / external links | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| JavaScript bridges / messaging | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| No app-imposed blocking or injection (clean container) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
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

## What the shell does NOT do (no custom interference)

Ani is a website container. It does not block or rewrite the site to make it
behave differently from a browser, and it does not conceal browsing activity.

Removed deliberately, with regression guards in `LEANCustomInterferenceRemovalDiagnostics`:

| Removed | Why |
|---|---|
| `LEANContentBlocker` + `blocker-ads.json` / `blocker-trackers.json` / `blocker-popups.json` (WKContentRuleList ad/tracker/popup rule lists) | Domain block lists are not the app's job; they change what the website loads. |
| The native popup policy (`LEANPopupGuard`: gesture gating, blocking of script-initiated third-party windows, in-page rerouting of first-party ones, 5-per-60s rate limit and a 120s flood cooldown) | Suppressing, rerouting or rate-limiting the site's windows is exactly the interference this shell must not perform. |
| `navigation.regexInternalExternal` — the "Block All External URLs" rule plus a catch-all `.*` → `blocked` **default-deny** rule | It blocked every destination outside `ani.pm`, i.e. ordinary navigation to other domains. It now ships **inactive with an empty rule list**. |
| The "anything that is not the initial host goes to Safari" fallback in `LEANRegexRulesManager` | Ordinary HTTP/HTTPS navigation to other domains now stays in the shell. |
| The remote `script.customJSUrl` (a third-party `custom_js.js` fetched and injected at runtime) | The app must not inject remote JavaScript into the site. |
| The bundled page-modifying `customJS` (which replaced `window.open`, cancelled anchor clicks and deleted popup-named elements) | Those handlers are what an interstitial's own completion/close code depends on. The bundled `customJS`/`iosCustomJS`/`customCSS`/`iosCustomCSS` now contain no executable statements at all (asserted). |

What remains injected is the app's documented native bridge
(`GoNativeJSBridgeLibrary`, gated by `general.injectMedianJS`) and the viewport
merge script. Neither touches the page's navigation, DOM or styles beyond what
the site asks for.

`/api/manga/library 503` and the other website-side console messages documented
below are now visible in the app exactly as they are in a browser — the shell no
longer hides any of them.

## Popup and new-window handling (WebKit delegates)

New windows are handled the way WebKit intends, with no app-specific policy on
top:

- `general.enableWindowOpen` is `true`, so `target="_blank"` links, form
targets and script `window.open()` reach
  `webView:createWebViewWithConfiguration:forNavigationAction:windowFeatures:`
  instead of being cancelled in `decidePolicyForNavigationAction:`.
- `WKPreferences.javaScriptCanOpenWindowsAutomatically` is enabled, because
  WKWebView's default turns a script `window.open()` into `null` — an app-level
  suppression of ordinary website behavior.
- `LEANWindowsManager` hosts the window WebKit asks for, built from **WebKit's
  own configuration** (same process pool, website data store and preferences, so
  cookies/auth carry over) with a fresh user-content controller so the site's
  window does not receive the app's privileged native bridge.
- The only thing policed is the URL scheme: `javascript:`, `file:`, `data:`,
  `blob:` and vendor app schemes are refused rather than executed or handed to
  the system. `about:blank` is honoured because WebKit creates windows on it
  before the real navigation follows.
- Chained window requests from inside the managed window are followed in that
  window rather than dropped; the window is never multiplied out of control.
- There is no consent alert, no rate limit and no cooldown, so a cancelled or
  blocked popup can never leave the user trapped behind a modal.
- Closing is deterministic and idempotent: the window is dismissed
  unconditionally and without animation, so it cannot be stranded on screen.

WebKit, the website, network conditions and iOS restrictions can still affect
whether a given popup works — the shell simply no longer adds a reason for it to
fail.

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
full URLs or query strings. The sidebar's **About Screen Time** item explains
that restriction settings are managed by the authorized device owner or
guardian. Any App Limit or web-content filtering stays in force.

For physical-device verification, compare ordinary browsing with a website App
Limit configured by the device owner. Confirm the system-provided blocked state
and that the app does not attempt to bypass it. Screen Time usage attribution
itself cannot be verified or changed through this diagnostics API.

## Investigated console messages (dispositions)

| Console message | Verdict | Action |
|---|---|---|
| `static.cloudflareinsights.com/beacon.min.js` | Cross-site analytics beacon the site loads | Loads normally: the shell no longer blocks it. Website-side choice, not an app bug. |
| `d318g7p3azvr44.cloudfront.net/?zapgd=…` | Popunder/ad loader the site itself injects (`window.__anipmPopAd=1`) | Loads normally: the shell no longer blocks it. This is a website decision; the app does not suppress site advertising. |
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
- `[SafeAreaDiag]` layout: content below the system top area, opaque non-interactive strip, env == native insets
- `[LifeDiag]` idle quiescence (poller terminated, memory flat, cycles inert)
- `[PopupDiag]` `target="_blank"` and `window.open()` produce real secondary WebKit windows; scheme policing; deterministic close; recovery
- `[RemovalDiag]` no blocker/popup-policy classes or rule resources exist, appConfig ships no deny-list, injected JS/CSS contains no page-modifying code
- `[ScreenTimeDiag]` public App Limit status and persistent-store diagnostics; no attribution claim

## Security notes

- Secrets: none in the bundle. `GoogleService-Info.plist` is the site's public Firebase config (public by design, not a secret).
- Debug logging: lifecycle/navigation logs are prefixed and non-sensitive (URL paths, never cookies/tokens); rejected window schemes are logged without the destination.
- The native JS bridge only accepts `median://`/`gonative://` navigations and script messages from web content; it is never installed into a site-opened window.
- Automated push builds: every push to main touching the iOS project automatically tests, builds, validates and publishes an IPA (see the Auto IPA workflow; official versioned releases remain manual via Build & Release IPA).
