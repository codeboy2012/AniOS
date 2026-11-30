# Ani iOS wrapper (legacy v1.2)

This is the archived v1.2 iOS wrapper, preserved at `legacy/ios-v1.2/`. It is
not part of AniOS 2.x and is not actively maintained.

## Legacy release screenshots

- [iPhone, offline error screen, light](../../docs/assets/screenshots/v1.2/iphone-offline-light.png)
- [iPhone, offline error screen, dark](../../docs/assets/screenshots/v1.2/iphone-offline-dark.png)
- [iPhone, iOS 26.3](../../docs/assets/screenshots/v1.1/iphone-ios-26.3.png)
- [iPad, iPadOS 26.3](../../docs/assets/screenshots/v1.1/ipad-ipados-26.3.png)
- [Apple TV companion, tvOS 26.2](../../docs/assets/screenshots/v1.1/apple-tv-tvos-26.2.png)

A SwiftUI app with a full-screen WKWebView for Ani. The site content extends behind the transparent system status area, including the Dynamic Island safe area on supported iPhones. The app uses the site's icon for its Home Screen icon and includes the matching favicon files for the site's active domains.

Version 1.2 (build 7) adds validated page loads, a redesigned native error screen with automatic retry, the new primary domain, a corrected fallback ad blocker with cosmetic element hiding, and Apple's App-Bound Domains for the web view.

## Domains

Ani's primary domain is **`anipm.pk`**. The app starts there and only falls back to Ani's other live content domains — `ani.nz`, `ani.vg`, then `ani.pm` — when a page cannot be loaded. Each host is tried at most once per attempt, so fallback cannot loop. The old `ani.pm` address now serves a move notice instead of the site; if the app ever lands on it, it says so and offers `anipm.pk`.

The live-domain list is verified against Ani's own domain notice (`/assets/domainsNotice-*.js`), which marks `anipm.net`, `anipm.org`, `anipm.xyz`, `anipm.live` and `anipm.online` as inactive backups, so the app does not use them. The in-app announcement links to `https://anipm.pk/`, and Ani's official status page (`https://anipm.tv/`, verified) is used for "is the site down?" checks. The site does not publish a separate domain-list URL, so none is invented.

iOS no longer picks a domain from the device region; the Android and tvOS projects are unchanged and still use their regional mapping.

## App-Bound Domains

The app opts in to Apple's [App-Bound Domains](https://webkit.org/blog/10882/app-bound-domains/), a WebKit privacy and navigation restriction.

- `AniApp/Info.plist` declares exactly four domains under `WKAppBoundDomains`: `anipm.pk`, `ani.nz`, `ani.vg` and `ani.pm`.
- The app's only web view configuration (`AniWebView.makeConfiguration()`) sets `limitsNavigationsToAppBoundDomains = true` before the web view is created; the flag cannot be changed afterwards.

Declaring the list on its own would put every web view in the app into WebKit's stricter default mode, where JavaScript injection, custom content, cookie access and message handlers are denied for non-app-bound pages. Setting the flag restores those APIs *only* for Ani's own pages, so the injected page script, the ad-blocking and cosmetic rule lists, cookies and the `document.title` check keep working exactly as before.

Apple matches the list by registrable domain, so Ani's subdomains — including the `mcdn.ani.pm` media/asset host — are app-bound and need no entry of their own. Third-party resources are deliberately **not** listed: `embed.settlar.io` (the video player), artwork, scripts and ad hosts. App-bound domains restrict top-level navigation, not subframes, images, scripts, fonts or media, so the player and thumbnails load as they did. Listing a third-party host would only widen where the app may navigate.

### Navigation outside the allowlist

- A main-frame navigation to a host outside the list is refused, including redirects and `window.open`, because WebKit checks app-bound domains below the app's navigation delegates.
- A tap on an outside link is opened in the user's browser with `UIApplication.open`; the restricted web view stays on Ani and never loads the outside page.
- Script-driven navigations and redirects to outside hosts are ignored so the current page stays intact. Only the host is logged, never the full address, query or cookies.
- A rejection that happens before any page is shown (for example the `-AniStartURL` test hook pointing at an outside site such as `example.com`) gets its own explanation, "Ani stays inside its own sites". It is never reported as a network or offline failure, never triggers the live-domain fallback, and is never retried on the blocked host — both "Try Again Now" and the automatic retry return to `anipm.pk`.

This is a WebKit restriction, not a Screen Time feature. It does not hide Ani from Screen Time, does not stop iOS from recording website activity in Ani, and is not a Screen Time bypass. The feature exists on iOS 14 and later; the app targets iOS 15, so every supported version enforces the same list with no version-specific behaviour.

## Page loading rules

A page counts as loaded **only when the final main-frame response, after redirects, is HTTP 200**.

