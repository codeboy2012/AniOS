# Distribution overview

AniOS ships through one permanent sideloading source with **two independent
applications**. Both are unsigned; the sideloader signs them with the user's
Apple ID.

| | Stable | Pre-Release |
| --- | --- | --- |
| Bundle identifier | `com.anipm.anios` | `com.anipm.anios.beta` |
| Display name | Ani | AniOS Beta |
| Xcode configuration | `Release` | `Release-Beta` |
| Version / build (current) | 2.2 (4) | 2.1 (3) |
| Manifest entry | AniOS | AniOS Pre-Release |
| Update behavior | replaces stable only | replaces beta only |

Stable and beta use separate sandboxes, settings and libraries. Neither uses App
Groups or shared defaults. They can be installed together. There is no in-app
channel switch and no cross-channel data sync.

## Manifests

Both files are generated from `website/src/data/releases.json` and real IPAs,
then validated before publication.

| File | Consumer | Shape |
| --- | --- | --- |
| `website/public/apps.json` | AltStore, LiveContainer | Full AltSource, two apps, screenshots and legacy fields |
| `website/public/apps-sidestore.json` | SideStore | Strict subset accepted by SideStore's published schema |

Canonical URLs, once GitHub Pages is enabled:

- `https://codeboy2012.github.io/AniOS/apps.json`
- `https://codeboy2012.github.io/AniOS/apps-sidestore.json`

The site is prepared but not deployed in the current repository state. Do not
publish these URLs as live until the Pages workflow has run successfully.

## Artifacts

| Artifact | Produced by | Notes |
| --- | --- | --- |
| `AniOS-<version>-unsigned.ipa` | `AniOS/tools/make_ipa.sh stable` | arm64, iOS 17+, stable bundle |
| `AniOS-<version>-beta-unsigned.ipa` | `AniOS/tools/make_ipa.sh beta` | arm64, iOS 17+, beta bundle |
| `Ani.dmg` | `AniOS/tools/make_dmg.sh` | macOS 14+, Universal 2, ad-hoc signed, not notarised |

Every IPA is unsigned. The website publishes SHA-256 and byte size so a download
can be verified before signing.

## Sideloaders

| Tool | What it does | Source |
| --- | --- | --- |
| AltStore | Downloads and signs with the configured Apple ID; refreshes in the background | `apps.json` |
| SideStore | Pairing file + VPN; signs locally; stricter manifest schema | `apps-sidestore.json` |
| LiveContainer | Runs the app inside its own signed container; does not sign guest apps the same way | `apps.json` or direct IPA import |

Read [SIDELOADING.md](SIDELOADING.md) for the verified URL schemes, update
behavior and the exact list of what was and was not tested. No sideloader
installation has been performed on physical hardware in this environment.

## Release pipelines

The workflows are described in [RELEASE-PROCESS.md](../releases/RELEASE-PROCESS.md):

- `.github/workflows/anios-website.yml` — stable releases;
- `.github/workflows/anios-prerelease.yml` — pre-release builds.

Each pipeline downloads the other channel's current files and carries them into
the same Pages deployment. A Pages deployment replaces the previous file set, so
publishing only one channel would break the other channel's download URL.

## No App Store or TestFlight

There is no App Store listing, TestFlight beta or notarised Developer ID build.
The project does not ask for, store or transmit Apple ID credentials,
certificates or provisioning profiles.
