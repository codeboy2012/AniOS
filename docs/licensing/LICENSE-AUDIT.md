# License audit

This audit separates original project code from provider material, third-party
software and assets. It is a factual inventory, not legal advice. If a rights
holder's terms conflict with this document, the rights holder's terms control.

## 1. Copyright holder and scope

The root [MIT License](../../LICENSE) names **codeboy2012**, the repository
owner identity, and the year **2026**. That is the only copyright identity
established by the repository. It is a GitHub handle, not a verified legal name;
the owner should replace it with a legal name or entity if one is required for
enforcement or corporate contribution.

The MIT grant applies only to material the owner has authority to license:

- original AniOS Swift source and tests;
- the project generator and original build/release scripts;
- original website source, styles, layouts and data helpers;
- original branding geometry, generated icons, DMG art and documentation;
- original Android and tvOS v1.2 code, except third-party components.

It does **not** apply to Ani.pm, anime artwork, provider player code, third-party
libraries, provider icons, uBlock Origin, or the SideStore schema.

## 2. Material inventory

Legend: **Yes** = redistribution is permitted under the stated license;
**No** = not licensed by this project; **Review** = permission or a more precise
basis is needed before downstream reuse.

| Name / location | Origin | Version | License | Redistribute? | Attribution / notices | Modify? |
| --- | --- | --- | --- | --- | --- | --- |
| `AniOS/AniOS/**/*.swift`, `AniOS/AniOSTests/` | Original project | 2.0/2.1 | MIT | Yes | Keep MIT notice | Yes |
| `AniOS/tools/*.py`, `*.sh`, `*.swift` | Original project | — | MIT | Yes | Keep MIT notice | Yes |
| `AniOS/Branding/master/`, generated platform icons, DMG background | Original prismatic-sparkle geometry | 2.0 | MIT | Yes | Keep MIT notice; do not imply Ani.pm endorsement | Yes |
| `website/src/`, `website/scripts/`, `website/astro.config.mjs`, `package.json` | Original project | 2.0.0 | MIT | Yes | Keep MIT notice | Yes |
| `docs/`, root policy documents | Original project | — | MIT | Yes | Keep MIT notice | Yes |
| `Android/AniAndroid/` original Kotlin/XML | Original project | 1.2 | MIT | Yes | Keep MIT notice | Yes |
| `tvOS/` original Swift/asset code | Original project | 1.2 | MIT | Yes | Keep MIT notice | Yes |
| `legacy/ios-v1.2/AniApp/` original Swift | Original project | 1.2 | MIT | Yes | Keep MIT notice | Yes |
| `website/public/screenshots/*.png`, `*.jpg` | Captured by project from its own UI | 2.0 | Project capture; **not MIT as a whole** | Review | Underlying catalogue artwork and characters belong to their rights holders; screenshots are illustrative, not a license to reuse artwork | Only with rights |
| `docs/assets/screenshots/` | Captured by project from v1.1/v1.2 UI | 1.1/1.2 | Project capture; **not MIT as a whole** | Review | Same artwork caveat; retained as historical documentation | Only with rights |
| Ani.pm name, wordmark, domain names, app/site icon, catalogue data, artwork, episode metadata | Ani.pm / respective rights holders | — | Not granted by this repository | No | Used for identification and interoperability only | No |
| Ani.pm player/embed, API responses, ads/overlays | Ani.pm and its providers | — | Provider terms; not open source | No | Not redistributed as source; loaded at runtime | No |
| `legacy/ios-v1.2/AniApp/DomainIcons/*.ico` | Ani.pm domain favicons | v1.2 | Not granted | No (except as part of the preserved legacy app) | Provider marks; do not reuse separately | No |
| `legacy/ios-v1.2/AniApp/Assets.xcassets/AniSiteIcon.imageset/` | Ani.pm site icon | v1.2 | Not granted | Same caveat | Provider mark | No |
| `ThirdParty/uBlockOrigin/uBOLite.zip` and source archives | gorhill/uBlock and contributors | commit `b8a305eec6fbfa2269b1321c58783191b24de7f0` | GPL-3.0-or-later | Yes, under GPL | `LICENSE.txt`; complete corresponding source; filter-list notices may add terms | Yes, under GPL |
| `ThirdParty/uBlockOrigin/filter-list-inputs.tar.gz` | Filter-list authors | — | Per-list terms | Yes, subject to each list | Check each list's notices | Per list |
| `website/scripts/schema/altstore-source.schema.json` | Original project subset | — | MIT | Yes | Keep MIT notice | Yes |
| `website/scripts/schema/sidestore-source.schema.json` | SideStore project (generated from `sidestore-source-types`) | — | **Not stated in the file** — review upstream | Review | Preserve upstream source URL and any upstream license when confirmed | Review |
| `website/public/apps*.json`, release data | Generated from project data and real builds | 2.0/2.1 | Project-generated data; app metadata includes provider names | Yes for project metadata | Do not relicense provider marks/artwork referenced by URL | Yes |
| `website/public/icon-1024.png`, `icon-beta-1024.png`, `favicon.svg`, `og.png`, `apple-touch-icon.png` | Original project / generated from brand master | 2.0 | MIT | Yes | Keep MIT notice | Yes |
| Inline SVG icons in `website/src/components/` | Original project | — | MIT | Yes | Keep MIT notice | Yes |
| Fonts | None bundled; system fonts / CSS stacks | — | OS/browser fonts | N/A | No web-font redistribution | N/A |
| Anime titles, posters, banners, episode thumbnails shown in the app | Ani.pm catalogue and rights holders | — | Not granted | No | Loaded at runtime from provider | No |

