# AniOS platform matrix

Status date: 26 November 2026. Everything below was run on this machine unless
it is explicitly marked as planned. Current channels are Stable 2.2 (4) and
Pre-Release 2.1 (3); the Android, tvOS and legacy iOS projects are separate v1.2
applications and are not AniOS targets.

## 1. One Apple application

There is **one** Apple product: the `AniOS` Xcode project with a single app
target that builds for iPhone, iPad and Mac. It has two release configurations,
not a second target, second macOS app or Catalyst target:

```
AniOS.xcodeproj
  AniOS.app        SUPPORTED_PLATFORMS = iphoneos iphonesimulator macosx
                   MACOSX_DEPLOYMENT_TARGET = 14.0
                   SUPPORTS_MACCATALYST = NO
                   Release       com.anipm.anios       Ani
                   Release-Beta  com.anipm.anios.beta  AniOS Beta
  AniOSTests       iOS only
```

The two configurations share every screen and service. The beta configuration
selects `AppIconBeta`, a distinct display name and bundle identifier, and the
`BETA` compilation condition; no App Group or shared defaults exist, so iOS gives
each configuration its own sandbox.

Shared by every Apple destination:

- `Core/Networking` (`HTTPClient`, `AniAPI`, `APIError`)
- `Core/Models` (`AnimeTitle`, `AnimeSeries`, `AnimeEpisode`, feed models)
- `Core/Services` (catalog, genre catalog, playback plan)
- `Core/Storage` (`LibraryStore` favourites + history, `SettingsStore`, `FileStore`)
- `Core/Utilities/PosterLoader` on the new `AniImage` type alias
- `Features/*` view models, `PlayerViewModel`, `PlayerBridge`
- `DesignSystem` (palette, type, components)
- `Features/Player/EmbedCoordinator` — one navigation/event policy shared by
  the UIKit and AppKit web hosts

Platform-specific code is confined to:

| File | Why it must branch |
| --- | --- |
| `Core/Support/Platform.swift` | `UIImage`/`NSImage` alias, dynamic colour provider, external URL opening, `.navigationBarTitleDisplayMode` / `.searchable` placement / `.fullScreenCover` shims, toolbar placement |
| `Features/Player/EmbedWebView.swift` | `UIViewRepresentable` vs `NSViewRepresentable` hosts (the `WKWebView` configuration differs) |

`App/AniOSApp.swift` opens a single `WindowGroup`; on Mac it declares
`.defaultSize(width: 1180, height: 780)` and `RootView` always uses the sidebar
shell. The 0–1, many-item layout differences live in the shared views, driven
by size class and width, not by duplicated screens.

## 2. Platform support matrix

### Apple

| Platform | Implemented | Built | Simulator-tested | Physical-tested |
| --- | --- | --- | --- | --- |
| iPhone (iOS 17+) | Yes | Yes | Yes | No |
| iPad (iPadOS 17+) | Yes | Yes | Yes | No |
| Mac (macOS 14+, Intel `x86_64`) | Yes, same target | Yes | Yes — launched from `/Applications` on this Intel Mac | No |
| Mac (macOS 14+, Apple Silicon `arm64`) | Yes, same target | Yes (slice present) | Not executed — no Apple Silicon host available | No |
| Apple TV | No | No | No | No |
| Apple Watch | No | No | No | No |

Verified this pass:

- `xcodebuild test` (iPhone 17 Pro, iOS 26.3): **69 executed, 3 live tests skipped, 0 failures**.
- `xcodebuild build -sdk macosx ARCHS="arm64 x86_64"`: **BUILD SUCCEEDED**.
- `lipo -archs Ani.app/Contents/MacOS/AniOS` → `x86_64 arm64` — the Release app
  and the app inside the DMG both report both slices.
- `CFBundleDisplayName` → `Ani`, `LSMinimumSystemVersion` → `14.0`.
- This host is an Intel Mac (12th Gen Core i7-12700KF, `uname -m` → `x86_64`),
  so the install test executed the **x86_64** slice natively.
