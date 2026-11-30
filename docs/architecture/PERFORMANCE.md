# Performance

This document records what changed to make AniOS feel faster, and — just as
importantly — what was and was not measured. No controlled before/after
benchmark of the old build under identical network conditions was captured, so
this file makes **no percentage claims**. The baseline was only measured for
tests (52 tests in ~1.4 s).

## 1. What was slow or wasteful in the baseline

| Area | Behaviour |
| --- | --- |
| Home feeds | Four independent requests every time the Home tab was recreated. No sharing between callers, no short-lived cache. |
| Search | Requests were cancelled on keystroke, but a late response could still be applied; no pagination guard against duplicate rows. |
| Series | The same title could be fetched twice when details and player opened together. |
| Artwork | One `URLSession` with fixed limits, no prefetch, and images reloaded after a domain change. |
| Settings | Many small `UserDefaults` reads spread across views, each invalidating separately. |
| Lists | Eager stacks in several screens, including long search and history lists. |
| Web view | The player shell was rebuilt on state changes that did not need a reload. |

## 2. What changed

### Catalogue

- `AnimeCatalog` coalesces concurrent Home requests into **one** task and one
  cache entry; a second caller awaits the same task. The feed cache has a
  configurable lifetime (`home.staleMinutes`, 0 = always refetch) and is cleared
  on a host or policy change.
- `series` results are cached per AniList id for the app run, with in-flight
  deduplication. Opening details then the player fetches the series once.
- `invalidateCaches()` drops series, genres, in-flight tasks and Home data on a
  domain switch, so a change is correct as well as fast.
- Search cancels the previous debounce task and checks `Task.isCancelled`
  before applying; `loadMore` is guarded by `hasMore` and `isLoadingMore`.

### Artwork

- One actor owns the in-memory `NSCache` and a configurable `URLCache`.
  Limits, disk caching, timeout and retry count are settings.
- `PosterImage`/`BannerImage` load once per URL (`task(id:)`) and show a neutral
  gradient placeholder, so grids do not jump when artwork arrives.
- Rails prefetch the next `network.prefetchAhead` posters (2–30) when prefetch
  is on; low-data mode and the prefetch switch both disable it.
- A cache clear rebuilds the session; a domain change drops the memory cache
  immediately.

### Rendering

- Home, Discover, Search, Library and Settings use `LazyVStack`/`LazyVGrid`/
  `LazyHStack`; only visible cards are built.
- Settings rows are data (`SettingsRow`), rendered by one `ForEach`; there is no
  nested `Form` rebuilding hundreds of controls per keystroke. Search filters
  rows before rendering.
- A single `AniTheme` value is computed once at the root and read from the
  environment; components do not observe the whole settings model.
- The player stage is one view in a `ZStack`; rotation no longer swaps between
  two hierarchies, so there is no layout jump or WebView recreation.

### Network policy

- `NetworkPolicy` derives request/resource timeouts, retry count, retry delay
  and timeout-retry behaviour from settings. Only retryable errors retry, with a
  growing delay, and cancellation is never retried.
- API responses are never written to disk (the service forbids it); the app
  keeps bounded in-memory state instead.

## 3. Measurements taken

| Check | Result |
| --- | --- |
| Unit test suite (iPhone 17 Pro, iOS 26.3) | 69 tests, 3 skipped (live network), 0 failures, ~1.1 s |
| iPad launch (iPad Pro 11-inch M5, iOS 26.3) | App launched, catalogue loaded, Home rendered |
| `AnimeCatalog` coalescing test | Two concurrent Home requests made exactly 4 HTTP calls (one per feed); a cached third call made none; after a host change, another 4 |
| Debug build | Succeeds with no warnings promoted to errors |

## 4. Not measured

- Cold launch time, time-to-first-poster and scroll frame rate on a physical
  device.
- Memory high-water mark with a large library.
- Energy impact during playback.

These need Instruments on hardware. The structural changes above are verified by
tests and by observing the app in the simulator, but no speed-up number is
claimed.

## 5. How to measure next

1. Launch with `Instruments → App Launch` on an iPhone and an iPad, cold start,
   three runs; record time to first Home section.
2. `Time Profiler` while scrolling Home and Discover; check for `JSONDecoder`
   or image decode on the main thread.
3. `Allocations` with a 500-entry library and 200 posters; watch `NSCache`
   eviction and `URLCache` disk usage in Settings → Storage.
4. Network link conditioner: 3G profile, open a title, then play; confirm the
   ready timeout and one retry behave as configured.
