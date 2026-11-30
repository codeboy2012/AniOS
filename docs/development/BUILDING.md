# Building

All commands are run from the repository root unless stated otherwise. Build
output is ignored by Git.

## iOS and iPadOS simulator

```bash
xcodebuild build -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -configuration Debug -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath AniOS/build CODE_SIGNING_ALLOWED=NO
```

Do not force `ARCHS=arm64` on an Intel Mac for the simulator. Let Xcode choose
the simulator architecture; device builds are arm64.

## Unsigned device IPA

The script validates the bundle identifier before packaging and prints the
version, build, size and SHA-256.

```bash
./AniOS/tools/make_ipa.sh stable   # Release, com.anipm.anios
./AniOS/tools/make_ipa.sh beta     # Release-Beta, com.anipm.anios.beta

# Optional CI overrides:
VERSION=2.2 BUILD=5 ./AniOS/tools/make_ipa.sh beta
```

Output:

- `AniOS/dist/AniOS-<version>-unsigned.ipa`
- `AniOS/dist/AniOS-<version>-beta-unsigned.ipa`

The IPA is unsigned. AltStore, SideStore or LiveContainer signs it with the
user's Apple ID. Build logs are written to `AniOS/build-device/build.log` or
`AniOS/build-device-beta/build.log`.

## macOS Universal 2

```bash
xcodebuild build -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -configuration Release -sdk macosx -derivedDataPath AniOS/build-mac \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO
lipo -archs AniOS/build-mac/Build/Products/Release/AniOS.app/Contents/MacOS/AniOS
```

Expected output: `x86_64 arm64`.

## DMG

```bash
./AniOS/tools/make_dmg.sh
```

The script builds the Universal 2 app, stages `Ani.app` and an Applications
symlink, applies an ad-hoc signature, draws the Finder layout when Automation
permission is available, compresses and verifies the image. Output:
`AniOS/dist/Ani.dmg`.

It is not notarised. A downloaded copy requires Gatekeeper confirmation on first
launch.

## Tests

```bash
xcodebuild test -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/anios-tests CODE_SIGNING_ALLOWED=NO
```

See [TESTING.md](TESTING.md) for suites, skips and live checks.

## Android (legacy v1.2)

The project is `Android/AniAndroid`, application ID `pm.ani.android`, version
1.2 (versionCode 2), minSdk 26, targetSdk 35, compileSdk 36. It uses AGP 9.5.3
and Gradle 9.6.0.

```bash
cd Android/AniAndroid
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" \
  ./gradlew :app:assembleDebug --no-daemon
```

For a release APK:

```bash
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" \
  ./gradlew clean :app:assembleRelease --no-daemon
```

The APK is unsigned. This is a WebView wrapper, not AniOS.

## tvOS (legacy v1.2)

```bash
xcodebuild build -project tvOS/AniTV.xcodeproj -scheme AniTV \
  -configuration Debug -sdk appletvsimulator \
  -destination 'generic/platform=tvOS Simulator' \
  -derivedDataPath /tmp/anios-tvos CODE_SIGNING_ALLOWED=NO
```

The project uses deployment target tvOS 17, marketing version 1.2, build 4, and
the template bundle identifier `com.example.anitv`. A device archive is unsigned
and requires your own signing identity to install.

## Legacy iOS v1.2 wrapper

```bash
xcodebuild -list -project legacy/ios-v1.2/AniApp.xcodeproj
xcodebuild build -project legacy/ios-v1.2/AniApp.xcodeproj -scheme Ani \
  -configuration Debug -sdk iphonesimulator \
  -derivedDataPath /tmp/anios-legacy-ios CODE_SIGNING_ALLOWED=NO
```

The project references its sources relative to its own directory; keep
`AniApp.xcodeproj` and `AniApp/` together.

## Website

```bash
cd website
npm ci
npm run build        # static output in website/dist
npm run verify       # validate manifests + build + internal links
```

Node 20+ is required. Manifest generation needs macOS `unzip` and `plutil`. See
[`website/README.md`](../../website/README.md) for release-data variables and
manifest rules.

## Regenerating generated files

```bash
python3 AniOS/tools/generate_xcodeproj.py   # after Swift file changes
swift AniOS/tools/generate_brand_assets.swift
swift AniOS/tools/generate_dmg_background.swift
swift AniOS/tools/generate_beta_icon.swift
```

Brand generators write to `AniOS/Branding/`. Do not edit generated icon catalogues
by hand when the generator can reproduce them.

## Version and build numbers

`VERSION` maps to `CFBundleShortVersionString`; `BUILD` maps to
`CFBundleVersion`. Marketing versions are numeric (Apple rejects a `-beta`
suffix in the plist); the channel is carried by the bundle identifier, the
filename suffix and the release tag.
