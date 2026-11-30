# GitHub statistics

The `/stats/` dashboard and the compact homepage band are generated from a
normalized GitHub snapshot. The browser reads **only** the cached
`website/public/stats.json`; it never calls GitHub and never receives a token.

## Sources and endpoints

Repository: [`codeboy2012/Ani.pm`](https://github.com/codeboy2012/AniOS).

The initial snapshot was retrieved through the authenticated GitHub integration
on 2026-11-26. The repository was **private** at that time, so an unauthenticated
`GET /repos/codeboy2012/Ani.pm` returned HTTP 404 and could not be used as a
fallback. The checked-in JSON is a real snapshot, not sample data.

| Data | Endpoint |
| --- | --- |
| Repository metadata, stars, forks, subscribers, size, default branch | `GET /repos/{owner}/{repo}` |
| Published releases, assets and `download_count` | `GET /repos/{owner}/{repo}/releases?per_page=100` |
| Issues (including PRs that must be filtered out) | `GET /repos/{owner}/{repo}/issues?state=all&per_page=100` |
| Pull requests and merge state | `GET /repos/{owner}/{repo}/pulls?state=all&per_page=100` |
| Contributors | `GET /repos/{owner}/{repo}/contributors?per_page=100` |
| Latest commits | `GET /repos/{owner}/{repo}/commits?sha={default_branch}&per_page=100` |
| Commits in the 90-day window | `GET /repos/{owner}/{repo}/commits?sha={default_branch}&since={iso90}&per_page=100` |

`website/scripts/update-github-stats.mjs` paginates each collection up to a
bounded number of pages. If a cap is reached, the relevant `quality.*Complete`
flag in the JSON becomes `false`; the dashboard then labels those values as
partial instead of presenting lower bounds as exact totals.

## Metric definitions

- **Stars / forks** — GitHub `stargazers_count` and `forks_count`.
- **Watchers** — GitHub `subscribers_count`. This is not `watchers_count` (which
  is the star count) and is not a number of active or unique users.
- **Issues** — GitHub's issues endpoint also returns pull requests. The refresh
  filters every item with a `pull_request` field, then counts open, closed and
  total genuine issues.
- **Pull requests** — open, merged, closed-unmerged and total. A merged PR is
  counted once in `merged`; `closedUnmerged` excludes it. `closed` is the sum of
  merged and closed-unmerged, and `total` is open + closed.
- **Contributors** — repository contributor entries, plus a 90-day activity list
  derived from commit author logins. No contributors are simulated.
- **Commits** — counts are computed from the returned default-branch commits in
  rolling 7-, 30- and 90-day windows. Weekly bars use 12 complete UTC weeks.
- **Latest commit** — the first commit returned for the default branch, with its
  SHA, headline, date and author.
- **Release channel** — GitHub's `prerelease` flag. Drafts are excluded. A
  stable release is `draft=false` and `prerelease=false`; a beta/pre-release is
  `prerelease=true`.
- **Release frequency** — calculated only when at least two published releases
  exist. With a single release the dashboard says the interval is unavailable
  rather than calculating a meaningless average.
- **Repository size** — GitHub `size` in KiB, displayed as KiB or MiB.
- **Health summary** — a plain-language summary of current counts (open work,
  releases, recent commits, visibility). It is not a score or an invented
  health index.

## Download interpretation

GitHub release assets expose a `download_count`. It is a **cumulative number of
download events**, not:

- unique people,
- unique devices,
- verified installations,
- active users, or
- downloads of website-hosted files.

The dashboard separates:

- stable-channel downloads (all assets on non-prerelease releases),
- pre-release downloads,
- AniOS 2.x assets,
- legacy v1.2 assets,
- per-version and per-asset counts,
- iOS, macOS, Android and tvOS platform counters.

Asset classification is by filename:

| Pattern | Product | Platform |
| --- | --- | --- |
| `AniOS-*.ipa` | AniOS | iOS |
| `AniOS-*.dmg` | AniOS | macOS |
| `Ani-*.ipa` | legacy v1.2 | iOS |
| `Ani-*.apk` | legacy v1.2 | Android |
| `AniTV-*.xcarchive.zip` | legacy v1.2 | tvOS |
| Anything else | other | other |

Android, tvOS, legacy iOS and other artifacts are included in the **total GitHub
release downloads** but are labelled separately and are **not** counted as
AniOS IPA downloads.

The website distributes AniOS 2.0 and 2.1 files from `website/public/downloads/`
through the separate release pipeline. Those files do not have GitHub release
counters, so the dashboard shows the AniOS 2.x GitHub figure as
**Unavailable** rather than treating website traffic as a download count.

At the initial 2026-11-26 snapshot:

- 1 published release: `v1.2` (stable), 3 release assets.
- 3 total GitHub asset download events: one legacy iOS IPA, one Android APK and
  one tvOS archive.
- 0 AniOS 2.x GitHub assets.
- 0 stars, 0 forks, 0 watchers, 0 issues, 0 pull requests and 1 contributor.
- 3 commits in the last 7 days, 3 in 30 days and 59 in 90 days.

These values are a historical snapshot. The JSON and dashboard are refreshed;
do not treat this paragraph as a live total.

## Cache and refresh

`website/public/stats.json` is a static, normalized cache. The browser fetches
it only when the dashboard/compact section is reached; the homepage is not
blocked on GitHub.

- Target refresh interval: **30 minutes** (`*/30 * * * *`), plus a refresh before
  each stable or pre-release deployment.
- GitHub's scheduler is best-effort and may run late; the timestamp in the JSON
  is the authority for how fresh the data is.
- A failed refresh leaves the previous successful `stats.json` untouched. The
  deployment scripts use `--cached-ok`, which exits successfully with the old
  cache and a warning when GitHub is unavailable.
- The browser keeps a small `localStorage` fallback of the last successful JSON.
  If a later fetch fails, it shows that copy with an explicit “Browser cache”
  warning. It never invents fallback values.
- No stats-only commit is created. The scheduled workflow builds the site with
  the refreshed JSON and deploys the Pages artifact.

`/stats.json` is a public static file once the site is deployed. It contains
aggregate repository metrics, public commit headlines, release names/asset names
and contributor logins. It does not contain a GitHub token, email addresses,
avatars or private user records.

## Authentication and rate limits

- Local refresh: set `GITHUB_TOKEN` (or `GH_TOKEN`) in the shell environment.
  The token needs only repository **Contents: read**, **Issues: read** and
  **Pull requests: read**. No write permission is required.
- GitHub Actions: `${{ github.token }}` is supplied server-side. The repository
  workflows request `contents: read`, `issues: read`, `pull-requests: read`,
  plus `pages: write`/`id-token: write` only for deployment.
- The token is read from the environment and sent in the server-side
  `Authorization` header. It is never written to JSON, logged, or bundled into
  browser JavaScript.
- The public, unauthenticated GitHub REST limit is 60 requests per hour per IP.
  A GitHub Actions token has a higher per-repository limit (typically 1,000
  requests per hour); a personal access token is typically 5,000 per hour. The
  refresh needs only a handful of requests, but it still checks rate-limit
  responses.
- HTTP 429/5xx responses are retried up to three times with a short backoff.
  HTTP 403 with `x-ratelimit-remaining: 0` fails with the reset time. A 404 for
  this private repository fails with an explanatory message. In every failure
  case the previous cache is preserved.

## Running and testing

```bash
cd website

# Real refresh; requires a token because the repository is private.
GITHUB_TOKEN=... npm run stats

# Keep the checked-in cache if the API is unavailable (release/schedule mode).
GITHUB_TOKEN=... node scripts/update-github-stats.mjs --cached-ok

# Pure normalization, issue/PR filtering, release and download classification.
npm run test:stats

# Full site validation, tests, build and internal-link check.
npm run verify
```

`npm run test:stats` covers issue/PR separation, merged vs closed-unmerged PRs,
stable vs pre-release downloads, AniOS vs legacy vs other assets, platform
counters, commit windows/weekly buckets, contributor derivation and cache shape
validation. The scheduled workflow cannot be exercised end-to-end until GitHub
Pages is live; a stats-only deployment must restore the current IPAs/DMG from
the previously published site because download files are not committed.

## Known limitations

- The repository is private. Public stars, forks and watchers are therefore
  currently zero and do not describe app usage. The dashboard labels this.
- The cache contains current totals and recent items, not a historical issue/PR
  event stream. Issue closure trends and PR merge trends are not charted.
- GitHub's own release page only has the legacy `v1.2`; current AniOS 2.0/2.1
  website downloads are outside GitHub's counters.
- Contributor activity is based on commit author logins in the 90-day window;
  anonymous/unlinked commit authors are not turned into identities.
- A stats-only deployment requires a live site with both current channels so
  the download files can be restored. If no published site exists, the workflow
  refreshes the cache, warns, and does not deploy.
- GitHub Pages is not currently live (`has_pages: false`), so the scheduled
  workflow and the deployed `/stats/` page require the normal site publication
  prerequisites first.
