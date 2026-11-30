# Screen Time attribution for Ani's embedded browsing

**Question:** can Ani make iOS Screen Time attribute the website it shows in its
WKWebView to Ani itself, so a session is not also reported as a separate website
entry?

**Answer: no.** Apple exposes no public API, entitlement, Info.plist key, or
configuration option that lets an app choose how iOS Screen Time attributes the
web content it renders. Ani's app usage is already attributed to Ani; website
entries are a second, system-generated record that WebKit creates. The only
supported switch is the one WebKit itself applies to *private* (non-persistent)
browsing, which suppresses recording instead of attributing it, and would remove
Ani's persistent logins.

This document records the evidence, the options that were evaluated, and the
decision. Ani's architecture is unchanged.

---

## 1. Two separate accounting systems

Screen Time reports two different things, and they are produced by different
parts of the system:

| Record | What it means | Who produces it |
| --- | --- | --- |
| App usage ("Ani") | How long Ani was frontmost | iOS itself, for every app |
| Website usage ("anipm.pk") | How long a web domain was in use | WebKit / Safari through the Screen Time framework, per webpage |

Ani is already correctly identified as the app. The domain row is additional
data, not a replacement, and it is the part this investigation is about.

Apple's own description of web-domain activity:

> "Web domain activity includes domains visited in Safari or any third-party
> browser that contributes web usage via a `STWebpageController`."
> — [DeviceActivityEvent](https://developer.apple.com/documentation/deviceactivity/deviceactivityevent)

That sentence is the documented model: a browser contributes web usage through
`STWebpageController` (Screen Time framework). Since iOS 26 WebKit does this on
the app's behalf for ordinary `WKWebView`s, which is why an app that never
touched the Screen Time API can still show website rows.

---

## 2. What Apple documents

### Screen Time framework (`ScreenTime`, iOS 14+)

> "The Screen Time framework gives you the tools you need to help parents and
> guardians supervise their children's web usage. Use this framework to: Report
> web-usage data. Delete history. Take action when a parent or guardian blocks a
> URL or begins enforcing child restrictions."
> — [Screen Time](https://developer.apple.com/documentation/screentime)

`STWebpageController` — "The controller you use to report web usage and block
restricted webpages" — is a `UIViewController` that is added above a webpage, and
it exposes:

| Member | Documented meaning |
| --- | --- |
| `url` | The URL for the webpage |
| `suppressUsageRecording` | "Set to `YES` to stop recording and reporting web-usage data." |
| `urlIsBlocked` | Whether a parent or guardian has blocked the URL |
| `urlIsPlayingVideo`, `urlIsPictureInPicture` | Media state for usage accounting |
| `setBundleIdentifier(_:)` | "Changes the bundle identifier used to report web usage… only supported for web browsers that have been properly registered with Screen Time." |
| `profileIdentifier` | Identifier for the current browsing profile |

Sources:
[STWebpageController](https://developer.apple.com/documentation/screentime/stwebpagecontroller),
[suppressUsageRecording](https://developer.apple.com/documentation/screentime/stwebpagecontroller/suppressusagerecording),
[setBundleIdentifier(_:)](https://developer.apple.com/documentation/screentime/stwebpagecontroller/setbundleidentifier(_:)),
[STWebHistory](https://developer.apple.com/documentation/screentime/stwebhistory).

There is no member that says "this time belongs to the host app". The controller
reports a **URL**, and Screen Time stores it as web-domain usage. `setBundleIdentifier`
only redirects reporting between a browser and its own helpers; it does not merge
website time into app time, and Apple restricts it to browsers registered with
Screen Time.

### WebKit, iOS 26

Safari 26 release notes, WebKit API → New Features:

> "Added Screen Time support to WKWebView. (62901207)"
> — [Safari 26.0 Release Notes](https://developer.apple.com/documentation/safari-release-notes/safari-26-release-notes)

The public API added in iOS 26 is only about *blocking*, not attribution:
`WKWebView.isBlockedByScreenTime` and
`WKWebViewConfiguration.showsSystemScreenTimeBlockingView`
([isBlockedByScreenTime](https://developer.apple.com/documentation/webkit/wkwebview/isblockedbyscreentime)).
Neither changes where time is recorded.

Nothing in `WKWebViewConfiguration`, `WKWebsiteDataStore`, `WKProcessPool`,
`WKNavigationDelegate`, App-Bound Domains, or the WebKit privacy documentation
mentions Screen Time attribution. App-Bound Domains (iOS 14+) is a privacy and
navigation restriction for `WKWebView`; its
[announcement](https://webkit.org/blog/10882/app-bound-domains) describes
JavaScript/cookie/message-handler gating and main-frame navigation limits only.

### Screen Time API (`FamilyControls`, `DeviceActivity`, `ManagedSettings`)

These are parental-control tools:

- `DeviceActivityReport` is a read-only SwiftUI view rendered by a sandboxed
  extension; it reports app, category and web-domain activity to the person using
  a parental-control app. It cannot change the report's attribution.
- `ManagedSettings.WebContentSettings` can **block** domains
  (`FilterPolicy.all/specific/auto`), which restricts browsing — the opposite of
  what Ani wants.
- `FamilyControls` provides opaque tokens and requires the Family Controls
  entitlement and guardian authorization; it deliberately does not expose
  identifying usage data outside that context.

Sources: [Device Activity](https://developer.apple.com/documentation/deviceactivity),
[DeviceActivityReport](https://developer.apple.com/documentation/deviceactivity/deviceactivityreport),
[WebContentSettings.FilterPolicy](https://developer.apple.com/documentation/managedsettings/webcontentsettings/filterpolicy),
[Family Controls](https://developer.apple.com/documentation/familycontrols),
[Meet the Screen Time API (WWDC21)](https://developer.apple.com/videos/play/wwdc2021/10123).

---

## 3. What WebKit actually does

WebKit's own source is explicit. `WKWebView` installs a private
`STWebpageController` for the web view, and records web usage **unless the
website data store is non-persistent**:

```objc
// Source/WebKit/UIProcess/API/Cocoa/WKWebView.mm
- (void)_installScreenTimeWebpageControllerIfNeeded
{
    if (_screenTimeWebpageController)
        return;
    if (!PAL::isScreenTimeFrameworkAvailable())
        return;
    if (!protect(_page->preferences())->screenTimeEnabled() || !_page->mainFrame() || !_page->mainFrame()->url().protocolIsInHTTPFamily())
        return;
    ...
    if (![_screenTimeConfigurationObserver enforcesChildRestrictions])
        return;

    _screenTimeWebpageController = adoptNS([PAL::allocSTWebpageControllerInstance() init]);
    ...
    [_screenTimeWebpageController setProfileIdentifier:[_configuration websiteDataStore].identifier.UUIDString];
    [_screenTimeWebpageController setSuppressUsageRecording:![_configuration websiteDataStore].isPersistent];
    ...
}
```

Source: [WKWebView.mm](https://github.com/WebKit/WebKit/blob/main/Source/WebKit/UIProcess/API/Cocoa/WKWebView.mm);
introduced with WebKit's Screen Time work, e.g.
[bug 295227 / commit 296831@main](https://bugs.webkit.org/show_bug.cgi?id=295227)
("[Screen Time] Remove staging code for STWebpageController properties").

What this means for Ani:

1. WebKit creates the controller itself; an app does not have to opt in.
2. Web usage is recorded for a **persistent** data store — which is what Ani uses
   (the default store, so logins and cookies survive relaunches).
3. Web usage is suppressed only for a **non-persistent** store — the same
   mechanism Safari and Firefox use for private browsing.
4. The controller is only installed when the device "enforces child
   restrictions" and the main frame is HTTP(S); that gate is why many apps never
   see website rows at all.
5. The URL reported is the web view's main-frame URL, so Ani's `anipm.pk` /
   `ani.nz` / `ani.vg` / `ani.pm` pages are recorded as those domains.

---

## 4. Evidence from shipping browsers and developers

| Source | Finding |
| --- | --- |
| [Brave iOS issue #49528](https://github.com/brave/brave-browser/issues/49528) | After iOS 26, website activity appears in Screen Time even with Brave's "Screen Time" preference off. A Brave collaborator confirms they create no `STWebpageController`s in that mode, calls it a WebKit change, notes that **any persistent data store is picked up**, and says no Apple API to opt out was found. |
| [Apple Developer Forums: "Disable recording of Screentime for WKWebView with STWebpageController?"](https://developer.apple.com/forums/tags/screen-time?page=5&sortBy=newest) | An app with a `WKWebView` sees two iOS 26 Screen Time entries (app + website). Adding `STWebpageController` with `setBundleIdentifier` and `suppressUsageRecording = true` had **no effect**; still reproduces in iOS 26 betas. |
| [Apple Developer Forums thread 825805](https://developer.apple.com/forums/thread/825805) | WebKit internally creates `WKScreenTimeConfigurationObserver`; "There is no public API (configuration property, Info.plist key, or entitlement) to opt a WKWebView out of this observation." |
| [Mozilla bug 1742466](https://bugzilla.mozilla.org/show_bug.cgi?id=1742466) | "The main API is `STWebpageController`. It's an API specifically for web browsers." Describes per-tab controllers, blocking occlusion and PiP accounting. |
| [Firefox iOS issue #14975](https://github.com/mozilla-mobile/firefox-ios/issues/14975) | Firefox implemented Screen Time in v116: normal tabs are tracked per website, **private browsing is not registered in the per-website breakdown** (QA confirmed), matching WebKit's persistence rule. |
| [WebKitTestWorkarounds](https://github.com/lynnswap/WebKitTestWorkarounds) | A test-only package that disables Screen Time integration "using private WebKit APIs" because of test stalls. Proof that an opt-out exists only privately — and private APIs are not acceptable here. |
| [Apple Community: websites under Screen Time](https://discussions.apple.com/thread/256069521) | Users see website breakdowns (Safari); confirms website rows are a normal, system-produced part of the report. |
| [Stack Overflow 65633256](https://stackoverflow.com/questions/65633256/how-do-i-associate-my-ios-app-with-a-particular-website-url-for-screentime-purp) | No API to associate an app and a website for Screen Time; the accepted answer clarifies that Associated Domains is unrelated (Universal Links, Handoff). |

There is no contradictory evidence: no project, forum post, or Apple document
shows an app choosing "attribute this browsing to me".

---

## 5. Options evaluated

| Option | Apple-supported | Screen Time effect verified | Compatibility | Verdict |
| --- | --- | --- | --- | --- |
| **A. Keep WKWebView, default persistent store** (current) | Yes — default behaviour | Website rows occur on iOS 26 when restrictions are enforced (WebKit source + reports); no way to redirect them to app time | Everything works | **Keep** — this is the platform behaviour |
| **A2. Switch to `WKWebsiteDataStore.nonPersistent()`** | API is documented, but only as "private browsing"; its Screen Time effect is not documented | WebKit sets `suppressUsageRecording = YES` (source). Not tested in Ani | Loses logins/cookies/local storage between launches; acts as a monitoring opt-out, not attribution | **Reject** |
| **B. Add our own `STWebpageController`** | Documented | No attribution change; adds a second usage reporter and an overlay view; forum test showed no effect on recorded time | Extra overlay over the page; risks blocking behaviour Ani does not want | **Reject** |
| **C. Replace WKWebView (SFSafariViewController / alternative engine)** | SFSafariViewController is public; alternative engines need the EU web-browser entitlement | No evidence it improves attribution; would drop ad blocking, cosmetic hiding, JS injection, 200-validation, retry and domain fallback | Conflicts with Ani's features and platform rules | **Reject** |
| **D. App-controlled networking / proxy** | URLSession is public; WKWebView networking cannot be routed through it | No documented effect on attribution | Breaks the player, CDN/Cloudflare, cookies, streaming | **Reject** |
| **E. Delete the Screen Time website data (`WKWebsiteDataTypeScreenTime`) or use private WebKit SPI** | The data type is internal (not in the public `WKWebsiteDataStore` header); the opt-out is private API | Would delete/suppress records | Circumvents monitoring; private API is an App Review risk | **Reject** |
| **F. Family Controls / Device Activity / Managed Settings** | Documented, but for parental controls and requiring an entitlement | Read-only reporting or domain blocking; no attribution control | Changes Ani's purpose and entitlements | **Reject** |

Classification summary: there is **no documented** approach that changes
attribution. Option A is the supported status quo. Every mechanism that removes
the website row is either **unsupported** (non-persistent store as an attribution
tool), **incompatible** (replacing the browser engine), or **circumvention**
(deleting Screen Time data, private API), so none was implemented.

---

## 6. Decision for Ani

- Keep the single `WKWebView`, its persistent default data store, App-Bound
  Domains, ad blocking, cosmetic filtering, 200-only validation, offline screen,
  five-second retry, external-link handling and JavaScript injection.
- Do not create `STWebpageController`: Ani is not a browser, the class only
  reports web usage, and WebKit already creates one internally on iOS 26.
- Do not adopt a non-persistent store as an attribution "fix". It would log the
  user out on every launch and works by suppressing Screen Time data.
- Do not delete Screen Time website data or use WebKit SPI.
- Document the limitation where users and maintainers will look (this file and
  `legacy/ios-v1.2/README.md`).

`AniWebView.makeConfiguration()` carries a comment explaining the store choice,
so a future "fix" does not silently replace it.

---

## 7. How to verify on a device

The iOS Simulator has no Screen Time reporting UI, so this could not be observed
here. On a device with Screen Time enabled (Content & Privacy Restrictions on, so
WebKit's `enforcesChildRestrictions` gate is satisfied):

1. Settings → Screen Time → See All App & Website Activity → choose a day.
2. Launch Ani, browse `anipm.pk` for a few minutes, then close it.
3. Expect Ani in the app list (app usage) and, on iOS 26, `anipm.pk` in the
   website list (web-domain usage). This is the platform's design.
4. Compare with Safari opening the same site: the same domain row appears there.
5. Repeat on iOS 18: no website row from Ani, because a `WKWebView` only
   contributed web usage after the iOS 26 WebKit integration.
6. Optional control: a fully non-persistent session (private browsing) produces no
   website row, which is exactly the behaviour Ani rejects for its main session.

Report results as observations of the system, not as a property Ani controls.
