# AniOS documentation

This is the documentation index. Start with the area you need; every guide below
is maintained in this repository, not on an external wiki.

## Start here

- [Repository README](../README.md) — what AniOS is, install summary, build
  commands and repository map.
- [Architecture overview](architecture/OVERVIEW.md) — layers, data flow, player
  stack and platform shell.
- [Getting started](development/GETTING-STARTED.md) — clone, open, run and test.
- [Sideloading](distribution/SIDELOADING.md) — AltStore, SideStore,
  LiveContainer, manifests and what remains unverified.
- [Licensing audit](licensing/LICENSE-AUDIT.md) — what is MIT, what is not, and
  which notices must travel with the code.

## Architecture

| Document | Contents |
| --- | --- |
| [Overview](architecture/OVERVIEW.md) | Layering, state, networking, playback, testing, website pipeline |
| [Authentication](architecture/AUTHENTICATION.md) | Why there is no account, and the local-library model |
| [Settings](architecture/SETTINGS.md) | Typed settings, one versioned store, migrations, validation, actions |
| [Performance](architecture/PERFORMANCE.md) | Baseline problems, changes and measurements |
| [Product audit](architecture/PRODUCT-AUDIT.md) | The 2.0 redesign rationale and decisions |
| [API and player research](architecture/RESEARCH.md) | Ani.pm domains, Partner API, embed protocol, confirmed vs unverified behavior |
| [Website research](architecture/WEBSITE-RESEARCH.md) | AltSource/SideStore formats, URL schemes, hosting trade-offs |
| [Branding](architecture/BRANDING.md) | The mark, palette, typography, generated icon pipeline |

## Development

| Document | Contents |
| --- | --- |
| [Getting started](development/GETTING-STARTED.md) | Prerequisites and first run |
| [Building](development/BUILDING.md) | iOS, macOS Universal 2, IPA, DMG, Android, tvOS and website commands |
| [Testing](development/TESTING.md) | Unit tests, opt-in live tests, what is not covered |
| [Code style](development/CODE-STYLE.md) | Swift, TypeScript, Kotlin, shell and documentation conventions |
| [Debugging](development/DEBUGGING.md) | Build logs, simulator, player and website diagnostics |
| [Deployment](development/DEPLOYMENT.md) | GitHub Pages status, origins and alternatives |
| [GitHub statistics](../website/docs/GITHUB-STATS.md) | `/stats/` data sources, metric definitions, cache, refresh, downloads and rate limits |

## Distribution

| Document | Contents |
| --- | --- |
| [Distribution overview](distribution/OVERVIEW.md) | Channels, manifests, signing and update behavior |
| [Sideloading detail](distribution/SIDELOADING.md) | Tested behavior, URL schemes and tool-specific limits |

The permanent manifests are generated in
`website/public/apps.json` (AltStore/LiveContainer) and
`website/public/apps-sidestore.json` (SideStore). They are deliberately not
copied into a second `distribution/` directory; see
[`distribution/README.md`](../distribution/README.md).

## Licensing

| Document | Contents |
| --- | --- |
| [License audit](licensing/LICENSE-AUDIT.md) | Every material category, rights status, attribution and unresolved item |
| [Dependencies](licensing/DEPENDENCIES.md) | Direct and transitive dependencies, versions, licenses and runtime role |

The root [LICENSE](../LICENSE) is the MIT text for original project code.

## Platform support

| Document | Contents |
| --- | --- |
| [Platform matrix](platform-support/PLATFORM-MATRIX.md) | Current AniOS platforms, legacy v1.2 projects and future work |
| [Screen Time attribution](platform-support/SCREEN-TIME-ATTRIBUTION.md) | Archived research for the legacy embedded-browser behavior |

AniOS 2.x is iOS/iPadOS 17+ and macOS 14+. The Android, tvOS and legacy iOS
projects are preserved v1.2 applications and are not current AniOS targets.

## Releases

| Document | Contents |
| --- | --- |
| [Release process](releases/RELEASE-PROCESS.md) | Stable and pre-release pipelines, invariants, generation and validation |
| [Release checklist](releases/CHECKLIST.md) | What to verify before and after publishing |
| [1.2 verification](releases/RELEASE-1.2.md) | Historical build and checksum record for the legacy apps |

## Repository reports

| Document | Contents |
| --- | --- |
| [Repository audit](REPOSITORY-AUDIT.md) | Pre-cleanup structure, problems, migration risks and baseline results |
| [Repository cleanup](REPOSITORY-CLEANUP.md) | Final moves, removals, licensing outcome, verification and remaining work |

## Assets and archived research

- Legacy screenshots: `docs/assets/screenshots/`
- Current website screenshots: `website/public/screenshots/`
- Brand masters and generated platform art: `AniOS/Branding/`
- Older research that remains relevant is kept in `docs/architecture/`; nothing
  was silently deleted.

## Validation

From the repository root:

```bash
python3 scripts/validation/check-docs.py
```

This checks local Markdown links and reports stale paths that survived the
repository move. It does not fetch external URLs.
