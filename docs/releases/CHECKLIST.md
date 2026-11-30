# Release checklist

Use this for a stable or pre-release publication. Do not commit generated
artifacts, and do not rewrite or force-push a release tag.

## Before tagging

- [ ] Decide the channel and version. Marketing versions are numeric; beta is
      expressed in the tag (`v2.1-beta.1`) and the bundle, not in the plist
      version.
- [ ] Choose the build number. It must increase for the same channel.
- [ ] Confirm the working tree contains only intended source changes.
- [ ] Run the repository validation:

  ```bash
  python3 scripts/validation/check-docs.py
  ```

- [ ] Run the app tests:

  ```bash
  xcodebuild test -project AniOS/AniOS.xcodeproj -scheme AniOS \
    -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
    -derivedDataPath /tmp/anios-release-tests CODE_SIGNING_ALLOWED=NO
  ```

- [ ] Build the universal macOS app and check `lipo -archs` reports
      `x86_64 arm64`.
- [ ] Build the channel IPA with the intended `VERSION`/`BUILD`:

  ```bash
  VERSION=2.2 BUILD=5 ./AniOS/tools/make_ipa.sh beta
  ```

- [ ] Confirm the script's bundle identifier, display name, version, build,
      minimum OS, size and SHA-256.
- [ ] Build or verify the DMG for a stable release.
- [ ] Run the website:

  ```bash
  cd website
  npm ci
  npm run verify
  ```

- [ ] Confirm both manifests contain both apps, newest-first versions, HTTPS
      URLs and recomputed hashes.
- [ ] Confirm the stable and beta entries are independent and both download
      files exist.
- [ ] Review release notes for accuracy; do not claim unperformed device or
      sideloader testing.
- [ ] Review [LICENSE-AUDIT.md](../licensing/LICENSE-AUDIT.md) if the release
      adds assets, dependencies or third-party code.
- [ ] Confirm the root [LICENSE](../../LICENSE) and any required third-party
      notices are included with the release documentation; the MIT grant does
      not cover Ani.pm content or third-party components.
- [ ] Check that no secret, certificate, provisioning profile or Apple ID
      credential is staged.

## Tag and release

- [ ] Create a signed/annotated tag appropriate to the channel:
      stable `v2.2`, pre-release `v2.2-beta.1`.
- [ ] Publish the GitHub release: **not** a prerelease for stable, **prerelease**
      for beta.
- [ ] Attach exactly one IPA; attach the DMG for stable if it was built.
- [ ] Paste the release notes; mention the unsigned artifact and installation
      requirement.
- [ ] Do not delete or move a tag after publication. If a build is wrong,
      publish a new build number and release; do not rewrite the old artifact.

## Pipeline observation

- [ ] Stable workflow: stable entry updated, beta entry preserved.
- [ ] Pre-release workflow: beta entry updated, stable version/build/hash/bundle
      preserved.
- [ ] Website build and internal link check passed.
- [ ] Pages deployment completed and both download URLs return HTTP 200.
- [ ] Both manifests are reachable and parse.
- [ ] Check the deployed site for console errors, broken assets and correct
      content types.
- [ ] Install from the source through a real sideloader, when hardware is
      available; record what was actually tested.

## If a check fails

- Stop before deploying if the failure is in generation, validation, the
  isolation assertion, the build or the link check. The previous deployment
  keeps serving.
- If the environment cannot run a platform build, report that limitation; do not
  mark it as passed.
- Fix the cause. Do not weaken schema checks, skip link validation or edit
  generated manifests to make a pipeline green.
