# Testing

## Unit tests

```bash
xcodebuild test -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/anios-tests CODE_SIGNING_ALLOWED=NO
```

Latest verified result (2026-11-30, iPhone 17 Pro Max simulator, iOS 26.3):

- **76 tests executed**
- **3 skipped** — live network/player checks
- **0 failures**

The suite covers:

| File | Area |
| --- | --- |
| `APIDecodingTests.swift` | Catalogue and embed response decoding, tolerant fields |
| `AppBehaviorTests.swift` | App-level behavior and state transitions |
| `NetworkingTests.swift` | URL construction, errors, request behavior |
| `PlaybackTests.swift` | Variant selection, fallback, player commands and time state |
| `SearchViewModelTests.swift` | Debounce, pagination and duplicate protection |
| `StorageTests.swift` | Favourites, history, resume positions and settings persistence |
| `Fixtures.swift` | Shared fixtures |

Tests must not depend on the live Ani.pm API unless they are opt-in.

## Live integration tests

Three tests talk to the real catalogue and player. They are skipped by default.
To run them:

```bash
TEST_RUNNER_ANiOS_LIVE_CHECK=1 xcodebuild test \
  -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/anios-live-tests CODE_SIGNING_ALLOWED=NO
```

These tests can fail because of provider changes, network restrictions or
regional availability. A live-test failure is not automatically an app
regression; inspect the failing response or embed state before changing code.
Do not make the live tests mandatory in pull-request CI.

## What the tests do not prove

- Physical-device playback, background audio, AirPlay or Picture in Picture.
- Installation or update through AltStore, SideStore or LiveContainer.
- Every region, domain or provider variant.
- macOS runtime behavior beyond the Universal 2 build and launch checks.
- Website visual appearance at every viewport.

Record the exact simulator or device and OS version when reporting a result.

## Website verification

```bash
cd website
npm run verify
```

This runs, in order:

1. `node scripts/validate-source.mjs` — both manifests, bundles, versions,
   hashes, sizes and URLs;
2. `npm run test:stats` — GitHub normalization, issue/PR filtering, release
   classification and cache shape;
3. `astro build` — all static pages;
4. `node scripts/check-links.mjs` — internal links and assets.

Latest local result: 15 pages and 682 internal links/assets resolved; 23 external
links were intentionally not fetched. Re-run `npm run verify` after changing
release data or site content.

## Repository documentation validation

```bash
python3 scripts/validation/check-docs.py
```

Checks local Markdown links and obvious stale paths. It does not fetch the web.

## Manual checks that remain necessary

- Both channels installed together on one iOS simulator, separate containers.
- The player reaching `ready`, playing, pausing and seeking with a live source.
- macOS app launch from the built `.app` and from the DMG.
- Website keyboard focus, light/dark appearance and reduced motion.
- Statistics dashboard loading, cached/offline and error states, chart labels at
  narrow widths, and a real scheduled refresh after Pages is live.
- Real sideloader installation on a physical device, when hardware is available.
