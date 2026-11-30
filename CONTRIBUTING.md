# Contributing to AniOS

Thanks for helping. AniOS is a native client with a small surface area; changes
that keep it understandable and honest about what it does are the most useful.

## Before you start

- Read [`docs/README.md`](docs/README.md), then the guide for the area you are
  changing.
- For a large feature, open a feature request first so the scope and platform
  impact are clear.
- Security problems must follow [`SECURITY.md`](SECURITY.md), not a public
  issue.
- Do not include Ani.pm credentials, cookies, API keys, signing identities,
  provisioning profiles, or copied catalogue artwork in a commit.

## Development setup

Requirements for the current app:

- macOS with Xcode 16 or newer (the project is tested with Xcode 26).
- Python 3 for `AniOS/tools/generate_xcodeproj.py`.
- Node 20+ only when working on `website/`.
- Android Studio/JDK 17+ only when working on the legacy Android project.
- Xcode tvOS SDK/runtime only when working on the legacy tvOS project.

```bash
git clone https://github.com/codeboy2012/AniOS.git
cd Ani.pm
xcodebuild -list -project AniOS/AniOS.xcodeproj
```

Do not commit generated build output, `node_modules`, IPAs, DMGs, or local
signing files. They are ignored.

## Making changes

### Swift app

- The app source layout under `AniOS/AniOS/` is intentional. Keep models and
  protocol types in `Core/Models`, networking in `Core/Networking`, persistence
  and settings in `Core/Storage` and `Core/Settings`, feature UI in `Features`,
  and shared visual primitives in `DesignSystem`.
- The Xcode project is generated. Add or delete a Swift file, then run:

  ```bash
  python3 AniOS/tools/generate_xcodeproj.py
  ```

  Do not hand-edit `AniOS.xcodeproj/project.pbxproj`.
- Keep platform differences behind the app shell or a focused adapter. Avoid
  scattering `#if os(...)` through unrelated views.
- Prefer typed models and one authoritative service over ad-hoc URL building or
  duplicate state.
- New behavior needs a focused unit test where it can be tested without the
  network. Live tests stay opt-in.

### Website

- `website/src/data/releases.json` is the only release-data source. Do not
  hardcode versions in pages.
- Generate manifests from real IPAs; never edit `website/public/apps*.json` or
  `website/public/downloads/` by hand.
- Run `npm run verify` before opening a pull request.
- Keep components, route names and design tokens consistent with the existing
  site.

### Android and tvOS

These are preserved v1.2 projects. Small compatibility fixes are welcome;
describe the exact build and device/simulator used. Do not present either
project as a current AniOS platform.

## Verification

Run the narrowest checks that cover your change. At minimum:

```bash
# Swift unit tests
xcodebuild test -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/anios-tests CODE_SIGNING_ALLOWED=NO

# macOS Universal 2
xcodebuild build -project AniOS/AniOS.xcodeproj -scheme AniOS \
  -configuration Release -sdk macosx -derivedDataPath /tmp/anios-mac \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO

# Website
cd website && npm run verify

# Documentation and stale paths
python3 scripts/validation/check-docs.py
```

State what you actually ran. A simulator build is not a device test, and a
schema-valid manifest is not proof that a sideloader installed it.

## Pull requests

- Keep a pull request focused on one problem.
- Explain the cause and the user-visible effect; include screenshots for visual
  changes when useful.
- Update documentation when behavior, paths, commands or distribution changes.
- Do not bump release versions or publish artifacts in a normal pull request.
- Do not add a dependency without explaining its purpose, license and runtime
  or build-time role.
- Maintainers may ask for a smaller scope if a change mixes refactoring with
  behavior.
- By contributing, you agree that your original contribution is licensed under
  the repository's MIT License.

## Commit messages

Use a short imperative subject, optionally followed by a body explaining why:

```text
Fix player state after episode change

The embed reports the new episode before the old clock stops; ignore stale
time events until the next ready event.
```

## Licensing

Original code is MIT licensed. Do not submit third-party code, fonts, icons,
screenshots or artwork unless you have the right to redistribute them and the
license and attribution are recorded in
[`docs/licensing/LICENSE-AUDIT.md`](docs/licensing/LICENSE-AUDIT.md). Ani.pm
branding and catalogue artwork are not covered by the repository license.
