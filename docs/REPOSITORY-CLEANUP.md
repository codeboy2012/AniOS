# Repository cleanup report

Date: 26 November 2026. Branch: `main`. HEAD: `bfc865f` (`chore: release 1.2
for iOS, tvOS and Android`). No commit, push, history rewrite, tag change or
published-artifact change was made.

## 1. Original repository problems

The tracked repository was the v1.2 release: 51 files containing the legacy iOS
wrapper, Android app, tvOS companion, uBlock notices and a root README about
those apps. The entire AniOS 2.x project was untracked working-tree content.

Problems found before the moves:

- The root README described the legacy wrapper, not the current AniOS product.
- The official website lived at `AniOS/website/`, making the public site look
  like an app build artifact and forcing workflows into a nested directory.
- Documentation was split across root `docs/`, `AniOS/docs/` and
  `AniOS/website/docs/`, with duplicated release/distribution material.
- The legacy iOS wrapper and an old test server sat at the root beside current
  work.
- There was no root LICENSE, contribution guide, code of conduct, security
  policy, support guide, changelog, issue template, pull-request template,
  `.gitattributes` or `.editorconfig`.
- macOS AppleDouble metadata (`._*`) was scattered through source, docs and
  local build output.
- Local build output and dependencies dominated the directory: about 4.1 GB of
  derived data, 2.1 GB of `node_modules`, and local IPA/DMG output.
- No byte-identical screenshot duplicates were found, but app-doc screenshots
  overlapped in purpose with website screenshots and were unreferenced.
- The website's release metadata and manifests were already single-source and
  validated; that architecture was retained.

The full pre-change inventory and risk assessment is in
[REPOSITORY-AUDIT.md](REPOSITORY-AUDIT.md).

## 2. New directory structure

```text
Ani.pm/
├── LICENSE, README.md, CONTRIBUTING.md, CODE_OF_CONDUCT.md
├── SECURITY.md, SUPPORT.md, CHANGELOG.md
├── .gitattributes, .editorconfig, .gitignore
├── .github/
│   ├── ISSUE_TEMPLATE/{bug_report.yml,feature_request.yml,config.yml}
│   ├── PULL_REQUEST_TEMPLATE.md
│   ├── LABELS.md
│   └── workflows/{anios-website.yml,anios-prerelease.yml}
├── AniOS/
│   ├── AniOS/                  App, Core, Features, DesignSystem, Resources
│   ├── AniOSTests/
│   ├── AniOS.xcodeproj/        generated
│   ├── Branding/               masters and generated platform art
│   ├── tools/                  project, IPA, DMG and brand generators
│   └── dist/                   local output, ignored
├── website/
│   ├── src/, public/, scripts/, package.json, astro.config.mjs
│   └── README.md
├── Android/AniAndroid/         preserved v1.2 WebView app
├── tvOS/                       preserved v1.2 companion
├── legacy/ios-v1.2/            archived wrapper, project and test server
├── ThirdParty/uBlockOrigin/    GPL notices and corresponding source
├── distribution/README.md      pointer to authoritative generated artifacts
├── docs/
│   ├── architecture/, development/, distribution/, licensing/
│   ├── platform-support/, releases/, assets/screenshots/
│   ├── REPOSITORY-AUDIT.md
│   └── REPOSITORY-CLEANUP.md
└── scripts/validation/check-docs.py
```

`AniOS/Configuration` was not created: build settings live in the generated
Xcode project and both configurations already work. No empty future-platform
directories or duplicate nested `Sources` trees were added.

## 3. Files moved