- `decidePolicyFor navigationResponse` checks `isForMainFrame`, so images, scripts, stylesheets, fonts, media and iframes are never validated or cancelled.
- 403, 404, 429, 5xx and any other status cancels the navigation and shows the native screen. The unsuccessful page is stopped, hidden and covered, so it is never left visible as if it had loaded.
- DNS failures, TLS/certificate errors, timeouts, refused connections and lost connections are classified from `NSURLError` codes plus the live network path.
- Expected cancellations (our own policy cancels, retries, domain fallback, teardown) are ignored; a policy cancellation the app did not cause is treated as a possible Screen Time/web-content restriction.
- Subframe failures are ignored, so an ad or player iframe cannot blank the app.
- Same-document navigations (in-page anchors, SPA route changes) keep the current page valid instead of triggering another validation.
- When a domain fails, the remaining live domains are tried (same path) before the native screen appears. A 404 is treated as a page problem, not a domain problem, so it does not trigger fallback.
- `ani.pm`'s 200 move-notice page is detected by title and reported as a domain move rather than as Ani.

The web view now uses the normal protocol cache policy. The previous `.returnCacheDataElseLoad` policy could serve stale HTML that no longer matched the site's hashed assets.

## Offline screen

The native screen explains the most likely reason instead of a generic network error, and follows the system appearance (no forced colour scheme), with adaptive colours for both light and dark, cards, accent pills and semantic text colours.

Explanations:

| Reason | When it is used |
| --- | --- |
| No Wi-Fi connection | No usable path, no cellular either; Wi-Fi is off or not joined. |
| Cellular data is unavailable | Cellular is the only interface and it is off, restricted (`CTCellularData`) or has no connection. |
| You're offline | No usable path with both interfaces reported. |
| This network may be blocking Ani | DNS failures, dropped/cancelled connections while online, or Wi-Fi without internet access. |
| Ani may be restricted on this device | iOS policy errors and unrequested WebKit cancellations (Screen Time / content restrictions). Copy only says it *may* be restricted and never tries to change settings. |
| A secure connection failed | TLS and certificate errors (VPN, proxy, captive portal). |
| Ani is temporarily unavailable | Timeouts, refused connections and HTTP 5xx. |
| Ani refused the request | HTTP 401/403/407/429/451. |
| This page isn't available | HTTP 404/410. |
| Ani has a new home | Ani's `ani.pm` move notice. |
| Ani stays inside its own sites | WebKit refused a top-level navigation to a host outside `WKAppBoundDomains`. Never treated as an offline error. |
| Ani couldn't be reached | Fallback when no specific cause can be identified. |

Wording stays hedged where the device cannot be certain, and "Technical details" (collapsed by default) shows the requested URL, hosts tried, HTTP status, error domain/code, failing URL and the network path.

## Automatic retry

When the native screen is shown it counts down from 5 seconds ("Trying again in 5 seconds" with a progress bar) and then reloads. A new failure restarts the countdown, so retries are always 5 seconds apart — there is no busy loop. "Try Again Now" cancels the countdown and loads immediately (retrying on `anipm.pk`). The countdown is a SwiftUI `.task(id:)`, so it is cancelled when the screen changes or the view goes away, and only one navigation is in flight at a time. When connectivity returns, the app retries immediately instead of waiting for the countdown.

## Ad blocking

The app bundles uBlock Origin Lite, the Safari-compatible Lite edition of uBlock Origin, using WebKit's web extension support. The app shows an "uBlock is on" status when the extension loads. Extension support requires iOS 18.6 or later, and the bundled filter lists can update only when the extension is replaced with a newer build.

The built-in host-scoped blocker runs on **every** iOS version, including 18.6+, because uBlock Origin Lite's declarative rules were not observed to block the ad host inside an app-embedded web view even with the extension loaded. Running both is safe: the built-in rules can only match third-party ad hosts.

The built-in blocker was rebuilt because its rules could not work:

- WebKit matches `url-filter` against the resource URL but `if-domain` / `unless-domain` against the **document** URL. The old rules combined `url-filter: ".*"` with `if-domain: ["*adhost.com"]`, which only affected pages served *from* the ad hosts, so they never blocked the ad script on Ani's pages.
- WebKit's content-blocker regex engine rejects alternation; `(a|b)` fails to compile ("Disjunctions are not supported yet"). Rules now end with a character class plus an end-of-URL variant.
- The compiled rule list is cached per identifier, so a stale compiled list could keep applying after the JSON changed. Identifiers are now versioned (`AniBasicAdBlocker-v3`) and compilation errors are logged.
- Rules are host-anchored (`^https?://([^/]+\.)?acscdn\.com[/:]`), so they can never match `anipm.pk`, `ani.nz`, `ani.vg` or `ani.pm` (or the `mcdn.ani.pm` asset host). `document` is excluded from the blocked resource types, so a top-level page load can never be cancelled by the blocker.
- Only ad/tracking hosts are listed (`acscdn.com`, `rapidadexchange.com`, Google ad hosts, Amazon ads, Taboola, Outbrain, PopAds, PropellerAds, ExoClick, TrafficJunky, Adsterra, Adform, AdRoll, Criteo, Yieldmo, Lijit, Smart AdServer, Media.net). Ani's player embed `embed.settlar.io`, its CDN `mcdn.ani.pm` and Cloudflare's RUM beacon are not blocked.

The first page load waits briefly after installing rule lists so the first request cannot slip past a freshly compiled list.

