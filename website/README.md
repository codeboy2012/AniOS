# AniOS website

The official website for AniOS, the native SwiftUI client for Ani.pm. Static
Astro output, no UI framework, and a small amount of client JavaScript for the
theme, copy buttons and the optional GitHub statistics island.

The site is **not deployed**. The repository is private and GitHub Pages is not
enabled, so the canonical origin is a build input (`SITE_ORIGIN`) rather than a
live URL. See [DEPLOYMENT](../docs/development/DEPLOYMENT.md).

One permanent source lists two independently installable apps:

| App | Channel | Bundle identifier | Pipeline |
| --- | --- | --- | --- |
| AniOS | Stable, recommended | `com.anipm.anios` | `anios-website.yml` |
| AniOS Pre-Release | Beta/dev, unstable | `com.anipm.anios.beta` | `anios-prerelease.yml` |

Stable and beta have separate version histories. Each pipeline replaces only its
own source entry and carries the other channel’s IPA into the deployment.

## Quick start

```bash
cd website
npm install
npm run dev          # http://127.0.0.1:4321
npm run build        # static output in dist/
npm run preview
```

Node 20+ is required (the release workflow uses 22). The source generator needs
macOS `unzip` and `plutil`, because it reads the binary `Info.plist` from the IPA.

## Release data and manifests

There is one authoritative release file: `src/data/releases.json`, with
channel-tagged entries. `src/data/releases.ts` exposes the latest stable and
pre-release builds plus their separate histories; nothing hardcodes a version.
Two manifests are generated from it and from real IPAs, each with both apps:

| File | Consumer | Shape |
| --- | --- | --- |
| `public/apps.json` | AltStore, LiveContainer | Full AltSource, with `identifier`, screenshots and legacy fields |
| `public/apps-sidestore.json` | SideStore | Strict subset accepted by SideStore's published schema |

Generate each channel from a locally built IPA:

```bash
# Build unsigned device IPAs first (iOS 17 target, arm64).
../AniOS/tools/make_ipa.sh stable
../AniOS/tools/make_ipa.sh beta

# Update the stable entry; beta metadata/history is kept.
CHANNEL=stable IPA_PATH=../AniOS/dist/AniOS-2.0-unsigned.ipa \
  DMG_PATH=../AniOS/dist/Ani.dmg node scripts/generate-source.mjs

# Update the beta entry; stable metadata/history/files are kept.
CHANNEL=beta IPA_PATH=../AniOS/dist/AniOS-2.1-beta-unsigned.ipa \
  node scripts/generate-source.mjs

node scripts/validate-source.mjs
```

The generator reads `CFBundleIdentifier`, `CFBundleShortVersionString`,
`CFBundleVersion` and `MinimumOSVersion` from the IPA itself, then enforces the
channel’s expected bundle (`com.anipm.anios` or `com.anipm.anios.beta`). It
stages and validates both manifests before replacing the published files; a
failure leaves the previous files intact. `VERSION`/`BUILD` assert the expected
values; `SITE_ORIGIN` changes every absolute URL; `ARTIFACTS_DIR` supplies the
other channel’s IPA/DMG to a CI deployment.

Useful environment variables:

| Variable | Purpose |
| --- | --- |
| `SITE_ORIGIN` | Canonical origin, no trailing slash; may include a base path such as `/Ani.pm`. Also read by Astro at build time. |
| `CHANNEL` | `stable` or `beta`; selects the expected bundle and filename suffix. |
| `IPA_PATH` | Input IPA (default stable `../AniOS/dist/AniOS-2.0-unsigned.ipa` or beta `../AniOS/dist/AniOS-2.1-beta-unsigned.ipa`). |
| `DMG_PATH` | Optional macOS image for stable; its hash and size are recorded. |
| `ARTIFACTS_DIR` | Directory holding the other channel’s IPA/DMG for a full deployment. |
| `VERSION` | Assert the IPA's marketing version, e.g. from a release tag. |
| `BUILD` | Assert the build number. |
| `RELEASE_DATE` | `YYYY-MM-DD`; defaults to the existing entry or today. |
| `RELEASE_NOTES_FILE` | Plain-text/Markdown notes, converted to one bullet per line. |

`npm run verify` validates both entries and both current IPAs, runs the
statistics tests, builds the site and checks internal links. The site has 15
pages, including `/download/` with two channel cards, `/stats/` with the cached
GitHub dashboard and `/docs/channels/` with the channel guide.

## Structure

```
website/
├── astro.config.mjs        Static output, sitemap, SITE_ORIGIN
├── public/
│   ├── apps.json           Generated — do not edit by hand
│   ├── apps-sidestore.json Generated — do not edit by hand
│   ├── stats.json          Cached GitHub snapshot, refreshed by Actions
│   ├── downloads/          Versioned IPA and DMG (ignored by Git)
│   ├── screenshots/        Real simulator captures
│   ├── icon-1024.png       App icon from the Xcode asset catalogue
│   └── og.png              Social card, drawn by scripts/make-og.swift
├── scripts/
│   ├── generate-source.mjs Atomic manifest + release-data generator
│   ├── validate-source.mjs Schema, bundle, URL and checksum validation
│   ├── check-links.mjs     Internal link and asset check over dist/
│   ├── update-github-stats.mjs  Authenticated GitHub stats refresh
│   ├── fetch-published-downloads.mjs  Restores IPAs/DMG for stats-only deploys
│   ├── make-og.swift       Regenerates the Open Graph image
│   ├── lib/github-stats.mjs  Stats normalization and validation
│   ├── lib/validate.mjs    Shared validation rules
│   └── schema/             AltStore subset + vendored SideStore schema
├── src/
│   ├── components/         Nav, footer, install tabs, device frame, docs shell
│   ├── data/               Site constants, platform statuses, releases.json
│   ├── layouts/Base.astro  Metadata, theme bootstrap, copy/theme scripts
│   ├── pages/              All routes
│   └── styles/global.css   Design tokens, light/dark, prose and components
└── docs/                   Research, deployment, sideloading, automation
```

## Pages

`/`, `/download/`, `/features/`, `/platforms/`, `/releases/`, `/stats/`,
`/changelog/`, `/docs/`, `/docs/installation/`, `/docs/channels/`,
`/docs/sideloading/`, `/docs/faq/`, `/privacy/`, `/about/` and a static
`404.html`.

## Signing

Every IPA here is unsigned. AltStore, SideStore and LiveContainer sign with the
user's Apple ID; the site never claims otherwise and has no App Store or
TestFlight link. See [SIDELOADING](../docs/distribution/SIDELOADING.md).

## More documentation

- [GITHUB-STATS](docs/GITHUB-STATS.md) — GitHub sources, metric definitions, cache, download interpretation and rate limits.
- [WEBSITE-RESEARCH](../docs/architecture/WEBSITE-RESEARCH.md) — verified source formats, URL schemes and decisions.
- [DEPLOYMENT](../docs/development/DEPLOYMENT.md) — hosting options and current status.
- [SIDELOADING](../docs/distribution/SIDELOADING.md) — what each tool actually supports.
- [RELEASE-PROCESS](../docs/releases/RELEASE-PROCESS.md) — both channel pipelines and failure behaviour.
