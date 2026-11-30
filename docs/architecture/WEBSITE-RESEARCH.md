# Research — sideloading sources, schemes and hosting

Research date: **26 November 2026**. Everything below was checked against the
vendors' own documentation or repositories. Where a claim could not be verified
without a device or an account, it is recorded as unverified rather than assumed.

## 1. Repository and release reality

- Branch `main`, HEAD `bfc865f` at the start of the work; the AniOS 2.0 tree was
  uncommitted (`AniOS/` untracked plus a modified `.gitignore`).
- Remote: `https://github.com/codeboy2012/AniOS.git`. The repository is public.
- GitHub Pages was not enabled, and the repository has no `.github/` directory.
- The only GitHub release was `v1.2`, containing the older iOS IPA
  (`com.anipm.app`, 1.2/7), an Android APK and a tvOS asset. **There was no AniOS
  release and no AniOS IPA.**
- The AniOS project is `com.anipm.anios`, iOS 17.0 / macOS 14.0, and was at
  `MARKETING_VERSION 1.0` / `CURRENT_PROJECT_VERSION 1` in
  `AniOS/tools/generate_xcodeproj.py`.
- The older Android and Apple TV artifacts are separate v1.2 wrappers. They are
  not AniOS and the site labels them as separate projects.
- Existing docs inspected: `AniOS/README.md`, `docs/ARCHITECTURE.md`,
  `docs/PLATFORM.md`, `docs/RESEARCH.md`, `docs/SETTINGS.md`,
  `docs/PERFORMANCE.md`, `docs/AUTHENTICATION.md`, `docs/PRODUCT-AUDIT.md`.
- Branding inspected: the 1024 px app icon and the `AniOS/Branding/` masters. The
  palette in the app is ink `#08090C`, bone `#F5F3EC` and yuzu `#C8FF4D`; the site
  reuses those values as CSS tokens.

Because the repository is private, Pages is disabled and no release exists, the
site was built with a configurable `SITE_ORIGIN` and **not deployed**. The default
planned origin is `https://codeboy2012.github.io/AniOS`, derived from the real
remote. It is not claimed to be live.

## 2. AltStore sources

Sources consulted:

- AltStore documentation, “Make a Source” — <https://faq.altstore.io/developers/make-a-source>
- AltStore source reference — <https://docs.altstore.io/developers/make-a-source>
- AltStore source browser / community validators — <https://altstore.io/>

Verified fields used by this project:

- **Source:** `name`, `identifier`, `subtitle`, `description`, `iconURL`,
  `headerURL`, `website`, `tintColor`, `featuredApps`, `apps`, optional `news`.
- **App:** `name`, `bundleIdentifier`, `developerName`, `subtitle`,
  `localizedDescription`, `iconURL`, `tintColor`, `category`, `screenshots`,
  `versions`. Legacy single-version fields (`version`, `versionDate`,
  `downloadURL`, `size`, `versionDescription`) are retained for older readers.
- **Version:** `version`, `buildVersion`, `date` (ISO 8601), `localizedDescription`,
  `downloadURL`, `size` (bytes), `minOSVersion`.
- `versions` is ordered **newest first**. Screenshots may be URL strings or
  objects with `imageURL`, `width` and `height`; iPad screenshots need explicit
  dimensions, so both screenshots here are objects.

The source is a plain JSON document at a stable HTTPS URL. AltStore fetches it and
compares `versions` entries when the user refreshes sources.

The `apps` array accepts more than one app, and `featuredApps` is a list of
bundle identifiers. This is the supported way to publish two installable apps
from one source. The project uses it for `com.anipm.anios` (stable) and
`com.anipm.anios.beta` (pre-release), each with its own name, icon, description
and version history. AltStore identifies and updates an app by its bundle
identifier, so the two entries cannot overwrite each other.

Deep link: `altstore://source?url=<percent-encoded source URL>`. The AltStore
maintainer confirmed this scheme, and AltStore 2.2 additionally registers
`altstore-classic://source?url=…`. The site offers the primary scheme and the
classic alternative as a fallback.

