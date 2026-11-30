# Ani TV companion (legacy v1.2)

This is the preserved v1.2 Apple TV companion. It is not an AniOS target and
AniOS 2.x does not build for tvOS. See the
[platform matrix](../docs/platform-support/PLATFORM-MATRIX.md).

The Apple TV app displays a QR code for the Ani domain selected by the Apple TV's region setting: US uses `ani.pm`, New Zealand `ani.nz`, British Virgin Islands `ani.vg`, Pakistan `anipm.pk`, and other regions default to `anipm.pk`. The QR destination does not change as a network fallback.

An **AirPlay Help** dropdown explains why a phone is needed and gives simple connection steps. It also explains the Ani app versus website choice: Apple TV cannot inspect apps installed on a separate phone. Automatic app opening requires the Ani website to be configured for app links, which only the website's owner can set up.

This is a companion screen rather than a direct website player. Apple does not support web views in tvOS, so an iOS-style WKWebView wrapper cannot run on Apple TV. A direct native streaming app would need a supported Ani catalog and playback API; this repository does not have one.

The current release is 1.2 (build 4). An unsigned release archive can be produced without a signing team:

```sh
xcodebuild -project tvOS/AniTV.xcodeproj -scheme AniTV -configuration Release \
  -sdk appletvos -destination 'generic/platform=tvOS' -archivePath dist/AniTV.xcarchive \
  archive CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
```

tvOS has no IPA sideload format, so the archive is the distribution artifact. The bundle identifier is still the template value `com.example.anitv`.

Open `tvOS/AniTV.xcodeproj` in Xcode. Set a unique bundle identifier and signing team before installing on Apple TV. The tvOS SDK/runtime must be installed in Xcode to build and run it. Full commands are in [Building](../docs/development/BUILDING.md).