| From | To |
| --- | --- |
| `AniOS/website/` | `website/` |
| `AniOS/Brand/` | `AniOS/Branding/` |
| `AniApp/`, `AniApp.xcodeproj/` | `legacy/ios-v1.2/` |
| `ANI-WRAPPER-README.md` | `legacy/ios-v1.2/README.md` |
| `tools/local-test-server.py` | `legacy/ios-v1.2/local-test-server.py` |
| `AniOS/docs/ARCHITECTURE.md` | `docs/architecture/OVERVIEW.md` |
| `AniOS/docs/{AUTHENTICATION,SETTINGS,PERFORMANCE,PRODUCT-AUDIT,RESEARCH}.md` | `docs/architecture/` |
| `AniOS/docs/BRAND.md` | `docs/architecture/BRANDING.md` |
| `AniOS/docs/PLATFORM.md` | `docs/platform-support/PLATFORM-MATRIX.md` |
| `AniOS/website/docs/DEPLOYMENT.md` | `docs/development/DEPLOYMENT.md` |
| `AniOS/website/docs/RELEASE-AUTOMATION.md` | `docs/releases/RELEASE-PROCESS.md` |
| `AniOS/website/docs/SIDeloading.md` | `docs/distribution/SIDELOADING.md` |
| `AniOS/website/docs/RESEARCH.md` | `docs/architecture/WEBSITE-RESEARCH.md` |
| `docs/RELEASE-1.2.md` | `docs/releases/RELEASE-1.2.md` |
| `docs/SCREEN-TIME-ATTRIBUTION.md` | `docs/platform-support/SCREEN-TIME-ATTRIBUTION.md` |
| `docs/screenshots/` | `docs/assets/screenshots/` |

All workflow working directories, package cache paths, IPA/output paths, brand
generator paths, DMG asset paths and documentation links were updated.

## 4. Files removed

- **37 AppleDouble metadata files** (`._*`), including files inside local build
  output and Xcode project directories. These are macOS metadata, not source.
- No tracked source file, screenshot, asset, manifest, release note, IPA, DMG,
  tag or release was deleted.
- The screenshot set was retained. The historical captures are now linked from
  `legacy/ios-v1.2/README.md`; the website captures remain in
  `website/public/screenshots/`.
- Empty directories left by moves were removed.

The deletion lines in `git status` for `AniApp/`, `docs/RELEASE-1.2.md`,
`docs/screenshots/` and the old README represent moves to untracked new paths.
They are not content loss.

A duplicate scan found only intentional copies: the four legacy provider
favicons are identical, the brand master is intentionally copied into the
watchOS art and website icon, and the macOS master is copied into the generated
macOS icon set. No accidental source duplicate was found. All website and
legacy screenshots have a reference; future-platform brand folders are retained
because they are generated outputs of the single branding source.

## 5. Files preserved

- Both current IPAs and the DMG in `AniOS/dist/` (local, ignored).
- `website/public/apps.json`, `apps-sidestore.json`, `releases.json` and
  `website/public/downloads/` (published artifacts and metadata were not
  regenerated or modified).
- Both release workflows and their channel-isolation assertions.
- All 41 AniOS Swift source files and 8 test files.
- The generated Xcode project and its three configurations.
- Brand masters, generated icons and screenshots.
- Android v1.2, tvOS v1.2 and the archived legacy iOS wrapper.
- `ThirdParty/uBlockOrigin/` license, source archives and filter inputs.
- The root local `Ani-unsigned.ipa` was left untouched and ignored.

## 6. Architecture improvements

The AniOS Swift architecture already had clear boundaries: `App`, `Core`
(models, networking, services, settings, storage, support, utilities),
`Features`, `DesignSystem` and `Resources`, with platform differences confined
to the app shell and the embed host. No code refactor was forced; changing a
working generated target for cosmetic directory symmetry would add risk without
a user benefit.

Repository-level improvements:

- The website is now a top-level product with its own scripts, data and docs.
- Branding is named `Branding` and remains the single generated source for
  platform icon sets.
- Release data remains single-source in `website/src/data/releases.json`; both
  manifests are generated from it and real IPAs.
- Stable and pre-release identities, configurations, bundle IDs and pipelines
  remain separate. A beta update cannot overwrite the stable entry.
- Build/release scripts remain in `AniOS/tools/` to avoid breaking tested
  commands; only their path assumptions were updated.
