# AniOS

AniOS is a native SwiftUI client for [Ani.pm](https://ani.pm) on iPhone, iPad and
Mac. Browsing, search, discovery, details, favourites, history and settings are
native; only video uses Ani.pm's official web player. It is an independent
project and is not affiliated with Ani.pm.

- **iPhone and iPad:** iOS 17 or later, one universal app.
- **Mac:** macOS 14 or later, Universal 2 (`arm64` + `x86_64`), no Catalyst.
- **No account, analytics, telemetry or third-party runtime SDKs.**
- **Two installable channels:** Stable (`com.anipm.anios`) and Pre-Release
  (`com.anipm.anios.beta`), with separate data.

The repository also preserves the earlier v1.2 iOS wrapper, Android app and
Apple TV companion. Those are separate legacy projects, not AniOS builds.

## Install

AniOS is distributed as an **unsigned IPA**. AltStore, SideStore or LiveContainer
signs it with your own Apple ID. There is no App Store or TestFlight build.

The permanent source is designed to list both channels:

| Source | URL |
| --- | --- |
| AltStore / LiveContainer | `https://codeboy2012.github.io/AniOS/apps.json` |
| SideStore | `https://codeboy2012.github.io/AniOS/apps-sidestore.json` |

> GitHub Pages is not enabled yet, so those URLs are not live. The website
> source and release workflows are in [`website/`](website/README.md). Local
> installation from a built IPA is documented in
> [`docs/distribution/SIDELOADING.md`](docs/distribution/SIDELOADING.md).

The macOS DMG is ad-hoc signed and not notarised; Gatekeeper asks for
confirmation on first launch. Physical-device and sideloader installation have
not been verified in this environment.

## Build from source

Requirements: Xcode 16 or later with the iOS 17+ and macOS 14+ SDKs, Python 3
for the project generator, and Node 20+ only for the website.

```bash
# iOS/iPadOS simulator
xcodebuild -project AniOS/AniOS.xcodeproj -scheme AniOS -configuration Debug \
  -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath AniOS/build CODE_SIGNING_ALLOWED=NO build

# macOS Universal 2
xcodebuild -project AniOS/AniOS.xcodeproj -scheme AniOS -configuration Release \
  -sdk macosx -derivedDataPath AniOS/build-mac \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build

# Unsigned device IPAs
./AniOS/tools/make_ipa.sh stable
./AniOS/tools/make_ipa.sh beta

# Tests
xcodebuild test -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath AniOS/build CODE_SIGNING_ALLOWED=NO
```

See [`docs/development/BUILDING.md`](docs/development/BUILDING.md) and
[`docs/development/TESTING.md`](docs/development/TESTING.md) for the full matrix,
including Android, tvOS, DMG and website commands. After adding or removing a
Swift file, regenerate the Xcode project with
`python3 AniOS/tools/generate_xcodeproj.py`; do not hand-edit the generated
project.

## Repository map

| Path | Purpose |
| --- | --- |
| `AniOS/` | Current SwiftUI app, tests, generated project, branding and build tools |
| `website/` | Official Astro site, release data, manifests and validation |
| `docs/` | Architecture, development, distribution, licensing, platform and release documentation |
| `Android/AniAndroid/` | Legacy v1.2 Android WebView app |
| `tvOS/` | Legacy v1.2 Apple TV companion |
| `legacy/ios-v1.2/` | Legacy v1.2 iOS wrapper and local test server |
| `ThirdParty/uBlockOrigin/` | GPL-3.0-or-later notices and corresponding source for the legacy wrapper |

Start at [`docs/README.md`](docs/README.md) for the documentation index, or read
the app-specific [`AniOS/README.md`](AniOS/README.md) and
[`website/README.md`](website/README.md).

## License

Original AniOS source code is released under the [MIT License](LICENSE).
Copyright © 2026 codeboy2012.

The MIT License does **not** cover Ani.pm branding, catalogue data, anime
artwork, the provider player, third-party libraries, or the bundled uBlock
Origin Lite materials. Those remain under their own terms. Read
[`docs/licensing/LICENSE-AUDIT.md`](docs/licensing/LICENSE-AUDIT.md) before
redistributing assets or builds. AniOS is not affiliated with or endorsed by
Ani.pm.

## Contributing

Bug reports should include the channel, version and build, device, OS version,
and reproduction steps. Code, documentation and website contributions are
welcome; read [`CONTRIBUTING.md`](CONTRIBUTING.md) first. Participation is
governed by the [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md). Security issues go
through [`SECURITY.md`](SECURITY.md), not public issues.