## 3. Dependencies and licenses

The direct and transitive inventories, versions, roles and lockfile counts are
in [DEPENDENCIES.md](DEPENDENCIES.md). Summary:

- AniOS, tvOS and the legacy iOS wrapper use Apple frameworks only. No SPM,
  CocoaPods or Carthage dependency is linked.
- The Android v1.2 app uses the Android framework and Gradle/AGP build tooling;
  no third-party runtime library is declared.
- The website's five direct packages are MIT except TypeScript
  (Apache-2.0). They are build/validation dependencies; the static output has no
  UI framework or third-party client runtime.
- The lockfile contains 455 package entries. The non-MIT families are Apache-2.0,
  ISC, BSD, CC0, BlueOak, 0BSD, Python-2.0 and LGPL-3.0-or-later. The LGPL
  entries are Sharp/libvips native binaries used only during the build. They are
  not installed by the website and are not shipped in `website/dist`.
- One lockfile package, `astro/node_modules/zod-to-ts` 1.2.0, declares no license
  in its installed metadata. It is a build-time Astro dependency; it is not
  distributed by the site. Confirm its upstream license before vendoring or
  redistributing that package.

## 4. uBlock Origin Lite (legacy iOS wrapper only)

The v1.2 iOS wrapper embeds the unmodified Safari build of uBlock Origin Lite.
The AniOS 2.x app does **not** include it.

- License: GNU General Public License v3.0 or later.
- Copyright: Raymond Hill and contributors.
- Bundled license: `ThirdParty/uBlockOrigin/LICENSE.txt`.
- Corresponding source: `uBlockOrigin-source.tar.gz`, plus the CodeMirror and
  serializer submodule archives at the same commit.
- Filter inputs: `filter-list-inputs.tar.gz`; the lists may carry their own
  notices and terms.
- Any redistribution of the legacy IPA must comply with GPL-3.0-or-later,
  including source availability and notices. The MIT license for original
  wrapper code does not replace the GPL for the extension.

Do not describe a legacy IPA as "MIT licensed" as a whole.

## 5. SideStore schema

`sidestore-source.schema.json` identifies the SideStore documentation and
`SideStore/sidestore-source-types` as its origin but contains no license header.
It is used only to validate the generated manifest. Before redistributing the
schema separately, confirm the upstream repository's license and preserve its
notice. The generated manifest is project data, not a copy of the schema.

## 6. Trademarks and provider relationship

- "Ani.pm", "Ani" and associated marks belong to their owner.
- "AltStore", "SideStore" and "LiveContainer" belong to their respective
  projects. They are used descriptively to explain compatibility.
- "Apple", "iPhone", "iPad", "Mac", "Apple TV" and "watchOS" are Apple
  trademarks. The project is not affiliated with or endorsed by Apple.
- AniOS is an independent client. It does not claim ownership of the catalogue,
  artwork, player or provider service.
- The MIT license grants no trademark rights and no rights to provider content.

## 7. Release artifacts

- Every IPA is unsigned and contains original app code plus Apple frameworks.
  The sideloader signs it with the user's Apple ID.
- The legacy IPA embeds GPL uBlock Origin Lite; its notices must accompany
  redistribution.
- The DMG is ad-hoc signed, not notarised, and contains the original macOS app.
- A build does not relicense provider content displayed at runtime.
- There is no App Store or TestFlight artifact.

## 8. Unresolved items and recommended actions

1. **Screenshots:** confirm that promotional use of catalogue artwork is
   acceptable, or replace screenshots with artwork-free UI captures before
   claiming downstream reuse rights. The MIT grant does not cover the artwork.
2. **SideStore schema:** record the upstream license and add its notice, or
   regenerate the schema from a clearly licensed source.
3. **`zod-to-ts`:** confirm the upstream license for the build-time package.
4. **Copyright holder:** replace the GitHub handle with a legal name if required.
5. **Legacy notices:** include `ThirdParty/uBlockOrigin/LICENSE.txt` and a source
   offer with any legacy IPA redistribution.
6. **Website notices:** if a future change ships third-party client JavaScript,
   add a third-party notices page before publishing. Current direct packages are
   build-time only.

## 9. What a downstream user may do

Under MIT, a downstream user may use, copy, modify, merge, publish, distribute,
sublicense and sell original project code, provided the copyright and permission
notice are included. That permission does not extend to Ani.pm content, anime
artwork, provider marks, uBlock Origin, or any asset marked **Review** or **No**
above.
