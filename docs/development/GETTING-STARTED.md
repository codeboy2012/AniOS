# Getting started

## Prerequisites

| Tool | Needed for | Notes |
| --- | --- | --- |
| macOS + Xcode 16+ | AniOS app, tests, IPA, DMG | Tested with Xcode 26; iOS 17+ and macOS 14+ SDKs |
| Python 3 | Regenerating `AniOS.xcodeproj` | Standard library only |
| Node 20+ | Website build and validation | Workflow uses Node 22 |
| Android Studio / JDK 17+ | Legacy Android v1.2 | Only if working on that project |
| Xcode tvOS SDK/runtime | Legacy tvOS v1.2 | Only if working on that project |

No Ruby, CocoaPods, Carthage or Swift Package dependency is required. AniOS uses
Apple frameworks only.

## Clone and inspect

```bash
git clone https://github.com/codeboy2012/AniOS.git
cd Ani.pm
xcodebuild -list -project AniOS/AniOS.xcodeproj
ls docs
```

The shared scheme is `AniOS`. The generated project has three configurations:
`Debug`, `Release` (stable bundle) and `Release-Beta` (beta bundle).

## Run in the simulator

```bash
xcodebuild build -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -configuration Debug -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath AniOS/build CODE_SIGNING_ALLOWED=NO

xcrun simctl boot "iPhone 17 Pro" 2>/dev/null || true
open -a Simulator
xcrun simctl install booted AniOS/build/Build/Products/Debug-iphonesimulator/AniOS.app
xcrun simctl launch booted com.anipm.anios
```

If that simulator name does not exist, list destinations with:

```bash
xcodebuild -showdestinations -project AniOS/AniOS.xcodeproj -scheme AniOS
```

## Run the tests

```bash
xcodebuild test -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/anios-tests CODE_SIGNING_ALLOWED=NO
```

Live network tests stay skipped unless `TEST_RUNNER_ANiOS_LIVE_CHECK=1` is set.
See [TESTING.md](TESTING.md).

## Open the project in Xcode

Open `AniOS/AniOS.xcodeproj` and select the `AniOS` scheme. For a device build,
choose your team under **Signing & Capabilities**, or keep
`CODE_SIGNING_ALLOWED=NO` for an unsigned command-line build. Select
`Release-Beta` to run the pre-release identity alongside a stable install.

Do not edit `project.pbxproj` by hand. After adding or removing a Swift file:

```bash
python3 AniOS/tools/generate_xcodeproj.py
```

## Website

```bash
cd website
npm install
npm run dev
```

Open `http://127.0.0.1:4321`. Run `npm run verify` before a pull request. The
site needs macOS `unzip` and `plutil` only when generating manifests from an IPA.

## Where to go next

- [Building](BUILDING.md) — every platform and artifact command.
- [Testing](TESTING.md) — test suites and opt-in live checks.
- [Architecture overview](../architecture/OVERVIEW.md) — how the app is organized.
- [Contributing](../../CONTRIBUTING.md) — conventions and pull requests.
