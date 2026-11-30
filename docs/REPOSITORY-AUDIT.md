# Repository audit — November 2026

This audit was completed before files were moved. The repository is on `main`
at `bfc865f` (`chore: release 1.2 for iOS, tvOS and Android`). `AniOS/` and
`.github/` are untracked work; the rest of the repository is the tracked v1.2
release. No commit or push was made.

## 1. Current structure

```text
Ani.pm/
├── AniApp/                     tracked v1.2 WKWebView iOS app
├── AniApp.xcodeproj/           tracked v1.2 Xcode project
├── ANI-WRAPPER-README.md       long legacy iOS wrapper notes
├── Android/AniAndroid/         tracked v1.2 WebView Android app
├── tvOS/                       tracked v1.2 QR/AirPlay companion
├── ThirdParty/uBlockOrigin/    GPLv3 source and notices for the v1.2 wrapper
├── AniOS/                      untracked AniOS 2.0 app
│   ├── AniOS/                  Swift sources and asset catalogue
│   ├── AniOSTests/             Swift tests
│   ├── AniOS.xcodeproj/        generated project
│   ├── Brand/                  generated master and platform brand assets
│   ├── docs/                   app architecture and research
│   ├── tools/                  project, IPA and DMG generators
│   ├── website/                Astro website, manifests and release scripts
│   ├── build*/                 1.1 GB+ local derived data
│   └── dist/                   local IPA/DMG output
├── docs/                       v1.2 release and Screen Time notes + screenshots
├── tools/local-test-server.py  v1.2 wrapper test server
├── .github/workflows/          stable and pre-release AniOS pipelines
└── build*/ dist/               local release output
```

The tracked repository has 51 files. `AniOS/` is entirely untracked in this
working tree, including its 2.1 GB website dependency tree and local builds.
The total working directory is dominated by generated output, not source.

## 2. Problems found

### Repository shape

1. The root README describes the v1.2 wrapper, not AniOS. A new visitor cannot
   tell which application is current or where its website lives.
2. The official website is nested at `AniOS/website`, so its release scripts and
   workflow paths imply the website is an internal app artifact.
3. Documentation is split between root `docs/`, `AniOS/docs/` and
   `AniOS/website/docs/`, with cross-links and overlapping release/distribution
   material.
4. Legacy v1.2 iOS files sit at the repository root beside AniOS, while Android
   and tvOS are already in platform folders.
5. There is no root LICENSE, CONTRIBUTING, SECURITY, SUPPORT, CHANGELOG,
   CODE_OF_CONDUCT, issue template, PR template, `.gitattributes` or
   `.editorconfig`.
6. `.github/` exists only as workflows; there is no GitHub contribution surface.

### Generated and local files

7. `AniOS/build`, `build-mac`, `build-device` and `build-device-beta` occupy
   about 4.1 GB. `AniOS/website/node_modules` and `dist` are also local output.
   They must stay ignored, not become source.
8. macOS AppleDouble files (`._*`) are scattered through source and docs. The
   ignore rule covers them, but they remain as local junk.
9. `AniOS/docs/screenshots/` overlaps in purpose with website screenshots. A
   byte-level check in this environment found no identical files: the website
   PNGs are referenced by the source manifests and the JPGs by page layouts,
   while the app-doc images are historical captures. They are retained and
   linked from the archived legacy README rather than deleted.
10. `AniOS/Brand/` is the authoritative generated branding source, but its name
    does not communicate that and its generated platform folders sit beside the
    Xcode asset catalogue.

### Architecture and build

11. AniOS already has a clean layer split: `App`, `Core/{Models,Networking,
    Services,Settings,Storage,Support,Utilities}`, `Features`, `DesignSystem`,
    `Resources`. The Xcode project is generated from disk. Moving this inner
    tree would add risk without architectural benefit, so it is retained.
12. The project exposes one app target, one test target, and three build
    configurations: `Debug`, `Release`, `Release-Beta`. This is the correct model
    for simultaneous stable/beta installation.