The live Ani page has been observed creating an empty, transparent `#dontfoid` layer that fills the screen and sits above page controls, intercepting all taps. The app lets taps pass through this layer and hides it, and blocks the `acscdn.com` scripts associated with its popup behaviour on older iOS versions and through uBlock Origin Lite on newer ones. This is separate from the normal Ani page artwork and controls.

## Cosmetic hiding ("Hide items")

uBlock Origin Lite's picker/zapper UI is driven from the extension's own toolbar popup, which an app-embedded WKWebView cannot present, so the extension's "Hide items" workflow is not usable programmatically here. The app instead uses WebKit's own declarative CSS hiding (`css-display-none` rule lists) injected before first paint and scoped to Ani's live domains:

- `#dontfoid` — the transparent full-screen tap trap.
- `.backup-domain` — the domain-change announcement bar (the app shows its own domain notice instead).
- `ins.adsbygoogle`, `iframe[id^="aswift_"]`, `iframe[src*="doubleclick.net"]`, `iframe[src*="googlesyndication.com"]`, `div[id^="google_ads_"]`, `div[id^="div-gpt-ad"]` — Google ad containers.

The selectors live in `AniApp/AniContentFilters.swift` with a purpose note each, so they are easy to maintain. Nothing targets navigation, search, login, video controls or the player. If WebKit rejects a wider selector, the app falls back to the two verified Ani selectors (`#dontfoid`, `.backup-domain`) and, failing that, turns cosmetic hiding off rather than risk the page. Rules are scoped by `if-domain`, so nothing is injected into unrelated sites.

## Screen Time

Screen Time records two different things, and Ani only controls one of them:

- **App usage** — how long Ani is frontmost. iOS always attributes this to Ani.
- **Website usage** — the domains a web view shows. This is produced by WebKit through Apple's Screen Time framework, not by the app.

On iOS 15–18 a `WKWebView` contributes no web-domain activity at all, because web usage reporting required a browser to add an `STWebpageController`. Starting with iOS 26, WebKit installs that controller itself for every `WKWebView` (Safari 26 release notes: "Added Screen Time support to WKWebView"), so Ani's pages can appear as website entries in addition to Ani's app time. WebKit suppresses that recording only when the web view uses a **non-persistent** data store — the mechanism private browsing uses.

Ani keeps the default persistent store, so logins, cookies and local storage survive relaunches, and it does **not** adopt a non-persistent store, delete Screen Time data, or use private WebKit APIs. Apple provides no public API, entitlement or Info.plist key that makes embedded browsing be counted as app time instead of website time; App-Bound Domains, the data store, and custom networking do not change attribution. Switching stores would remove the website entry only by suppressing it, at the cost of the user's session.

The full research, sources and rejected options are in [`docs/platform-support/SCREEN-TIME-ATTRIBUTION.md`](../../docs/platform-support/SCREEN-TIME-ATTRIBUTION.md).

Web content restrictions cannot be read without the Family Controls entitlement, so the app only offers the restriction explanation when iOS returns a policy error, and says "may" everywhere else.

## Testing the app

The app accepts these launch arguments (read from `NSArgumentDomain`, so a normal build never sees them):

| Argument | Effect |
| --- | --- |
| `-AniStartURL <url>` | Start at a test URL instead of `https://anipm.pk/`. Also disables live-domain fallback. |
| `-AniAllowFallback YES` | Keep live-domain fallback while using a test start URL. |
| `-AniSimulateFailure nowifi\|cellular\|offline\|network\|screentime\|tls\|server\|denied\|notfound\|moved\|appbound\|unknown` | Show that explanation directly. |
| `-AniSimulateNetwork nowifi\|cellular\|offline\|wifi\|slow` | Replace the `NWPathMonitor` snapshot. |

`local-test-server.py` serves 200/403/404/429/451/500/503 responses, a 302 redirect that ends in 200, a slow page, and a page with three checks: whether the `acscdn.com` ad script was blocked, whether the app's injected page script ran (it neutralises a `#dontfoid` tap trap), and whether the third-party player host `embed.settlar.io` loads in an iframe. Loopback pages still load, because WebKit itself treats local addresses as app-bound; the app does not add them to `WKAppBoundDomains`.

```sh
cd legacy/ios-v1.2
python3 local-test-server.py 8765
xcrun simctl launch <udid> com.anipm.app -AniStartURL http://127.0.0.1:8765/403
xcrun simctl launch <udid> com.anipm.app -AniStartURL https://example.com/    # → "Ani stays inside its own sites"
```

`Info.plist` allows local-network HTTP (`NSAllowsLocalNetworking`) so the loopback test server works without weakening transport security for public hosts.

The app-bound restriction itself is visible two ways: an outside start URL shows the "Ani stays inside its own sites" screen, and WebKit logs `Ignoring request to load this main resource because it is attempting to navigate away from an app-bound domain`.

## Build and install

Open `legacy/ios-v1.2/AniApp.xcodeproj` in Xcode. For an iPhone, set a unique Bundle Identifier and select your signing team under **Signing & Capabilities**, then choose the connected iPhone and press **Run**. The included `.ipa` is unsigned and needs signing for the target device before iOS will install it.
