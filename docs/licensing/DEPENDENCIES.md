# Dependencies

Verified against `website/package-lock.json` and the installed tree on
2026-11-26. A dependency is "runtime" only if it is linked into a distributed
app; build tools are not runtime dependencies.

## Runtime summary

| Platform | Runtime dependencies | Notes |
| --- | --- | --- |
| AniOS 2.x (iOS/iPadOS/macOS) | Apple frameworks only | SwiftUI, Foundation, WebKit, UIKit, AVFoundation; no SPM/CocoaPods/Carthage packages |
| tvOS v1.2 | Apple frameworks only | SwiftUI/UIKit-style system frameworks |
| Legacy iOS wrapper v1.2 | Apple frameworks + uBlock Origin Lite | uBlock is GPL-3.0-or-later; see below |
| Android v1.2 | Android framework only | No third-party runtime library declared; WebView wrapper |
| Website | None at runtime in the browser | Static Astro output, system fonts, no UI framework or analytics |

## Website direct dependencies

All five are declared in `website/package.json` and present in the lockfile. None
is unused.

| Package | Installed | License | Role | Runtime? |
| --- | --- | --- | --- | --- |
| `astro` | 5.18.2 | MIT | Static site build and routing | Build only |
| `@astrojs/sitemap` | 3.7.6 | MIT | Generates `sitemap-index.xml` | Build only |
| `@astrojs/check` | 0.9.12 | MIT | Astro/TypeScript diagnostics (`npm run check`) | Development only |
| `ajv` | 8.20.0 | MIT | JSON Schema validation for both manifests | Build/validation only |
| `typescript` | 5.9.3 | Apache-2.0 | Type checking and Astro language support | Development only |

`npm ls --depth=0` reports a clean tree with no extraneous top-level packages.

## Website transitive inventory

`package-lock.json` contains **455** package entries. License counts from the
lockfile:

| License expression | Count |
| --- | --- |
| MIT | 387 |
| ISC | 18 |
| Apache-2.0 | 15 |
| LGPL-3.0-or-later | 10 |
| BSD-2-Clause | 9 |
| BSD-3-Clause | 4 |
| Apache-2.0 AND LGPL-3.0-or-later | 3 |
| CC0-1.0 | 2 |
| BlueOak-1.0.0 | 2 |
| Apache-2.0 AND LGPL-3.0-or-later AND MIT | 1 |
| Python-2.0 | 1 |
| 0BSD | 1 |
| MIT OR CC0-1.0 | 1 |
| No license field | 1 |

### Non-MIT packages worth naming

- **Sharp / libvips** (`sharp` Apache-2.0, `@img/sharp-*` Apache-2.0,
  `@img/sharp-libvips-*` LGPL-3.0-or-later) — native image processing used by
  Astro's image pipeline. These are platform build binaries, not browser code,
  and are not copied into `website/dist`. The LGPL binaries remain under
  LGPL-3.0-or-later; do not redistribute a modified libvips without complying
  with that license.
- **TypeScript, `aria-query`, `axobject-query`, `detect-libc`, `argparse`** —
  Apache-2.0/Python-2.0 build and accessibility tooling; not shipped as a
  library by the static site.
- **`zod-to-ts` 1.2.0** under `astro/node_modules` — no license field in the
  installed package metadata. It is a build-time dependency. Do not vendor or
  redistribute it until the upstream license is confirmed. This is recorded as
  an unresolved item in [LICENSE-AUDIT.md](LICENSE-AUDIT.md).

The remaining packages are MIT, ISC, BSD, CC0, BlueOak or 0BSD. Their license
texts are in the installed `node_modules` tree and upstream packages; they are
not committed. A production `npm ci` recreates them from the lockfile.

## Build tools

| Tool | Used by | License / terms |
| --- | --- | --- |
| Xcode, iOS/macOS/tvOS SDKs | Apple projects | Apple developer terms; proprietary |
| Python 3 standard library | Xcode project generator and validation scripts | PSF License |
| Node.js | Website build | MIT |
| npm | Dependency install and scripts | Artistic-2.0 |
| Gradle 9.6.0 | Android build | Apache-2.0 |
| Android Gradle Plugin 9.5.3 | Android build | Apache-2.0 |
| JDK (Android Studio JBR or JDK 17+) | Android build | GPLv2 with Classpath Exception |
| GitHub Actions runners/actions | CI | GitHub terms; actions have their own licenses |

## Legacy third-party component

| Component | Version | License | Runtime role | Source / notice |
| --- | --- | --- | --- | --- |
| uBlock Origin Lite (Safari build) | commit `b8a305eec6fbfa2269b1321c58783191b24de7f0` | GPL-3.0-or-later | Content blocker embedded in legacy iOS wrapper | `ThirdParty/uBlockOrigin/` contains license, source and filter inputs |

The extension is unmodified. Any legacy IPA redistribution must satisfy
GPL-3.0-or-later, including corresponding source and notices. Filter lists may
have separate terms.

## Schemas

| File | Origin | License status |
| --- | --- | --- |
| `website/scripts/schema/altstore-source.schema.json` | Original project subset of the AltSource shape | MIT |
| `website/scripts/schema/sidestore-source.schema.json` | SideStore `sidestore-source-types` / docs | No license header; confirm upstream before separate redistribution |

## Dependency policy

- Keep AniOS free of third-party runtime dependencies unless a capability cannot
  be implemented with Apple frameworks and the license is compatible with MIT
  distribution.
- A new dependency must be recorded here with purpose, version, license and
  runtime/build role, and added to [LICENSE-AUDIT.md](LICENSE-AUDIT.md) if it
  introduces new terms.
- Prefer the existing Astro toolchain for the website; do not add a UI framework
  for a small interaction.
- Do not commit `node_modules`, build binaries or license files copied from
  dependencies without their required notices.
- Re-run the lockfile audit after `npm update` and update the counts above.