- Installed by copying to `/Applications`, launched with `open`; process ran and
  the window was titled “Ani”. The test copy was then removed.
- The `arm64` slice is proven present by `lipo` but was not executed here.

The Mac window was **not** captured visually: `screencapture` returned only the
desktop, so the Mac interface has not been visually reviewed.

### Android

| Device class | Implemented | Built | Emulator/device-tested | Notes |
| --- | --- | --- | --- | --- |
| Phones | v1.2 WebView wrapper | Yes (`app-debug.apk`, 1.7 MB) | Not verified — emulator did not finish booting | See §4 |
| Tablets | same APK | Yes | No | `supports-screens` includes `large`/`xlarge` |
| Android TV | No | No | No | Missing leanback entry point; implied touchscreen feature blocks Play delivery |
| Wear OS | No | No | No | Needs a Wear module; phone APK is never delivered to a watch |

## 3. macOS distribution: Ani.dmg

`AniOS/tools/make_dmg.sh` builds the Release universal app, stages it, signs it
ad-hoc, applies the Finder layout and compresses the image.

```sh
./AniOS/tools/make_dmg.sh      # writes AniOS/dist/Ani.dmg
```

Artifact: `AniOS/dist/Ani.dmg`, 4,215,023 bytes in the last local build, volume
name `Ani`.

Contents and layout, verified by mounting the finished image:

| Check | Result |
| --- | --- |
| `Ani.app` present | Yes |
| `Applications` symlink → `/Applications` | Yes |
| Executable architectures | `x86_64 arm64` |
| `.DS_Store` written by Finder | Yes |
| Window bounds | `200,160,860,560` (660×400 pt) |
| `Ani.app` icon position | `165,200` |
| `Applications` icon position | `495,200` |
| Icon size | 120 pt |
| Background image | `.background/dmg-background.tiff` (1×/2× HiDPI pair) |
| Instruction | “Drag Ani into Applications” baked into the background |

The background is generated by `AniOS/tools/generate_dmg_background.swift`
(ink gradient, yuzu bloom, ANI wordmark, dashed drag arc, instruction line), so
the artwork is reproducible rather than a binary asset of unknown origin.

Installation was verified end to end: mount → copy `Ani.app` to `/Applications`
→ `open` → running process with a window → quit → remove.

### Signing and notarization

- The app is **ad-hoc signed** (`Signature=adhoc`, `TeamIdentifier=not set`).
  That is enough for a locally built copy to launch.
- Gatekeeper assessment is **not** satisfied: `spctl -a -vv Ani.app` → `rejected`.
  The DMG is therefore **not notarized and not Gatekeeper-clean** for downloads.
- To ship it publicly: sign with a Developer ID Application certificate and
  hardened runtime, `xcrun notarytool submit`, then `xcrun stapler staple` the
  DMG. No Apple credentials were available here, so none of that was attempted
  and no Gatekeeper compatibility is claimed.

## 4. Android: one codebase, one APK, and what is actually packaged

Current artifact: `Android/AniAndroid/app/build/outputs/apk/debug/app-debug.apk`
(`pm.ani.android`, versionName 1.2, minSdk 26, targetSdk 35, compileSdk 36).

`aapt2 dump badging` on that APK reports:

```
package: name='pm.ani.android' versionCode='2' versionName='1.2' ...
targetSdkVersion:'35'
uses-feature: name='android.hardware.faketouch'
supports-screens: 'small' 'normal' 'large' 'xlarge'
launchable-activity: name='pm.ani.android.MainActivity'
```

That one line — the **implied required `android.hardware.faketouch`** — is the
concrete reason this APK is not a TV APK: Play withholds it from devices without
touch, and the manifest has no `LEANBACK_LAUNCHER` entry or TV banner anyway.

Packaging decision (documented, not yet implemented):

