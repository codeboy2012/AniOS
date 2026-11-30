# Distribution artifacts

This directory is an index, not a second copy of release data. Duplicating
manifests here would create two sources of truth and could publish stale
download URLs.

## Authoritative locations

| Artifact | Authoritative path |
| --- | --- |
| Stable and pre-release release history | `website/src/data/releases.json` |
| AltStore / LiveContainer manifest | `website/public/apps.json` |
| SideStore manifest | `website/public/apps-sidestore.json` |
| Download files | `website/public/downloads/` (generated, ignored by Git) |
| Stable IPA | `AniOS/dist/AniOS-<version>-unsigned.ipa` |
| Beta IPA | `AniOS/dist/AniOS-<version>-beta-unsigned.ipa` |
| macOS image | `AniOS/dist/Ani.dmg` |

## Rules

- Never hand-edit the generated manifests or download files.
- Generate from a real IPA with `website/scripts/generate-source.mjs`; validation
  is atomic and preserves the previous files on failure.
- A Pages deployment must contain both channels' IPAs, plus the stable DMG.
- See [distribution overview](../docs/distribution/OVERVIEW.md) for channels and
  [release process](../docs/releases/RELEASE-PROCESS.md) for workflow behavior.

The `stable/`, `prerelease/` and `sources/` subdirectories suggested in the
original target layout were deliberately not created: the generated website
directories already serve those roles without duplication.
