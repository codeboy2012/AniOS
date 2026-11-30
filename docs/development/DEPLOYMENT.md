# Deployment

## Current status

**The website is built and ready to deploy, but it is not live.** No public URL
is claimed anywhere on the site.

| Item | Status |
| --- | --- |
| Production build | Passes locally (`npm run build`, 15 pages) |
| Source manifests | Generated and validated locally, two apps each |
| Stable workflow | `.github/workflows/anios-website.yml`; not executed |
| Pre-release workflow | `.github/workflows/anios-prerelease.yml`; not executed |
| Statistics workflow | `.github/workflows/anios-stats.yml`; scheduled refresh, not executed |
| GitHub Pages | **Not enabled** on the repository |
| DNS / custom domain | None configured |
| Hosting credentials | None available in this environment |

The repository is private. GitHub Pages can serve a private repository only on
plans that include that feature, and Pages must be enabled with **GitHub Actions**
as the source. Neither condition is currently configured, so the deployment was
prepared rather than attempted.

## Canonical origin

Every absolute URL in the manifests and metadata is derived from `SITE_ORIGIN`:

```bash
SITE_ORIGIN=https://example.com npm run build
```

The default, used when the variable is absent, is:

```
https://codeboy2012.github.io/AniOS
```

It is a planned address derived from the real remote, not a verified live site.
It also has no trailing slash.

`SITE_ORIGIN` may include a base path, which is exactly what a GitHub Pages
project site needs (`https://<owner>.github.io/<repo>`). At build time the
configuration prefixes every root-relative `href`/`src` in the generated HTML
and every sitemap entry with that path. Canonical and Open Graph URLs are built
the same way, so they never lose the `/Ani.pm` segment. A root-domain origin
(`https://example.com`) disables the prefixing step.

`astro.config.mjs` uses the same value for `site`, canonical links, the sitemap
and Open Graph URLs. The generator uses it for `downloadURL`, `iconURL`,
screenshot URLs and `sourceURL`. Changing the domain therefore requires no code
edits beyond rebuilding and regenerating the manifests.

Both modes were built and link-checked locally, and the default output was served
under a real `/Ani.pm/` path to confirm pages, CSS, screenshots, manifests and
the IPA resolve there.

## GitHub Pages (prepared)

1. Make the repository public, or confirm the current plan supports Pages for
   private repositories.
2. Repository **Settings → Pages → Build and deployment → Source: GitHub Actions**.
3. Publish a stable release tagged `vX.Y` with an IPA asset named like
   `AniOS-X.Y-unsigned.ipa`. The stable workflow downloads that asset plus the
   current beta IPA, regenerates the two-app manifests, validates both channels,
   builds and deploys.
4. Publish a prerelease for the beta channel, or run **Actions → AniOS
   pre-release → Run workflow**. It builds `Release-Beta`, downloads the stable
   IPA/DMG, and deploys only if both entries validate.
5. Alternatively run either workflow with “Deploy” off for a build-only test.
6. For a custom domain, set a repository variable `SITE_ORIGIN` to the full HTTPS
   origin and configure the domain in Pages. Do not set a trailing slash.
7. Once the site is live, the scheduled `anios-stats.yml` workflow refreshes the
   cached dashboard every 30 minutes. It restores the current IPAs and DMG from
   the published site, validates both channels, and deploys without a commit.
   If no site is reachable, it refreshes the cache, warns, and skips deployment.

The workflow’s default origin is:

```
https://<owner>.github.io/<repository>
```

Permissions are limited to `contents: read`, `issues: read` and
`pull-requests: read` for the data refresh, plus `pages: write` and
`id-token: write` for the deployment job. No long-lived token is stored; the
statistics cache uses the short-lived `GITHUB_TOKEN`.

### Private-repository caveat

If Pages is unavailable, the workflow can still run its build and validation
steps (the deploy step is conditioned on a release or the `deploy` input). The
uploaded Pages artifact is not a public site; use one of the alternatives below.

## Cloudflare Pages (alternative, not configured)

1. Create a Cloudflare Pages project connected to this repository.
2. Build command: `npm run build`
3. Build output directory: `dist`
4. Root directory: `website`
5. Environment variable: `SITE_ORIGIN=https://<project>.pages.dev` (or the custom
   domain). Set `NODE_VERSION=22`.
6. For production releases, regenerate the manifests first. Cloudflare does not
   run the release workflow, so either run the GitHub workflow and deploy its
   artifact, or run `scripts/generate-source.mjs` inside the build with the IPA
   available.

Cloudflare supports custom headers and branch previews; GitHub Pages does not
offer custom response headers. The site needs none for correctness, but
`Content-Type: application/octet-stream` for `.ipa`/`.dmg` can be set there if a
host mislabels them.

Other static hosts (Netlify, Vercel, S3 + CDN) work the same way: build with
`SITE_ORIGIN` set, publish `dist/`, keep the directory structure so `/apps.json`
and `/downloads/...` remain stable.

## What must be published together

A deployment is only coherent when these come from the same build:

- `dist/apps.json` — both app entries
- `dist/apps-sidestore.json` — both app entries
- `dist/downloads/AniOS-<stable-version>-unsigned.ipa`
- `dist/downloads/AniOS-<beta-version>-beta-unsigned.ipa`
- `dist/downloads/Ani-<version>.dmg` (when present)
- `dist/icon-1024.png`, `dist/icon-beta-1024.png`, `dist/screenshots/*`, `dist/og.png`
- `dist/index.html`, `/download/`, `/docs/channels/` and the rest of the static pages

A Pages deployment replaces the previous file set, so each pipeline downloads
the other channel’s current IPA/DMG before generating. Deploying HTML without an
IPA, or a manifest pointing at an artifact that was not uploaded, is a broken
release. The workflow uploads one Pages artifact containing all of it, after
validation.

## Post-deployment checks

Once a real deployment exists, verify in order:

```bash
curl -I https://<origin>/apps.json                 # 200, application/json
curl -s https://<origin>/apps.json | jq '.apps[] | {name, bundleIdentifier}'
# AniOS                  com.anipm.anios
# AniOS Pre-Release      com.anipm.anios.beta
curl -I https://<origin>/downloads/AniOS-2.2-unsigned.ipa       # stable
curl -I https://<origin>/downloads/AniOS-2.1-beta-unsigned.ipa  # beta
shasum -a 256 AniOS-2.2-unsigned.ipa AniOS-2.1-beta-unsigned.ipa
```

Both hashes must match their channel cards and the manifests. Then add the
source in AltStore, SideStore and LiveContainer on real devices and install both
apps. HTTP 200 is not proof that a sideloader accepts a source; that requires
the app.

## Rollback

The previous website build is a Git commit; redeploy it with
`workflow_dispatch` on that tag. The manifests are generated from the release
they describe, and versioned IPA/DMG files are never overwritten, so rolling the
site back does not delete a published app version. A bad source can also be
replaced manually with the last validated files from Git history. Rolling back a
site deployment does not change either channel’s GitHub release history.

## Not done

- No Pages environment was created.
- No DNS record was changed.
- No deployment credentials were used.
- No live URL was verified, because none exists yet.