1. **One source tree, one application ID** — `pm.ani.android` stays the single
   app id for every form factor.
2. **One APK is technically able to serve phone, tablet and TV** once the
   manifest declares `android.hardware.touchscreen` / `faketouch`
   `required="false"`, adds a `LEANBACK_LAUNCHER` intent filter with a banner,
   and the UI gains D-pad focus handling. A WebView wrapper cannot satisfy the
   D-pad requirement, so a Compose shell is required before that claim is made.
3. **Wear OS needs a separate package** — Google Play does not deliver a phone
   APK to a watch, and the watch UI is a different size class. The maintainable
   shape is one Gradle project with `:app` (phone/tablet/TV) and `:wear` sharing
   a `:core` module, published as one App Bundle with device-specific splits.
4. **Distinguish the artifacts** — one codebase ≠ one APK ≠ one AAB. An AAB is
   what Play accepts; Play then generates per-device splits (ABI, density,
   form factor). A single universal APK installs everywhere the manifest allows
   but is not what Play recommends for distribution.

None of the TV/Wear work above is implemented, and no install was verified:
the phone AVD did not finish booting in this session, and this machine has no
Android TV or Wear system images.

## 5. Build and verification commands

```sh
# iOS + iPadOS tests
xcodebuild test -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO

# macOS universal Release
xcodebuild build -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -configuration Release -sdk macosx ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO

# Architectures of the produced app
lipo -archs <build>/Ani.app/Contents/MacOS/AniOS

# DMG
./AniOS/tools/make_dmg.sh

# Android (JDK from Android Studio's bundled JBR)
cd Android/AniAndroid && JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" \
  ./gradlew assembleDebug
```

## 6. Known limitations

- No physical Apple or Android device was used. The Mac app ran natively on
  this Intel machine; the Apple Silicon slice is proven present, not executed.
- The Mac UI was not visually inspected (screen capture returned the desktop).
- tvOS and watchOS targets do not exist yet; the existing `tvOS/AniTVApp` v1.2
  companion is untouched.
- The Ani.pm embed has no documented way to hide its own chrome, so on Mac the
  native-controls mode still shows the player's chrome beneath the app bar
  (documented in `docs/RESEARCH.md §3.6`); the two modes are never drawn at once.
- Android TV / Wear support is a plan with evidence, not a working build.

---

## 7. Platform matrix — 2.0

| Platform | Navigation | Verified |
| --- | --- | --- |
| iPhone | System tab bar, one stack per tab, `.searchable` | Simulator (iPhone 17 Pro, iOS 26.3): builds, launches, live catalogue, tests 69/0 |
| iPad | **No sidebar.** Top glass section bar in the navigation bar's principal slot; one stack per section; portrait and landscape | iPad Pro 11-inch (M5), iOS 26.3: launched, top bar visible, no source list, live Home rendered |
| macOS | Native `NavigationSplitView` source list, readable-width settings/detail panes, keyboard shortcuts for transport | Universal 2 release build (`x86_64 arm64`); launched from the build output and stayed running; UI not visually inspected |
| tvOS / Android | Existing v1.2 apps untouched | Not rebuilt in this milestone |

### Universal 2 and packaging

```
lipo -archs Ani.app/Contents/MacOS/AniOS   →  x86_64 arm64
Ani.dmg                                     →  4.3 MB, both slices,
                                                Applications symlink present,
                                                Finder layout applied
```

The Apple Silicon slice is present and was produced by the compiler; it was not
**executed** on this Intel host. No notarisation is possible without a Developer
ID, so a downloaded copy still needs Gatekeeper's Open confirmation.

### What was not verified

- Physical iPhone/iPad playback, audio routing, AirPlay, PiP.
- Apple Silicon execution.
- Mac visual inspection (the app was launched and stayed running, but its
  window was not captured or reviewed).
- Live-network tests are opt-in and were skipped in the default suite.