- A documentation validator now checks local links and stale paths.

## 7. Dependency changes

No dependency was added or removed.

- AniOS: Apple frameworks only.
- Android v1.2: Android framework and Gradle/AGP build tooling only.
- tvOS v1.2: Apple frameworks only.
- Website: five direct packages, all used: Astro 5.18.2 (MIT),
  `@astrojs/sitemap` 3.7.6 (MIT), `@astrojs/check` 0.9.12 (MIT), Ajv 8.20.0
  (MIT), TypeScript 5.9.3 (Apache-2.0).
- Legacy iOS wrapper: uBlock Origin Lite at commit
  `b8a305eec6fbfa2269b1321c58783191b24de7f0`, GPL-3.0-or-later.

The full inventory, including the 455-package website lockfile, LGPL Sharp/libvips
build binaries and the unresolved `zod-to-ts` license field, is in
[DEPENDENCIES.md](licensing/DEPENDENCIES.md).

## 8. Licensing findings

- Original project code and original branding can be MIT licensed.
- Ani.pm names, marks, catalogue data, anime artwork, provider player/embed and
  provider icons are not owned or licensed by this project and are excluded from
  the MIT grant.
- Screenshots are project captures but contain third-party artwork; downstream
  reuse needs a separate rights review.
- The legacy wrapper's uBlock Origin Lite is GPL-3.0-or-later; its license,
  source archives and filter inputs are preserved. A legacy IPA must not be
  described as wholly MIT.
- `sidestore-source.schema.json` has no license header; its upstream license is
  flagged for confirmation.
- `astro/node_modules/zod-to-ts` 1.2.0 has no license field in installed
  metadata; it is build-time only and not redistributed by the static site.
- No fonts or third-party UI libraries are bundled by AniOS.

Details and unresolved actions are in
[LICENSE-AUDIT.md](licensing/LICENSE-AUDIT.md).

## 9. MIT License implementation

- Added root [LICENSE](../LICENSE) with the complete standard MIT text.
- Copyright line: `Copyright (c) 2026 codeboy2012`.
- `codeboy2012` is the repository owner's established GitHub identity; no legal
  name was present in the repository. The audit records this as an assumption to
  replace if a legal entity is required.
- The root README links the license and explains its scope.
- The website footer and About page link the license.
- The release checklist requires the license and third-party notices to be
  included in release documentation.
- No donation/FUNDING information was invented.

## 10. Third-party asset concerns

- Catalogue posters, banners, episode images and character artwork remain
  Ani.pm/provider property; the app loads them at runtime and does not relicense
  them.
- Website and documentation screenshots display that artwork. They are retained
  for product documentation but are marked for rights review before downstream
  reuse.
- The legacy wrapper includes provider domain favicons and a provider site icon
  that are not MIT.
- uBlock Origin Lite is GPL-3.0-or-later and requires corresponding source and
  notices on redistribution. Its filter lists may add their own terms.
- No unlicensed font, stock image or copied proprietary website code was added.

## 11. Documentation changes

- Replaced the root README with a concise AniOS-first guide: platforms, install,
  source build, repository map, license, support and contributing.
- Added a documentation index at [docs/README.md](README.md).
- Added architecture, development (getting started, building, testing, code
  style, debugging), distribution, licensing, platform and release documents.
- Preserved all substantive research in `docs/architecture/`, including confirmed
  versus unverified behavior.
- Added release checklist, label guidance, issue forms and a pull-request form.
- Added a local-link/stale-path validator at
  `scripts/validation/check-docs.py`.
- Updated app, Android, tvOS, website and legacy READMEs for the new paths and
  current test/version facts.

## 12. GitHub organization changes

- Added bug-report and feature-request issue forms with a config that disables
  blank issues and links documentation, support and security.
- Added pull-request template, contribution guide, code of conduct, security
  policy, support guide and changelog.
- Added a short label guide; no labels were created in GitHub.
- Renamed workflow display names to `Release - Stable channel` and
  `Release - Pre-release channel`.