13. The iOS simulator build must not force `ARCHS=arm64` on this Intel host; the
    device IPA script correctly targets device `arm64`.
14. The legacy iOS wrapper embeds uBlock Origin Lite (GPL-3.0-or-later). AniOS
    itself has no third-party runtime libraries.
15. The website has one authoritative release file and channel-aware helpers.
    Its manifests are generated and validated; no duplicate source of release
    metadata was found.
16. Website direct dependencies are Astro, `@astrojs/sitemap`,
    `@astrojs/check`, Ajv and TypeScript. The lockfile contains 455 package
    entries with MIT, ISC, Apache-2.0, BSD, CC0, BlueOak, Python-2.0 and LGPL
    transitive licenses. They are build dependencies, not AniOS runtime code.

### Licensing and assets

17. There is no root license. The only third-party license text present is
    `ThirdParty/uBlockOrigin/LICENSE.txt`.
18. Anime artwork, the Ani.pm name/player, provider assets and the legacy site
    icon are not owned by this project and cannot be relicensed as MIT.
19. Original AniOS icons, brand masters, UI code and website code can be MIT
    licensed. Screenshots containing third-party catalogue artwork require a
    separate rights note.
20. No custom fonts are bundled. The website uses system fonts. The app uses
    Apple system frameworks only.

## 3. Baseline verification (before cleanup)

| Check | Result |
| --- | --- |
| AniOS unit tests | **69 executed, 3 skipped (live network), 0 failures** on iPhone 17 Pro / iOS 26.3 |
| iOS device stable IPA | Built earlier in this work: 2.0 (2), arm64, `com.anipm.anios` |
| iOS device beta IPA | Built earlier in this work: 2.1 (3), arm64, `com.anipm.anios.beta` |
| macOS Release | **BUILD SUCCEEDED**; `lipo -archs` → `x86_64 arm64` |
| tvOS Simulator | **BUILD SUCCEEDED** (tvOS 26.2 SDK) |
| Android debug | **BUILD SUCCESSFUL** (JDK from Android Studio, Gradle 9.6.0) |
| Website | **PASS** — both manifests, 14 pages, 599 internal links |
| Stable/beta coexistence | Both installed and launched on one iPhone 17 Pro simulator, separate containers |
| Physical devices / sideloaders | Not available; not claimed |

## 4. Proposed structure

```text
Ani.pm/
├── LICENSE, README.md, CONTRIBUTING.md, CODE_OF_CONDUCT.md
├── SECURITY.md, SUPPORT.md, CHANGELOG.md
├── .gitattributes, .editorconfig, .gitignore
├── .github/{ISSUE_TEMPLATE,PULL_REQUEST_TEMPLATE.md,workflows}/
├── AniOS/                 current app; existing Swift layout retained
│   ├── AniOS/, AniOSTests/, AniOS.xcodeproj/
│   ├── Branding/          authoritative generated brand assets
│   ├── Tools/             keep lowercase `tools/` to avoid churn
│   └── dist/              ignored output
├── website/               moved out of AniOS; Astro app + scripts + tests
├── Android/AniAndroid/    preserved v1.2 Android app
├── tvOS/                  preserved v1.2 companion
├── legacy/ios-v1.2/       archived iOS wrapper/project/test server + uBlock notice
├── ThirdParty/uBlockOrigin/
├── docs/
│   ├── architecture/
│   ├── development/
│   ├── distribution/
│   ├── licensing/
│   ├── platform-support/
│   ├── releases/
│   ├── assets/screenshots/
│   ├── REPOSITORY-AUDIT.md
│   └── REPOSITORY-CLEANUP.md
└── scripts/validation/    repository documentation/link checks
```

Distribution manifests remain generated outputs under `website/public/`; moving
them away would break the permanent source URLs and create a second copy. The
documentation explains this rather than creating a duplicate `distribution/`
tree.

