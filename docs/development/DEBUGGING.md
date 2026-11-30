# Debugging

## Start with the failing command

Build scripts keep their full logs:

- `AniOS/build-device/build.log` — stable device build
- `AniOS/build-device-beta/build.log` — beta device build
- `AniOS/build-mac/` — macOS products and DMG staging
- `/tmp/anios-*` — commands in this documentation use temporary derived data

Search for the first `error:` rather than the last line. `xcodebuild` repeats a
summary at the end; the cause is usually earlier.

```bash
grep -n "error:" AniOS/build-device/build.log | head
```

If the Xcode project does not list a new Swift file, regenerate it:

```bash
python3 AniOS/tools/generate_xcodeproj.py
```

Never patch `project.pbxproj` by hand.

## Simulator

```bash
xcrun simctl list devices available
xcrun simctl boot "iPhone 17 Pro"
open -a Simulator
xcrun simctl install booted AniOS/build/Build/Products/Debug-iphonesimulator/AniOS.app
xcrun simctl launch booted com.anipm.anios
```

Useful checks:

- Stable: `xcrun simctl get_app_container booted com.anipm.anios data`
- Beta: `xcrun simctl get_app_container booted com.anipm.anios.beta data`
- Uninstall one channel without touching the other:
  `xcrun simctl uninstall booted com.anipm.anios.beta`
- Stream logs: open Console.app and filter by the app process, or launch with
  `--console` in Xcode.

If the app launches but shows no data, check network reachability and the
selected domain in Settings before changing decoding code.

## Playback

The player is a provider embed, not `AVPlayer`. A black frame can mean:

1. no advertised source for the episode;
2. the embed did not reach `ready` within 30 seconds;
3. an embed error, which should trigger variant fallback;
4. a blocked or offline network;
5. a provider-side change.

The app is designed to show distinct states for these. If it does not, capture
the episode, selected variant and visible message. Do not add DOM access or CSS
to hide provider controls; the app deliberately avoids that.

## Networking and domains

`DomainConfiguration` is the only builder of host-dependent URLs. If a request
fails, verify:

- the selected domain is one of the supported Ani.pm hosts or a validated custom
  host;
- the API path still uses the documented `/api/partner/v1` base;
- artwork rewriting still points at an allowed host;
- the failure is not a captured captive-portal or offline response.

Use the app's diagnostics/settings actions where available; do not add logging
that prints cookies, tokens or full provider responses.

## Website

```bash
cd website
npm run validate:source
npm run build
npm run links
```

- Manifest failure: read the first validator error; generation is atomic and
  leaves the previous files intact.
- Missing IPA: build one with `../AniOS/tools/make_ipa.sh stable` or `beta` and
  pass the correct `IPA_PATH`.
- Wrong origin or broken absolute URLs: set `SITE_ORIGIN` without a trailing
  slash, including any Pages base path.
- Missing download after deployment: both channels must be carried into the same
  Pages artifact; see [RELEASE-PROCESS.md](../releases/RELEASE-PROCESS.md).

## macOS and DMG

```bash
lipo -archs AniOS/build-mac/Build/Products/Release/AniOS.app/Contents/MacOS/AniOS
hdiutil verify AniOS/dist/Ani.dmg
```

If Finder layout scripting fails, the DMG still contains the app and
Applications symlink; the script reports this. Gatekeeper confirmation is
expected because the app is ad-hoc signed and not notarised.

## Documentation

```bash
python3 scripts/validation/check-docs.py
```

Fix links at their source. Do not add redirect stubs for moved documentation;
update every reference instead.