- Updated all workflow paths to root `website/` and `../AniOS/dist/`.
- Workflows retain minimal `contents: read` permissions and add only Pages/OIDC
  permissions in the deployment job.
- No workflow was added that commits to `main`; no duplicate publishing workflow
  was introduced; no funding file was added.

## 13. Build and test results

| Check | Result |
| --- | --- |
| Xcode project opens/lists | **Pass** — targets `AniOS`, `AniOSTests`; configs `Debug`, `Release`, `Release-Beta`; scheme `AniOS` |
| AniOS unit tests | **Pass** — 69 executed, 3 live tests skipped, 0 failures, iPhone 17 Pro simulator / iOS 26.3 |
| Stable IPA | **Built** — 2.0 (2), `com.anipm.anios`, arm64, 3,050,481 bytes; local SHA-256 `1dda56f5…ddf67` |
| Beta IPA | **Built** — 2.1 (3), `com.anipm.anios.beta`, arm64, 2,639,403 bytes; local SHA-256 `efc0721f…681b0` |
| macOS Release | **Pass** — `BUILD SUCCEEDED`; `lipo -archs` → `x86_64 arm64` |
| DMG | **Pass** — 4,215,019 bytes; app contains `x86_64 arm64`; Applications symlink present; Finder layout written |
| Android debug | **Pass** — `BUILD SUCCESSFUL`, 33 tasks up-to-date |
| tvOS simulator | **Pass** — `BUILD SUCCEEDED`; one pre-existing headermap warning |
| Legacy iOS simulator | **Pass** — `BUILD SUCCEEDED`; one pre-existing headermap warning |
| Website build | **Pass** — 14 pages; 599 internal links/assets resolve; 22 external links not fetched |
| Astro diagnostics | **Pass** — 0 errors, 0 warnings, 0 hints across 35 files |
| Source manifests | **Pass** — both schemas; stable 2.0 (2) and beta 2.1 (3); both download hashes/sizes verified |
| Stable/beta configuration | **Pass** — correct bundle IDs, display names, versions/builds, iOS 17/macOS 14 targets, universal arch |
| Documentation links | **Pass** — see section 16 and `scripts/validation/check-docs.py` |

The rebuilt local IPAs and DMG are not byte-identical to the previously
published files because archive timestamps differ. The generated manifests and
`website/public/downloads/` were not changed; they still validate against the
published artifacts. The new local hashes above must not be substituted into a
release without regenerating and republishing deliberately.

## 14. Platform verification

Verified locally:

- iPhone/iPad simulator build and test host.
- Intel macOS `x86_64` execution; `arm64` slice present but not executed.
- Android debug assembly, not installed or launched.
- tvOS simulator build, not installed on Apple TV hardware.
- Legacy iOS wrapper simulator build, not installed on hardware.
- Website static build and link validation; Pages was not deployed.

Not verified:

- Physical iPhone, iPad, Apple TV or Android device.
- Any actual AltStore, SideStore or LiveContainer installation/update.
- Apple Silicon native execution.
- Notarisation or Developer ID signing.
- GitHub Actions execution or live Pages URLs.
- AirPlay, Picture in Picture or every provider/regional variant.

## 15. Remaining cleanup and follow-up

This cleanup leaves no known broken source path or build. Remaining work is
external or rights-related:

1. Enable GitHub Pages and run both release workflows against real releases;
   confirm both download URLs and both manifests on the deployed origin.
2. Install/update both channels through a real sideloader on physical hardware.
3. Confirm the upstream license for `sidestore-source.schema.json` and
   `zod-to-ts`, then add notices if required.
4. Review screenshot/artwork rights before granting or implying downstream
   reuse.
5. Replace the `codeboy2012` copyright handle with a legal name/entity if
   required.
6. Replace the legacy tvOS template bundle identifier `com.example.anitv` only
   if that legacy project is ever distributed again.
7. Optionally delete ignored local build caches (`AniOS/build*`, root
   `build-*`, `website/node_modules`) to reclaim disk space; they are not part
   of the repository.