## 5. Files to relocate

- `AniOS/website/` → `website/` (all source, scripts, schemas, public assets).
- `AniOS/Brand/` → `AniOS/Branding/`.
- `AniOS/docs/ARCHITECTURE.md` → `docs/architecture/OVERVIEW.md`.
- `AniOS/docs/{AUTHENTICATION,SETTINGS,PERFORMANCE,PRODUCT-AUDIT,RESEARCH}.md`
  → `docs/architecture/`.
- `AniOS/docs/BRAND.md` → `docs/architecture/BRANDING.md`.
- `AniOS/docs/PLATFORM.md` → `docs/platform-support/PLATFORM-MATRIX.md`.
- `AniOS/website/docs/DEPLOYMENT.md` → `docs/development/DEPLOYMENT.md`.
- `AniOS/website/docs/RELEASE-AUTOMATION.md` → `docs/releases/RELEASE-PROCESS.md`.
- `AniOS/website/docs/SIDeloading.md` → `docs/distribution/SIDELOADING.md`.
- `AniOS/website/docs/RESEARCH.md` → `docs/architecture/WEBSITE-RESEARCH.md`.
- `ANI-WRAPPER-README.md`, `AniApp/`, `AniApp.xcodeproj/`,
  `tools/local-test-server.py` → `legacy/ios-v1.2/`.
- `docs/RELEASE-1.2.md` → `docs/releases/RELEASE-1.2.md`.
- `docs/SCREEN-TIME-ATTRIBUTION.md` → `docs/platform-support/`.
- `docs/screenshots/` → `docs/assets/screenshots/`.

## 6. Files to delete

Only generated/local junk, never published artifacts:

- AppleDouble `._*` metadata;
- no screenshots were deleted: the historical captures are now linked from the
  archived legacy README, and the website captures remain authoritative for the
  manifests and page layouts;
- no release tags, IPAs, DMGs, manifests or source assets are deleted.

## 7. Files to preserve

- Both IPAs, the DMG, `apps.json`, `apps-sidestore.json`, `releases.json` and all
  release notes.
- Both GitHub release workflows and their channel-preservation assertions.
- All Swift source and tests, asset catalogues, brand masters, screenshots,
  Android v1.2 project, tvOS v1.2 project, legacy iOS wrapper, uBlock source and
  notices.
- The permanent source URLs.

## 8. Dependency and license findings

- AniOS: Apple frameworks only; no SPM/CocoaPods/Carthage dependencies.
- Android v1.2: Android Gradle Plugin 9.5.3, Gradle wrapper 9.6.0, Android
  framework only; no third-party runtime library.
- tvOS v1.2: Apple frameworks only.
- Website: direct build dependencies are MIT except TypeScript
  (Apache-2.0); transitive LGPL/Apache/BSD packages come from the Astro
  toolchain and remain under their own licenses.
- uBlock Origin Lite: GPL-3.0-or-later, with complete corresponding source
  archives and license in `ThirdParty/uBlockOrigin/`.
- Catalogue artwork and Ani.pm marks: not licensed by this project.

## 9. Migration risks

1. Moving the website changes workflow working directories, package cache paths,
   artifact paths, generator defaults and documentation links. All must be
   updated together and verified with a clean build.
2. Moving the legacy Xcode project changes its directory depth. Its file
   references are relative to the project, so project and sources must move
   together; build its scheme afterward.
3. Renaming `Brand` requires updating `make_dmg.sh`, both brand generators and
   documentation. Missing one path breaks DMG generation.
4. Moving docs can create broken relative links. A repository-wide Markdown link
   checker is added and run.
5. The generated AniOS Xcode project must not be hand-edited. The generator uses
   `AniOS/AniOS` and `AniOS/AniOSTests`; those paths remain unchanged.
6. Local build directories are large and may make filesystem moves appear slow.
   They stay ignored and are never part of the proposed source tree.
