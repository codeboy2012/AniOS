# Release automation

Two release workflows maintain one source with two independent applications;
a third refreshes the cached GitHub statistics and redeploys the site:

| Workflow | Channel | Trigger | Build |
| --- | --- | --- | --- |
| `.github/workflows/anios-website.yml` | Stable | Published non-prerelease release, or dispatch | Downloads the release IPA |
| `.github/workflows/anios-prerelease.yml` | Pre-Release | Published prerelease, or dispatch | Builds `Release-Beta` with `make_ipa.sh beta` |
| `.github/workflows/anios-stats.yml` | Statistics | Schedule every 30 minutes, or dispatch | Refreshes the cached GitHub JSON and redeploys |

Neither has been executed on GitHub. The repository is public but Pages is
disabled. The generators, validators, builds, device IPAs and simulator
coexistence were run locally; see “Local test performed” below.

## Shared invariants

The stable entry is always `com.anipm.anios` and only ever points at a stable
release. The pre-release entry is always `com.anipm.anios.beta` and only ever
points at a prerelease build. Each pipeline:

1. checks out its release tag;
2. resolves and validates the tag;
3. obtains its own IPA (and DMG for stable);
4. downloads the **other** channel’s current IPA from GitHub Releases, plus the
   stable DMG when publishing beta;
5. runs `generate-source.mjs` with an explicit `CHANNEL`;
6. re-validates both manifests, both bundles, both IPAs and the DMG;
7. asserts that the other channel’s version, build, SHA-256 and bundle did not
   change;
8. refreshes `website/public/stats.json` with the short-lived `GITHUB_TOKEN`
   (`--cached-ok` keeps the old snapshot on failure);
9. builds the static site and checks internal links;
10. uploads one Pages artifact containing both IPA files (and the DMG), then
    deploys only on a release or when `deploy` is requested.

A Pages deployment replaces the previous file set. That is why the stable
pipeline must download the beta IPA and the beta pipeline must download the
stable IPA/DMG; publishing only the current channel would leave the other
channel’s download URL dead.

## Stable pipeline

- **Trigger:** `release: types: [published]` with `prerelease == false`, or
  `workflow_dispatch` with `tag`.
- **Tag:** `vX.Y` or `vX.Y.Z`.
- **Assets:** exactly one `.ipa`; a `.dmg` is optional.
- **Beta preservation:** finds the newest non-draft prerelease with
  `gh release list`, requires exactly one `.ipa`, and passes its directory as
  `ARTIFACTS_DIR`.
- **Generation:** `CHANNEL=stable`, `VERSION=<tag>`, stable IPA/DMG paths.
- **Isolation assertion:** the stable entry must equal the release version, and
  the beta entry, bundle and release summary must be unchanged. If the checked-in
  data has a beta entry but no prerelease IPA was downloaded, the job fails.
- **Deploy:** only after generation, validation, the isolation assertion, the
  Astro build and the link check pass.

## Pre-release pipeline

- **Trigger:** `release: types: [published]` with `prerelease == true`, or
  `workflow_dispatch` with `tag` and optional `build`.
- **Tag:** `vX.Y-beta.N`, `vX.Y-rc.N` or another prerelease suffix. The numeric
  `CFBundleShortVersionString` is the leading `X.Y[.Z]`; Apple does not allow a
  suffix in that field.
- **Build:** `VERSION=<numeric> [BUILD=<n>] AniOS/tools/make_ipa.sh beta`, which
  uses the `Release-Beta` configuration, `com.anipm.anios.beta`, the beta icon
  and display name `AniOS Beta`, and refuses to package a mismatched bundle.
- **Stable preservation:** finds the newest non-prerelease release, requires its
  IPA and downloads its DMG, then passes that directory as `ARTIFACTS_DIR`.
- **Generation:** `CHANNEL=beta`; stable release data is merged unchanged.
- **Isolation assertion:** stable version, build, SHA-256 and bundle must exactly
  match their pre-update values; both stable files must exist in the deployment.
- **Deploy:** only after build, generation, validation, assertion, site build and
  link check pass.

A failed compile, missing asset, mismatched bundle, wrong version, stale hash,
failed schema check or broken link stops the job before the Pages artifact is
uploaded. The previous deployment keeps serving.

## Generation and validation

`generate-source.mjs` with `CHANNEL` set:

- reads `CFBundleIdentifier`, `CFBundleShortVersionString`, `CFBundleVersion`
  and `MinimumOSVersion` from the IPA’s `Info.plist`;
