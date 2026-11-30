# Ani 1.2 release verification

Release date: 2026-11-26. Tag: `v1.2` (first tagged release; the repository had no tags or releases before it).

| Platform | Artifact | Size (bytes) | SHA-256 |
| --- | --- | --- | --- |
| Android | `Ani-1.2-android-release-unsigned.apk` | 1,410,442 | `aa3e3e8fd6cde521467e7b46acecaaa33fdd7538d6f99c7693b201bb8a7a39fc` |
| iOS | `Ani-1.2-ios-unsigned.ipa` | 19,274,809 | `fc4db8a0c2bef83aed39e40d49b4df2cc971bed22b10321e5fe9a09d6f5faffe` |
| tvOS | `AniTV-1.2-tvos-unsigned.xcarchive.zip` | 625,585 | `1f08db168362d03de4d0c200e15224289f48443597282f065a76973528de7257` |

All three artifacts are **unsigned**. No signing identity, provisioning profile, keystore or private key was used or produced.

## Versioning

- iOS: marketing version `1.2`, build `7` — unchanged; the project was already at that version.
- tvOS: marketing version raised `1.1` → `1.2` and build `3` → `4` so the companion ships under the same release version with an incremented build.
- Android: marketing version raised `1.0` → `1.2` and `versionCode` `1` → `2`, matching the release version while keeping the package's build counter monotonic.

## Android

Environment: JetBrains Runtime 25.0.4.1 (`/Applications/Android Studio.app/Contents/jbr/Contents/Home`), Gradle 9.6.0 through the committed wrapper, Android Gradle Plugin 9.5.3, compileSdk 36, targetSdk 35, minSdk 26, build-tools 36.0.0.

The machine had no `platforms;android-36` (only `android-37.0`) and no `sdkmanager`, so the platform was installed from Google's official index (`platform-36_r02.zip`, SHA-1 `2c1a80dd4d9f7d0e6dd336ec603d9b5c55a6f576`, verified) into `~/Library/Android/sdk/platforms`. `Android/AniAndroid/local.properties` points `sdk.dir` at that SDK; both it and the build directory are git-ignored.

```sh
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
cd Android/AniAndroid
./gradlew clean :app:assembleRelease
./gradlew test
```

Result: `BUILD SUCCESSFUL`. `./gradlew test` reports `NO-SOURCE` — the project contains no unit tests. `lintVitalRelease` ran as part of `assembleRelease` and passed.

Verification of `app/build/outputs/apk/release/app-release-unsigned.apk`:

- `unzip -t`: no errors; 14 entries including `classes.dex`, `AndroidManifest.xml`, `resources.arsc`.
- `aapt2 dump badging`: `package: name='pm.ani.android' versionCode='2' versionName='1.2'`, `minSdkVersion:'26'`, `targetSdkVersion:'35'`, `compileSdkVersion='36'`, `launchable-activity: pm.ani.android.MainActivity`.
- Permissions: `INTERNET`, `ACCESS_NETWORK_STATE` only.
- `aapt2 dump xmltree`: no `android:debuggable` attribute; `allowBackup=false`; `usesCleartextTraffic=false`.
- `apksigner verify`: `DOES NOT VERIFY — ERROR: Missing META-INF/MANIFEST.MF`, confirming the APK is unsigned.

Not performed: installation or launch on a physical device or emulator.

## iOS

```sh
xcodebuild -project legacy/ios-v1.2/AniApp.xcodeproj -scheme Ani \
  -configuration Release -sdk iphoneos -derivedDataPath build-ios-release \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build

# package
mkdir -p /tmp/AniIPA/Payload
COPYFILE_DISABLE=1 cp -R build-ios-release/Build/Products/Release-iphoneos/Ani.app /tmp/AniIPA/Payload/
(cd /tmp/AniIPA && zip -qry .../Ani-1.2-ios-unsigned.ipa Payload)
```

Result: `BUILD SUCCEEDED`.

Verification: `Payload/Ani.app` is present; `Info.plist` reports `com.anipm.app`, `1.2`, `7`, `DTPlatformName=iphoneos`, `MinimumOSVersion=15.0`; the Mach-O is `arm64` with `platform IOS`, `minos 15.0`, `sdk 26.2` (a device build, not a simulator build); `uBOLite.zip`, `DomainIcons`, `Assets.car` and both app icons are inside the bundle; there is no `_CodeSignature` directory and no `embedded.mobileprovision`.

The IPA is unsigned, so iOS will not install it until it is signed with a user's own identity and provisioning profile.

## tvOS

```sh
xcodebuild -project tvOS/AniTV.xcodeproj -scheme AniTV -configuration Release \
  -sdk appletvos -destination 'generic/platform=tvOS' -archivePath dist/AniTV-1.2.xcarchive \
  archive CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
(cd dist && zip -qry AniTV-1.2-tvos-unsigned.xcarchive.zip AniTV-1.2.xcarchive)
```

Result: `ARCHIVE SUCCEEDED`.

Verification: the archive contains `Products/Applications/AniTV.app` and a dSYM; its metadata reports `com.example.anitv`, `1.2`, `4`, scheme `AniTV`; the binary is `arm64` with `platform TVOS`, `minos 17.0`; there is no `_CodeSignature`.

A `.xcarchive` is the supported Xcode container for a tvOS app. tvOS has no IPA sideload format, so an IPA was deliberately not produced; the archive is distributed zipped to preserve its structure.

The bundle identifier is still the template value `com.example.anitv` and must be replaced, along with signing, before distribution.

## Tests

- Android: `./gradlew test` — no test sources; `lintVitalRelease` passed.
- iOS and tvOS: the projects define only the app targets, with no test targets.

## Not performed

Physical-device or emulator installation, on-device UI and playback checks, App Store Connect or TestFlight validation, and signing of any artifact.
