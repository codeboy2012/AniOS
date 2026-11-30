# AniOS — research notes on Ani.pm

Research performed on 2026-11-25 against the live site, its public API and its
embedded player. Everything below is marked as **confirmed** (observed directly),
**documented** (stated by Ani.pm's own developer page) or **assumed/unverified**
(inferred, not yet reproduced).

Tools used: `curl --http2` (the origin refuses HTTP/1.1 on some hosts), a desktop
browser's network panel, and — for the player — a `WKWebView` harness that is now
part of the test target (`LiveIntegrationTests`, opt-in).

---

## 1. Site and domain behaviour

| Finding | Status |
| --- | --- |
| The canonical web app is `https://ani.pm` and serves the SPA plus `/api/*` from the same origin. | confirmed |
| Alternate domains exist: `ani.nz` (Cloudflare interstitial), `ani.vg` (200), `anipm.pk` (TLS reset on port 443). | confirmed |
| The site is a client-rendered app; no server-rendered metadata per title in the HTML. | confirmed |
| Public developer documentation lives at `https://ani.pm/developers` ("Player API v1", embed SDK 1.4.1). | documented |
| Payments/auth/analytics endpoints exist but require a secret key (`/me`, `/usage`, `/analytics/*`). | documented, not used |

Because `anipm.pk` fails TLS and `ani.nz` is behind a challenge, AniOS talks to
`ani.pm` only. Domain fallback is deliberately **not** implemented: the API and
the embed both live on `ani.pm`, and the alternate hosts are mirrors rather than
separate backends.

## 2. Catalogue API

Base URL: **`https://ani.pm/api/partner/v1`** (confirmed).

Transport details observed on every response:

- `X-AniPM-API-Version: 1.3.0`
- `access-control-allow-origin: *`
- `cache-control: private, no-store`
- JSON, UTF-8, `application/json`

`private, no-store` means responses must not be persisted; AniOS keeps only a
per-run in-memory cache. No API key, cookie or session is required for the
endpoints AniOS uses — the documentation describes a key-less public tier and a
secret key for partner-only endpoints.

### 2.1 Endpoint inventory

| Endpoint | Method | Parameters | Response |
| --- | --- | --- | --- |
| `/titles` | GET | `q` (2–120 chars), `page`, `limit` (≤ 50 observed) | `{ data: [Title], page, limit, total, hasMore }` |
| `/titles/{id}` | GET | `id` = AniList id, or `mal-{malId}` | `{ data: Title }` |
| `/titles/{id}/episodes` | GET | — | `{ data: [Episode] }` |
| `/series/{id}` | GET | `id` as above | `{ data: { ...Title, episodeList: [Episode] } }` |
| `/lookup` | GET | `anilist` and/or `mal` (comma-separated ids) | `{ data: [LookupResult] }` |
| `/recent` (alias `/latest`) | GET | `page`, `limit` | `{ data: [RecentEpisode], page, limit, total, hasMore }` |
| `/schedule` | GET | — | `{ data: [ScheduleEntry] }` (230 rows at the time of research) |
| `/top` | GET | `range` = `today\|week\|month\|all`, `genre`, `format`, `limit` | `{ data: [Title] }` |
| `/me`, `/usage`, `/analytics/*` | GET | — | require a secret key; not used |

Confirmed quirks:

- **`/top` ignores `page`.** It always returns the first slice for the requested
  range, so "load more" is impossible there; AniOS caps Discover at the
  `limit` it asks for.
- **There is no `/genres` endpoint** — the path answers `404`. Genres are
  collected from the `genres` array of returned titles (`GenreCatalog`), which is
  a derived, non-authoritative list.
- `/schedule` is a flat list; each row has `onAniPm` telling whether the title is
  actually playable on Ani.pm. AniOS only surfaces rows with `onAniPm == true`.
- Query shorter than two characters returns `400 { "error": { "code": "invalid-query" } }`.
  `AniAPI.search` rejects it locally to avoid the round trip.

### 2.2 Error shape

Confirmed:

```json
{ "error": { "code": "title-not-found", "message": "No available title has that id." } }
```

`404` uses `title-not-found`. Other statuses observed: `400` (`invalid-query`),
`429` (no documented limits or `Retry-After`, so AniOS backs off conservatively
and never hammers), `5xx` (generic upstream failure).

### 2.3 Data models (confirmed field names)

`Title` (used by search, top, series, lookup):

```text
anilistId, malId, title, nativeTitle, format, status, year, season, score,
rating, durationMinutes, episodes, genres[], studios[], adult, synopsis,
poster, banner, url, embed, views
```

`Episode`:

```text
number, title, runtimeSeconds, aired, thumbnail,
available { sub, dub, subHard, dubHard }
```

`RecentEpisode` = episode fields plus the owning title summary.
`ScheduleEntry` = title summary plus `airDate` and `onAniPm`.

Everything is optional except identifiers and `title`; the decoder tolerates
missing fields because the API omits keys instead of sending `null` for several
of them.

### 2.4 Artwork

Cover images are served by `https://ani.pm/api/anime/cover?anilistId=&malId=`
(confirmed): JPEG, 460×649, `cache-control: public, max-age=604800`, `ETag`.
They are plain URLs in the JSON (`poster`, `banner`, `thumbnail`), so the app
loads them through `URLSession` with a dedicated in-memory/NSCache layer
(`PosterLoader`) and the shared `URLCache`.

---

## 3. Embed / player

### 3.1 URL shape

```text
https://ani.pm/embed/{ani|mal}/{id}/{episode}/{sub|dub|vostfr}
```

Documented query parameters: `autoplay`, `autonext`, `episodes`, `api`, `adult`,
`hardsub`, `start`, `color`, `subtitles`, `muted`, `poster`, `theater`,
`autoskip`, `key`. AniOS uses `autoplay`, `autonext`, `episodes`, `api=1`,
`adult=0|1`, `hardsub=1` and `start` (only when resuming past 30 s). It never
sends `key`.

`episodes` is `1` in Ani.pm Controls mode (the embed's episode browser is part
of the player the viewer chose) and `0` in AniOS Controls mode, where the app
draws its own episode list. That is the only documented switch that removes a
whole control group from the player; see §3.6.

`vostfr` (French subtitles) is documented but was not exercised.

### 3.2 Serving behaviour — the important discovery

| Request | Result |
| --- | --- |
| `GET /embed/ani/154587/1/sub` as a top-level document (`Sec-Fetch-Dest: document`) | **302** to the title page |
| Same URL framed (`Sec-Fetch-Dest: iframe`) | **200** player document |

So a `WKWebView` **cannot** load the embed URL directly — it would be redirected
to the marketing page. AniOS therefore loads a tiny local HTML shell with
`baseURL = https://ani.pm/`, and the shell frames the embed. The shell is also
where the native bridge lives (see 3.4). This was confirmed both with `curl`
(header-dependent status) and in `WKWebView`: the framed player reached `ready`
and actually played.

The embed sends `Content-Security-Policy: frame-ancestors *`, so framing from a
`file://`-less local document is permitted.

### 3.3 Providers and variants

**Confirmed: there is one player.** The player runtime is served from
`https://embed.settlar.io` (visible in the widget configuration JSON), but there
is no provider picker and no per-episode provider list. What the API exposes per
episode is audio/subtitle **variants**:

- `sub` — original audio with soft subtitles
- `dub` — dubbed audio
- `subHard` — burned-in subtitles
- `dubHard` — dubbed with burned-in subtitles

Therefore the brief's "provider fallback" is implemented as **variant fallback**
(Dub → Sub, soft → hardsub). That is the only fallback Ani.pm supports, and the
Settings screen says so in its footer. Claiming a multi-provider fallback would
have been fabrication.

### 3.4 postMessage protocol

Namespace `anipm.player`, version `1`. Native → player:

```js
{ ns: "anipm.player", v: 1, id: <n>, cmd: "<command>", args: { ... } }
```

Player → native (observed live, exact event names):

| Event | Payload highlights |
| --- | --- |
| `loaded` | `status: "idle"`, ids, title, episode, `lang`, `hardsub`, `availability` |
| `episodes` | `episodes: [{ number, runtimeSeconds, available { sub, dub, subHard, dubHard } }]` |
| `ready` | full state: `currentTime`, `duration`, `paused`, `volume`, `muted`, `quality { height, auto }`, `subtitles { enabled, label }`, `subtitleTracks[]`, `availability`, `hasPrevious`, `hasNext`, `awaitingPress` |
| `play` / `playing` | state with `paused: false` |
| `pause` | state with `paused: true` |
| `timeupdate` | `{ currentTime, duration, paused }` |
| `qualitychange` | `{ quality, qualities }` |
| `subtitlechange` | `{ subtitles, tracks }` |
| `ambientchange`, `settings` | player preferences |
| `ended` | documented; not observed in the short live run |
| `episodechange`, `languagechange` | documented; not observed |

Commands: `play`, `pause`, `seek { time }` and `setMuted { muted }` were
**verified live** (pause held, seek to 60 s landed on 60.0, play resumed at
63.2; `setMuted` flipped the player's own mute state and the native control
followed). The shell sends the documented `hello` handshake when the frame
loads, queues commands issued before that, and relays state-bearing events
(`ready`, `play`, `pause`, `timeupdate`, `qualitychange`, `subtitlechange`) so
native UI can mirror the clock, quality, subtitle track, mute and episode
neighbours.

The player posts to its parent with `targetOrigin` `https://ani.pm`, which matches
the shell's own origin.

### 3.5 No native playback

The player never exposes a media URL: streams are issued per session inside the
player process and the page only receives a `blob:`/MSE-backed element. `AVPlayer`
therefore cannot play Ani.pm content, and the brief's "AVKit only if the media
source supports native playback" resolves to "it does not". Playback is a
`WKWebView` that hosts a local shell page framing the embed; the app can either
leave the player's own controls on screen or draw its own transport and drive
the player over the documented message API.

### 3.6 Control surface: what an embedder can hide

The developer documentation was re-read live on 2026-11-26
(`https://ani.pm/developers`, which redirects to `anipm.pk`, "Player API v1 ·
SDK 1.4.1").

- Documented embed parameters: `key`, `lang`, `hardsub`, `start`, `autoplay`,
  `muted`, `poster`, `autonext`, `autoskip`, `theater`, `episodes`, `color`,
  `subtitles`, `adult`, `api`.
- Documented page → embed commands: `hello`, `getState`, `getEpisodes`, `start`,
  `play`, `pause`, `togglePlay`, `seek`, `setVolume`, `setMuted`,
  `setPlaybackRate`, `setSubtitles`, `setQuality`, `setLanguage`, `setHardsub`,
  `loadEpisode`, `next`, `previous`, `setAutoNext`, `setAutoSkip`,
  `setTheater`, `toggleTheater`, `setAmbient`, `setAccent`.

**There is no documented parameter and no documented command that hides the
player's own control bar.** `episodes=0` removes the in-player episode browser
and `theater` changes presentation, but the transport, volume, subtitle and
quality controls stay. That is a limitation of Ani.pm's public API, not of
AniOS.

What AniOS therefore does:

- **Ani.pm Player Controls (default)** leaves the embed as the only control
  surface. Nothing has to be hidden, so nothing is duplicated.
- **AniOS Controls** draws the app's own transport, turns off touch inside the
  frame so the two bars cannot both be operated, and asks for `episodes=0` to
  remove the one control group the API lets it remove. The embed's remaining
  chrome cannot be removed, so it can still appear over the picture (most
  visibly in its paused state). AniOS does not hide it with CSS selectors, cover
  it with opaque views, or reach into the DOM; the Settings footer, the README
  and this section report the limitation instead.

---

## 4. Third-party software and licensing

- **No third-party libraries are used.** AniOS links Apple frameworks only:
  SwiftUI, Foundation, WebKit, AVFoundation (system media behaviour) and UIKit
  for the web-view host.
- The player is the official ani.pm embed, loaded unmodified inside a frame.
- Catalogue data and artwork are served by Ani.pm; posters and metadata remain
  the property of their rights holders.
- Apple's SDK terms apply to the app itself. The in-app *Acknowledgements* screen
  and the README carry the same statements.

Candidates that were considered and rejected: `Kingfisher` (an async image
cache; `PosterLoader` is ~80 lines and avoids a dependency), `SkeletonUI`
(loading states are handled with redacted placeholders), `Nuke` (same reasoning),
and any "anime API" wrapper (would duplicate the documented endpoints).

## 5. Known limitations

1. **No account support.** The public API has no user endpoints, so favourites
   and history are local only. There is nothing to sync.
2. **No provider choice**, only audio/subtitle variants (see 3.3).
3. **No pagination on `/top`**, so Discover is a fixed-size list per filter.
4. **Genres are derived**, not authoritative; a genre may be missing if no
   currently returned title uses it.
5. **Rate limits are undocumented.** AniOS issues one request per user action,
   debounces search, and caches series for the app run.
6. **Ads.** The embed may attempt to open external pages. The web view blocks
   any main-frame navigation away from `ani.pm` and offers to open the URL in
   Safari instead.
7. **`episodechange` / `ended` events** are documented but were not observed in
   the live run; the UI handles them defensively.
8. **Physical-device playback was not verified** (no device was attached). The
   simulator run is described in the README.
9. **The embed's own controls cannot be hidden** (§3.6): Ani.pm documents no
   controls-visibility parameter or command, so AniOS Controls mode cannot
   remove the player's chrome completely.

## 6. Recommended architecture (adopted)

```text
SwiftUI views ──► @Observable view models ──► CatalogProviding (actor AnimeCatalog)
                                                   │
                                                   └─► AniAPI (URLSession + Codable)

PlayerView ──► PlayerViewModel ──► PlaybackPlan (variant order)
                    │
                    └─► EmbedWebView (WKWebView) ──► EmbedShell (iframe) ──► ani.pm player
```

- Networking, models, business rules and UI are separate modules-in-folders.
- `CatalogProviding`, `HTTPFetching` and `PlayerCommandSink` are protocols so the
  test target can exercise behaviour without a network.
- Persistence is JSON in Application Support (`FileStore`) for library data and
  `UserDefaults` for preferences — no database, nothing to migrate.
- Deployment target iOS 17, `@Observable` models, Swift Concurrency throughout.

---

## 9. Addendum — 2.0 research (26 November 2026)

### 9.1 Domains (supersedes §1's “fallback not implemented”)

All three hosts serve the same documented API and embed shapes:

| Host | Role | Notes |
| --- | --- | --- |
| `ani.pm` | primary | canonical, current docs |
| `ani.vg` | mirror | 200, same API paths |
| `ani.nz` | mirror | reachable; occasionally behind a Cloudflare challenge |

`DomainConfiguration` builds every host-dependent URL from one selected host.
Fallback is now implemented, but only between these hosts, only when the viewer
enables it, and only after a probe succeeds; it never picks an unrelated domain.
A custom host is explicit, HTTPS-only and validated as a bare DNS name.

### 9.2 Authentication (confirmed)

The `/developers` page states:

> “The embed reads no ani.pm account.”
> “No viewer data crosses between your page and ani.pm.”

No OAuth/device/token/profile flow is published. `/me`, `/usage` and
`/analytics*` are developer-key endpoints (the developer's own app usage), not
viewer accounts, and the docs forbid shipping a secret key in a client.

Consequence: AniOS cannot sign in. It shows an account-unavailable state and
keeps data locally. Details: `AUTHENTICATION.md`.

### 9.3 Embed parameters (documented)

`autoplay`, `muted`, `start`, `episode`, `autoskip`, `theater`, `subtitles`,
`color`, `poster`, `episodes`, `adult`, `api`. AniOS uses only these; native
mode sets `episodes=0` so the embed does not duplicate the app's episode list.

### 9.4 Commands and events (documented)

Commands: `play`, `pause`, `seek`, `setMuted`, `setQuality`, `setSubtitles`,
`setPlaybackRate`, `setTheater`, `setAmbient`, `setLanguage`, `setHardsub`,
`loadEpisode`.

Events: `ready`, `playing`, `paused`, `timeupdate`, `waiting`, `ended`, `error`,
`autoplayblocked`, `qualities`, `subtitleTracks`, plus state (`currentTime`,
`duration`, `quality`, `subtitle`, `rate`, `hasNext`, `hasPrevious`, `muted`,
`theater`, `buffering`).

The app remembers the properties the player reports; it never guesses a quality
ladder or a subtitle label.

### 9.5 Advertising and popovers

The documentation states the embed may open **one popover every five minutes**
via `window.open`. This is provider behaviour, not an AniOS placeholder. AniOS
never suppresses, covers, injects CSS into, or intercepts that content. The
navigation delegate classifies the request (popup / external page / unsupported
scheme) and follows the viewer's ask-or-allow policy. The player's own ad is
untouched.

### 9.6 Branding assets

- `https://anipm.pk/favicon.ico` and the `ani.pm` icon assets require a browser
  `User-Agent`; a default `curl` UA receives a Cloudflare 403.
- Retrieved `icon.png` 512×512 (opaque) and `logo.png` 1254×1254 (alpha), plus
  16/32/48 ICO and `favicon-32x32.png`.
- 512 px is below Apple's 1024 px marketing requirement, so the app mark was
  **redrawn** from the same four-point geometry as a vector path and rendered at
  1024 px. It is an adaptation, not a stretched favicon.
- Permission: Ani.pm's developer terms cover embedding the player; they do not
  grant trademark rights. The app uses its own sparkle and names Ani.pm only to
  describe the service. This caveat is recorded rather than assumed away.