- requires exactly one `Payload/*.app`;
- enforces the channel bundle and optional `VERSION`/`BUILD` assertions;
- computes SHA-256 and byte size, and copies the IPA as
  `AniOS-<version>-unsigned.ipa` (stable) or
  `AniOS-<version>-beta-unsigned.ipa` (beta);
- replaces only the matching channel/version in `releases.json`; every other
  release, including the other channel, is retained;
- rebuilds both manifests with both app entries and channel-isolated version
  histories;
- copies the other channel’s IPA/DMG from `ARTIFACTS_DIR` when present;
- validates before atomically renaming the three JSON files into place.

`validate-source.mjs` (and the shared `lib/validate.mjs`) checks:

- both AltStore and SideStore schemas;
- exactly the two expected bundle identifiers, no duplicates or unexpected apps;
- latest AltStore version/build and SideStore version per channel;
- HTTPS URLs under `SITE_ORIGIN/downloads/` and the correct IPA filename;
- newest-first histories with no repeated `version+build` in AltStore and no
  repeated version in SideStore (its schema has no build field);
- stable history contains only stable releases and beta history only beta;
- dates, sizes, icons, screenshots and source metadata;
- the latest IPA and DMG exist, and their SHA-256 and byte size match;
- channel summaries agree with the newest release.

## Stable and beta cannot cross

- Separate bundle identifiers and separate source app entries.
- Separate Xcode configurations and separate output filenames.
- Separate workflows, triggers and history filtering.
- The generator rejects an IPA whose bundle does not match `CHANNEL`.
- Each workflow asserts the other channel’s data is unchanged.
- A beta build is never written into `channels.stable` or into the stable app’s
  `versions` array. A stable release is never written into the beta entry.

## Local test performed

On 26 November 2026, with real unsigned builds:

```bash
AniOS/tools/make_ipa.sh stable
AniOS/tools/make_ipa.sh beta

cd website
CHANNEL=stable IPA_PATH=../dist/AniOS-2.0-unsigned.ipa \
  DMG_PATH=../dist/Ani.dmg node scripts/generate-source.mjs
CHANNEL=beta IPA_PATH=../dist/AniOS-2.1-beta-unsigned.ipa \
  node scripts/generate-source.mjs
node scripts/validate-source.mjs
npm run build
node scripts/check-links.mjs
```

Results:

- Stable: `AniOS-2.0-unsigned.ipa`, 3,050,481 bytes, SHA-256
  `3cda5097…528d`, `com.anipm.anios`, 2.0 (2), iOS 17.0.
- Beta: `AniOS-2.1-beta-unsigned.ipa`, 2,639,403 bytes, SHA-256
  `b9b1f6a1…5181`, `com.anipm.anios.beta`, 2.1 (3), iOS 17.0.
- Stable DMG: 4,215,023 bytes, SHA-256 `64385957…d26e`.
- Both manifests validated with both apps. Stable and beta histories contained
  exactly one build each and did not cross.
- Re-running stable generation preserved the beta entry; re-running beta
  generation preserved the stable version, build, hash and bundle.
- 14 pages built; 599 internal links/assets resolved at that point. After the
  statistics dashboard was added, the site build produced 15 pages and 682
  internal links/assets.

The GitHub Actions execution itself remains untested. The preservation
assertions are workflow steps around the same generator/validator verified
locally.

## Rehearsing on GitHub

1. Push the repository and both workflows (not done here).
2. Enable Pages with GitHub Actions as the source.
3. Publish or keep a stable release with an IPA; this is required for either
   pipeline, because beta deployment carries the stable files forward.
4. Publish a prerelease, or run the pre-release workflow with a tag and `deploy`
   off.
5. Inspect the log for both bundles, both versions, both hashes and the
   preservation assertion.
6. Repeat with the stable workflow and confirm the beta entry survives.

Do not publish a fake production release to test. Use real tags and real IPAs,
or the build-only dispatch path.

## Permissions and limitations

- `contents: read`, `issues: read` and `pull-requests: read` for the stats
  refresh; `pages: write` and `id-token: write` only for deployment.
- No PAT, signing certificate, Apple ID or hosting secret is stored. The stats
  refresh uses the short-lived `GITHUB_TOKEN` and never writes it to disk.
- Both IPAs are unsigned by design; signing happens on the user’s device.
- Actions has not run; Pages is not enabled; the repository is private.
- The workflows assume a macOS runner for `plutil` and Xcode.
- SideStore cannot represent the build number, so two rebuilds of the same
  marketing version are not distinguishable there. AltStore can.
- Physical AltStore/SideStore installations were not tested.