8. A future native Android/Watch/tvOS implementation should be a real project,
   not a pre-created empty directory.

The AniOS app architecture was audited and deliberately not rewritten; no
unnecessary abstraction or future-platform scaffold was added.

## 16. Current Git status

No commit, push, stage, tag change or history rewrite was performed.

```text
 M .gitignore
 M Android/AniAndroid/README.md
 M README.md
 M tvOS/README.md
 D ANI-WRAPPER-README.md
 D AniApp.xcodeproj/project.pbxproj
 D AniApp/*                         (moved to legacy/ios-v1.2/)
 D docs/RELEASE-1.2.md              (moved)
 D docs/SCREEN-TIME-ATTRIBUTION.md  (moved)
 D docs/screenshots/*               (moved)
 D tools/local-test-server.py       (moved)
?? .editorconfig
?? .gitattributes
?? .github/
?? AniOS/                           (new app source; website removed from it)
?? CHANGELOG.md
?? CODE_OF_CONDUCT.md
?? CONTRIBUTING.md
?? LICENSE
?? SECURITY.md
?? SUPPORT.md
?? distribution/
?? docs/README.md
?? docs/REPOSITORY-AUDIT.md
?? docs/REPOSITORY-CLEANUP.md
?? docs/architecture/
?? docs/assets/
?? docs/development/
?? docs/distribution/
?? docs/licensing/
?? docs/platform-support/
?? docs/releases/
?? legacy/
?? scripts/
?? website/
```

Counts: 4 modified tracked files, 28 tracked deletions (moves), 24 untracked
top-level entries, 0 staged changes. Git may report the moves as renames once
staged; nothing is staged in this working tree.

### Final source tree

```text
.
├── .editorconfig
├── .gitattributes
├── .gitignore
├── .github/
│   ├── ISSUE_TEMPLATE/{bug_report.yml,config.yml,feature_request.yml}
│   ├── LABELS.md
│   ├── PULL_REQUEST_TEMPLATE.md
│   └── workflows/{anios-prerelease.yml,anios-website.yml}
├── LICENSE
├── README.md
├── CONTRIBUTING.md
├── CODE_OF_CONDUCT.md
├── SECURITY.md
├── SUPPORT.md
├── CHANGELOG.md
├── AniOS/
│   ├── AniOS/{App,Core,Features,DesignSystem,Resources}/
│   ├── AniOSTests/
│   ├── AniOS.xcodeproj/
│   ├── Branding/{master,macos,tvos,watchos,android,dmg,preview}/
│   ├── tools/
│   └── dist/                       (ignored local output)
├── website/
│   ├── src/{components,data,layouts,pages,styles}/
│   ├── public/{screenshots,downloads}/
│   ├── scripts/{lib,schema}/
│   ├── astro.config.mjs
│   ├── package.json / package-lock.json
│   └── README.md
├── Android/
│   └── AniAndroid/                 (v1.2)
├── tvOS/
│   ├── AniTV.xcodeproj/
│   └── AniTVApp/
├── legacy/
│   └── ios-v1.2/{AniApp,AniApp.xcodeproj,README.md,local-test-server.py}
├── ThirdParty/
│   └── uBlockOrigin/               (GPL notices and source)
├── distribution/
│   └── README.md
├── docs/
│   ├── README.md
│   ├── REPOSITORY-AUDIT.md
│   ├── REPOSITORY-CLEANUP.md
│   ├── architecture/
│   ├── development/
│   ├── distribution/
│   ├── licensing/
│   ├── platform-support/
│   ├── releases/
│   └── assets/screenshots/
├── scripts/
│   └── validation/check-docs.py
└── Ani-unsigned.ipa                (preserved local legacy artifact, ignored)
```

Local ignored directories (`AniOS/build*`, `AniOS/dist`, root `build*`, root
`dist`, `website/node_modules`, `website/dist`) are intentionally excluded from
the source tree above.
