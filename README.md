# Ani apps

This repository contains separate app projects for iPhone/iPad, Android, and Apple TV.

## Screenshots

Screenshots below are grouped by app version. Open a section to see the phone, tablet, and TV layouts.

<details>
<summary>iOS · v1.2 · native error screen in light and dark</summary>

The screen shown when Ani cannot be reached. It explains the likely reason, offers steps, keeps the domain announcement, counts down to the automatic retry and hides technical detail behind a disclosure.

### iPhone, light appearance

![Ani error screen on iPhone in light appearance](docs/screenshots/v1.2/iphone-offline-light.png)

### iPhone, dark appearance

![Ani error screen on iPhone in dark appearance](docs/screenshots/v1.2/iphone-offline-dark.png)

</details>

<details>
<summary>Apple apps · v1.1 · iOS/iPadOS 26.3 and tvOS 26.2</summary>

### iPhone

![Ani on iPhone, iOS 26.3](docs/screenshots/v1.1/iphone-ios-26.3.png)

### iPad

![Ani on iPad, iPadOS 26.3](docs/screenshots/v1.1/ipad-ipados-26.3.png)

### Apple TV

![Ani Apple TV companion, tvOS 26.2](docs/screenshots/v1.1/apple-tv-tvos-26.2.png)

</details>

<details>
<summary>Android · v1.0</summary>

Phone, tablet, and TV screenshots will be added after the Android SDK setup is completed.

</details>

## Projects

| Folder | Project | Notes |
| --- | --- | --- |
| `AniApp.xcodeproj` and `AniApp/` | iOS app (1.2) | Open `AniApp.xcodeproj` in Xcode. Builds an unsigned IPA only after signing settings are configured. See `ANI-WRAPPER-README.md` and `tools/local-test-server.py` for the error-handling tests, and `docs/SCREEN-TIME-ATTRIBUTION.md` for how iOS attributes the embedded website in Screen Time. |
| `Android/AniAndroid/` | Android app | Open this folder in Android Studio. Uses Android WebView and needs an Android SDK installed. |
| `tvOS/AniTV.xcodeproj/` | Apple TV companion | A QR and AirPlay companion. tvOS does not support WKWebView, so it cannot directly show Ani.pm as a web wrapper. |

Ani’s primary domain is `anipm.pk`. The iOS app starts there, tries Ani’s other live domains (`ani.nz`, `ani.vg`, `ani.pm`) if a page cannot be loaded, and only accepts a page when the final HTTP response is 200. When Ani cannot be shown it explains the likely reason, follows the system light/dark appearance, retries every five seconds and offers its own domain announcement. It uses uBlock Origin Lite on supported iOS versions and a host-scoped built-in ad blocker on older versions, plus WebKit CSS hiding for intrusive banners. The iOS app also opts in to Apple's App-Bound Domains, so WebKit itself refuses a top-level navigation to any host outside `anipm.pk`, `ani.nz`, `ani.vg` and `ani.pm`; outside links open in the browser instead. That is a WebKit privacy and navigation restriction, not a Screen Time bypass. The Android app blocks Ani’s observed popup script and tap-blocking layer. The Apple TV companion shows a QR code for opening Ani on an iPhone/iPad and then using AirPlay.

## Requirements

- Xcode with iOS and tvOS SDKs for the Apple projects.
- Android Studio or a compatible JDK, Gradle, and Android SDK for the Android project.

Set your own bundle/application identifiers and signing settings before distributing builds. Build outputs, local Xcode settings, Android SDK paths, signing keys, and generated packages are excluded from Git.

## Building

Build the iOS app for the Simulator (no signing needed):

```sh
xcodebuild -project AniApp.xcodeproj -scheme Ani -configuration Debug \
  -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath build-ios CODE_SIGNING_ALLOWED=NO build
```

Build an unsigned Release app for a device:

```sh
xcodebuild -project AniApp.xcodeproj -scheme Ani -configuration Release \
  -sdk iphoneos -derivedDataPath build-ios-release \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

Build the Apple TV companion:

```sh
xcodebuild -project tvOS/AniTV.xcodeproj -scheme AniTV -configuration Debug \
  -sdk appletvsimulator -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation)' \
  -derivedDataPath build-tv CODE_SIGNING_ALLOWED=NO build
```

Build the Android app from `Android/AniAndroid/` with JDK 17 or newer and an Android SDK that includes `platforms;android-36` (the project sets `compileSdk = 36` and `targetSdk = 35`):

```sh
./gradlew assembleDebug
```

`Ani-unsigned.ipa` in the project root is a local, reproducible output of the Release build; it is excluded from Git by the `*.ipa` rule.

## Status

| Platform | Project | Version | Verified build |
| --- | --- | --- | --- |
| iOS | `AniApp.xcodeproj` | 1.2 (7) | Unsigned Release build for device (`arm64`, platform IOS) and Debug for the iOS Simulator, both built with Xcode on 2026-11-26. Exercised on the iOS 26.3 and iOS 17.5 simulators. |
| tvOS | `tvOS/AniTV.xcodeproj` | 1.2 (4) | Unsigned Release archive for Apple TV (`arm64`, platform TVOS) and Debug for the tvOS Simulator, both built with Xcode on 2026-11-26. |
| Android | `Android/AniAndroid/` | 1.2 (versionCode 2) | `./gradlew clean :app:assembleRelease` produced an unsigned release APK on 2026-11-26 with JDK 25, Gradle 9.6.0, AGP 9.5.3, compileSdk 36, targetSdk 35 and minSdk 26. Not installed on a device or emulator. |

## Releases

The current stable release is **1.2**. Its GitHub release carries unsigned artifacts for all three platforms:

| Platform | Artifact | Version | Build |
| --- | --- | --- | --- |
| Android | `Ani-1.2-android-release-unsigned.apk` | 1.2 | versionCode 2 |
| iOS | `Ani-1.2-ios-unsigned.ipa` | 1.2 | 7 |
| tvOS | `AniTV-1.2-tvos-unsigned.xcarchive.zip` | 1.2 | 4 |

None of the artifacts is signed. Sign the APK with your own key before installing it, and sign the iOS IPA and tvOS archive with your own Apple identity; tvOS has no IPA format, so the companion ships as a zipped `.xcarchive`. Build commands, checksums and verification results are in [`docs/RELEASE-1.2.md`](docs/RELEASE-1.2.md).

## Third-party notices

The iOS project bundles uBlock Origin Lite. Its GPL-3.0-or-later license and corresponding source materials are in `ThirdParty/uBlockOrigin/`.