## 3. SideStore sources

Sources consulted:

- SideStore documentation, “App Sources” — <https://docs.sidestore.io/docs/advanced/app-sources>
- SideStore source types and JSON schema — <https://github.com/SideStore/sidestore-source-types>
- Vendored schema: `scripts/schema/sidestore-source.schema.json`, fetched from
  `https://raw.githubusercontent.com/SideStore/sidestore-source-types/main/schema.json`.

Findings:

- SideStore’s documentation says it is **fully compatible with AltSources** and
  points readers at AltStore’s format.
- Its published JSON schema is narrower and **closed** (`additionalProperties:
  false`). Required source keys are `name`, `identifier`, `apps`. Required app
  keys are `name`, `bundleIdentifier`, `developerName`, `localizedDescription`,
  `iconURL`, `versions`. Required version keys are `version`, `date`,
  `downloadURL`, `size`.
- The SideStore version object has **no `buildVersion` key**. Update detection
  therefore relies on `version`; the build number is not part of that manifest.

Consequence: the project publishes two manifests from the same release data. The
AltStore/LiveContainer manifest carries the full AltSource, including
`buildVersion` and legacy fields. The SideStore manifest is a strict subset with
only the keys its schema permits, so it validates without relying on parser
leniency. Both contain the stable and pre-release apps, each pointing at its own
channel’s versioned IPA, and share the same source identifier.

Deep link: `sidestore://source?url=<percent-encoded source URL>`. This is the
scheme SideStore documents and registers.

**Not tested:** both manifests were validated against the schemas and both IPAs,
but were not added to a running SideStore installation on a physical device.
Schema validity is necessary, not sufficient, for compatibility with every
SideStore version.

## 4. LiveContainer

Sources consulted:

- LiveContainer repository and documentation — <https://github.com/LiveContainer/LiveContainer>
- LiveContainer docs site — <https://livecontainer.github.io/>

Verified mechanisms:

- **IPA import:** the app imports an `.ipa` through its `+` button and the iOS
  share sheet.
- **Source URL:** LiveContainer reads AltStore-style sources. Its documentation
  describes adding a source URL in the Sources tab; it does **not** define a
  separate LiveContainer manifest format. AniOS therefore points LiveContainer at
  `apps.json`, never at an invented format.
- **URL schemes:** `livecontainer://source?url=<encoded>` adds a source, and
  `livecontainer://install?url=<encoded>` hands an IPA URL to the app.
- LiveContainer must itself be installed and signed first (through AltStore or
  SideStore, which are its documented installation routes).
- Without JIT or specific entitlements, not every app is compatible with the
  container. AniOS makes no blanket compatibility claim.

**Not tested:** import and installation were not executed inside LiveContainer on
a device. The documentation supports the mechanisms; that is the limit of what
was verified here.

## 5. Apple distribution requirements

Sources: Apple Developer documentation on code signing, provisioning and
notarisation — <https://developer.apple.com/documentation/security/code-signing>,
<https://developer.apple.com/documentation/security/notarizing_macos_software_before_distribution>.

- iOS installs only code signed with a certificate the device trusts. An unsigned
  IPA cannot be installed directly, including from Safari.
- Sideloaders sign with the user’s Apple ID. A free account yields a 7-day
  certificate, a three-app limit and one device per certificate; a paid developer
  account yields a one-year certificate and a higher limit.
- macOS Gatekeeper requires notarisation for frictionless distribution. Without a
  Developer ID, a downloaded app needs per-app approval. The DMG is ad-hoc signed,
  not notarised, and the site says so.
- There is no App Store or TestFlight listing, so no such link is published.

## 6. GitHub Releases and Actions

Sources: GitHub REST API for releases, Actions workflow syntax, Pages deployment
actions.

- Releases provide immutable versioned assets and a stable tag. The pipeline
  treats the release’s IPA asset as its input rather than rebuilding an
  unverified binary.
