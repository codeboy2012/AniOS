# Changelog

All notable changes to AniOS are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
numeric marketing versions with separate build numbers.

## [Unreleased]

## [2.2] — 2026-11-30

Stable channel, build 4, `com.anipm.anios`.

### Added

- Open-source repository structure: root MIT license, contribution and security
  policies, issue and pull-request templates, documentation index and licensing
  audit.
- Repository validation script for local Markdown links and stale paths.

### Changed

- The settings catalogue is consolidated from 217 entries in 13 categories to
  108 entries in 9 categories, with 90 interactive controls.
- Adult-content visibility now has one `Privacy → Hide adult content everywhere`
  master switch, enabled by default; duplicate discovery and player switches were
  removed.
- Text size, Reduce Motion and Reduce Transparency now live only under
  Accessibility. Existing schema-2 values migrate to the canonical settings.
- The account placeholder screen and duplicate clear actions were removed. The
  remaining local-data action is `Privacy → Clear all local data`.
- Developer settings now contain diagnostics and service-host controls only;
  storage settings are limited to cache and local-data management.
- The official website moved from `AniOS/website/` to `website/`; all workflows,
  build scripts and documentation now use the root path.
- Branding masters moved from `AniOS/Brand/` to `AniOS/Branding/`.
- Architecture, development, distribution, licensing, platform and release
  documentation consolidated under root `docs/`.
- The legacy v1.2 iOS wrapper moved to `legacy/ios-v1.2/`; Android and tvOS remain
  top-level platform projects.

### Fixed

- Schema-2 settings migrate to schema 3 without losing customized appearance,
  playback, adult-filter or service-host preferences.
- Documentation links and release command paths after the website and docs moves.

## [2.1] — 2026-11-26

Pre-Release channel, build 3, `com.anipm.anios.beta`.

### Added

- Separate beta app identity, icon and sandbox so Stable and Pre-Release can be
  installed together.
- `Release-Beta` build configuration and beta IPA pipeline.
- Channel-aware website release data and manifests.

### Changed

- Beta source entry updates independently of the stable entry; neither pipeline
  can replace the other channel.

## [2.0] — 2026-11-26

First public Stable channel, build 2, `com.anipm.anios`.

### Added

- Native SwiftUI browsing, discovery, search, details, library, history and
  settings.
- Two playback control modes: provider controls and native transport over the
  documented embed protocol.
- Variant-aware audio/subtitle selection and fallback, resume positions,
  episode stepping and retry states.
- Universal iPhone/iPad target and macOS Universal 2 build.
- Local-only favourites, history and settings; no account, analytics or
  third-party runtime SDK.
- Astro website with stable and pre-release downloads, AltStore/SideStore
  manifests, checksums and release history.

### Known limitations

- Physical-device playback, AirPlay/PiP and sideloader installation were not
  verified.
- The macOS DMG is ad-hoc signed and not notarised.
- Favourites and history do not sync.

## [1.2] — 2026-11-26

Legacy release for the separate iOS wrapper, Android app and tvOS companion.
Preserved for existing users and reference; not part of AniOS 2.x.

### Added

- iOS wrapper: offline error screen, domain fallback, host-scoped content
  filtering, uBlock Origin Lite on supported iOS versions, App-Bound Domains.
- Android: region-aware domain selection, retry page and observed popup/tap-layer
  blocking.
- tvOS: QR/AirPlay companion with region-aware destination and AirPlay help.
- Unsigned artifacts for all three platforms and documented build/verification
  steps.

[Unreleased]: https://github.com/codeboy2012/AniOS/compare/v2.2...HEAD
[2.2]: https://github.com/codeboy2012/AniOS/releases/tag/v2.2
[2.1]: https://github.com/codeboy2012/AniOS/releases/tag/v2.1
[2.0]: https://github.com/codeboy2012/AniOS/releases/tag/v2.0
[1.2]: https://github.com/codeboy2012/AniOS/releases/tag/v1.2