- `release: types: [published]` fires only for published, non-draft releases.
  The stable job refuses prereleases; a second workflow accepts only prereleases
  and builds the beta app. Both use the same Pages environment but a shared
  concurrency group, so two deployments cannot race.
- Permissions are scoped: `contents: read`, `pages: write`, `id-token: write` for
  the Pages OIDC deployment. No repository write token is needed.
- The runner is `macos-14` because `plutil` is used to read the binary plist
  inside the IPA. `npm ci`, `unzip`, `shasum`/Node crypto and `gh` are all present.
- GitHub Pages on a private repository requires a plan that supports it, and Pages
  must be enabled with “GitHub Actions” as the source. Neither is currently true,
  so the workflow is prepared, not executed.

## 7. Hosting comparison

| Option | Cost | Fit | Trade-offs |
| --- | --- | --- | --- |
| GitHub Pages | Free for public repos; private repos need a supported plan | The repository already lives on GitHub; a release workflow can deploy with OIDC | No custom response headers, 1 GB site/100 GB monthly soft limits, Pages must be enabled |
| Cloudflare Pages | Free tier | Fast global CDN, preview deployments per branch, custom headers available | Requires a Cloudflare account and a separate deploy token; the current repository is private |
| Netlify / Vercel | Free hobby tiers | Simple static deploys, previews | Another account and vendor; no advantage over the above for a static site |

**Decision:** prepare GitHub Pages deployment because it needs no new vendor
account and the release trigger already lives in GitHub, while documenting
Cloudflare Pages as the alternative if Pages cannot be enabled on the current
plan. The site has no server-side code, so any static host works.

## 8. Decisions taken from the research

1. **Two manifests, two apps, two channels.** AltStore/LiveContainer get the full
   AltSource; SideStore gets a strict, separately validated subset. Each manifest
   contains both the stable and pre-release entries. Sharing one “compatible
   enough” document would hide a real schema difference.
2. **The IPA is the source of truth.** The generator reads the bundle identifier,
   version, build and minimum OS from the built app, then enforces the expected
   bundle for the selected channel. The release tag is only an assertion; a
   mismatch fails the run.
3. **Separate identities are the isolation mechanism.** The beta app uses
   `com.anipm.anios.beta`; the app has no App Groups or shared defaults, so a
   distinct bundle identifier gives it a distinct sandbox, settings and library.
   Each pipeline preserves the other channel’s entry and artifacts.
4. **The source is staged and validated before replacement.** Schema errors,
   a missing IPA, a wrong bundle identifier, a bad URL or a checksum mismatch
   leave the previous manifest untouched.
5. **Absolute URLs come from `SITE_ORIGIN`.** No page hardcodes a domain, so a
   custom domain or preview host only changes an environment variable.
6. **No source for LiveContainer beyond its documented AltStore support.** The
   site uses the verified `livecontainer://` schemes and import instructions.
7. **No store claims.** The site explicitly states that builds are unsigned and
   that no App Store/TestFlight channel exists.
8. **Real screenshots only.** The iPhone and iPad images are simulator captures of
   the 2.0 build; no feature was mocked up for the site.

## 9. What remains unverified

- Installing through AltStore, SideStore or LiveContainer on real hardware.
- Physical coexistence of Stable and Pre-Release under a real signing certificate;
  both were installed and launched side by side on one simulator, with separate
  data containers, but that is not a device/sideloader test.
- The exact minimum AltStore/SideStore versions that accept each manifest.
- Background refresh timing on iOS; this is controlled by iOS and the sideloader.
- LiveContainer compatibility for this specific app.
- GitHub Actions execution and Pages deployment, blocked by the private repository
  and disabled Pages.
- Notarised macOS distribution; there is no Developer ID certificate.

These limitations are repeated in `SIDeloading.md`, `DEPLOYMENT.md`,
`RELEASE-AUTOMATION.md` and the final project report rather than being hidden.
