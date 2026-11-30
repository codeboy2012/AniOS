#!/usr/bin/env node
/**
 * Fetch and normalize real GitHub repository statistics.
 *
 * Usage:
 *   GITHUB_TOKEN=... node scripts/update-github-stats.mjs
 *   GITHUB_TOKEN=... node scripts/update-github-stats.mjs --cached-ok
 *
 * The token is read only from the server environment. It is never written to
 * stats.json, logged, or shipped to the browser. GitHub Actions supplies its
 * short-lived repository token automatically.
 *
 * `--cached-ok` keeps the previous successful stats.json and exits 0 when the
 * API cannot be reached. Release and scheduled deployments use that mode so a
 * temporary GitHub outage does not take the dashboard down.
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  bucketCommits,
  recentContributors,
  summarizeIssues,
  summarizePullRequests,
  summarizeReleases,
  validateStats,
} from "./lib/github-stats.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, "..");
const OUTPUT = path.join(ROOT, "public", "stats.json");
const OWNER = "codeboy2012";
const REPO = "Ani.pm";
const API = "https://api.github.com";
const TOKEN = process.env.GITHUB_TOKEN || process.env.GH_TOKEN || "";
const ALLOW_CACHED = process.argv.includes("--cached-ok");
const DAY_MS = 86_400_000;

class GitHubStatsError extends Error {
  constructor(message, status = 0, details = "") {
    super(message);
    this.status = status;
    this.details = details;
  }
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function request(endpoint, params = {}) {
  const url = new URL(`${API}${endpoint}`);
  for (const [key, value] of Object.entries(params)) {
    if (value !== undefined && value !== null && value !== "") {
      url.searchParams.set(key, String(value));
    }
  }

  const headers = {
    Accept: "application/vnd.github+json",
    "X-GitHub-Api-Version": "2022-11-28",
    "User-Agent": "AniOS-stats-refresh",
  };
  if (TOKEN) headers.Authorization = `Bearer ${TOKEN}`;

  for (let attempt = 0; attempt < 3; attempt += 1) {
    let response;
    try {
      response = await fetch(url, { headers });
    } catch (error) {
      if (attempt === 2) throw new GitHubStatsError(`Network error: ${error.message}`);
      await sleep(500 * 2 ** attempt);
      continue;
    }

    if (response.status === 429 || response.status >= 500) {
      if (attempt < 2) {
        const retryAfter = Number(response.headers.get("retry-after") || 0);
        await sleep(Math.min(retryAfter ? retryAfter * 1000 : 800 * 2 ** attempt, 5000));
        continue;
      }
    }

    if (response.status === 401) {
      throw new GitHubStatsError("GitHub rejected the token (401).", 401);
    }
    if (response.status === 403) {
      const remaining = response.headers.get("x-ratelimit-remaining");
      const reset = response.headers.get("x-ratelimit-reset");
      if (remaining === "0") {
        const resetAt = reset ? new Date(Number(reset) * 1000).toISOString() : "unknown";
        throw new GitHubStatsError(`GitHub API rate limit exhausted; resets at ${resetAt}.`, 403);
      }
      throw new GitHubStatsError("GitHub refused this API request (403). Check token permissions.", 403);
    }
    if (response.status === 404) {
      throw new GitHubStatsError(
        "GitHub returned 404. The repository is private or the token lacks access. " +
          "Set GITHUB_TOKEN (contents, issues and pull-requests read) or run this in GitHub Actions.",
        404,
      );
    }
    if (!response.ok) {
      throw new GitHubStatsError(`GitHub API returned ${response.status} for ${url.pathname}.`, response.status);
    }
    return response.json();
  }
  throw new GitHubStatsError("GitHub API request failed after retries.");
}

async function paginate(endpoint, params, { maxPages = 10 } = {}) {
  const items = [];
  for (let page = 1; page <= maxPages; page += 1) {
    const batch = await request(endpoint, { ...params, per_page: 100, page });
    if (!Array.isArray(batch)) throw new GitHubStatsError(`Expected an array from ${endpoint}.`);
    items.push(...batch);
    if (batch.length < 100) return { items, complete: true };
  }
  return { items, complete: false };
}

function normalizeCommit(raw) {
  const commit = raw.commit ?? {};
  const message = (commit.message ?? "").split("\n")[0];
  return {
    sha: raw.sha,
    shortSha: raw.sha.slice(0, 7),
    message,
    date: commit.author?.date ?? commit.committer?.date ?? null,
    url: raw.html_url,
    author: {
      login: raw.author?.login ?? null,
      name: commit.author?.name ?? null,
    },
  };
}

function countForDays(commits, now, days) {
  const cutoff = new Date(now).getTime() - days * DAY_MS;
  return commits.filter((commit) => commit.date && new Date(commit.date).getTime() >= cutoff).length;
}

async function fetchStats() {
  const now = new Date();
  const since90 = new Date(now.getTime() - 90 * DAY_MS).toISOString();

  // Read the repository first so commit requests follow its actual default
  // branch rather than assuming "main".
  const repo = await request(`/repos/${OWNER}/${REPO}`);
  const branch = repo.default_branch;
  if (!branch) throw new GitHubStatsError("GitHub did not return a default branch.");

  const [releasesPage, issuesPage, pullsPage, contributorsPage, recentCommitsRaw, windowCommitsPage] =
    await Promise.all([
      paginate(`/repos/${OWNER}/${REPO}/releases`, {}, { maxPages: 5 }),
      paginate(`/repos/${OWNER}/${REPO}/issues`, { state: "all", sort: "created", direction: "desc" }),
      paginate(`/repos/${OWNER}/${REPO}/pulls`, { state: "all", sort: "created", direction: "desc" }),
      paginate(`/repos/${OWNER}/${REPO}/contributors`, {}, { maxPages: 5 }),
      request(`/repos/${OWNER}/${REPO}/commits`, { sha: branch, per_page: 8 }),
      paginate(`/repos/${OWNER}/${REPO}/commits`, { sha: branch, since: since90 }),
    ]);

  const recentCommits = recentCommitsRaw.map(normalizeCommit);
  const windowCommits = windowCommitsPage.items.map(normalizeCommit);
  const issues = summarizeIssues(issuesPage.items);
  const pullRequests = summarizePullRequests(pullsPage.items);
  const contributors = recentContributors(windowCommits, contributorsPage.items);
  const releaseSummary = summarizeReleases(releasesPage.items);
  const latestCommit = recentCommits[0] ?? null;

  const data = {
    schemaVersion: 1,
    generatedAt: now.toISOString(),
    source: {
      repository: `${OWNER}/${REPO}`,
      url: `https://github.com/${OWNER}/${REPO}`,
      api: "GitHub REST API v2022-11-28",
      visibility: repo.visibility,
      authenticated: Boolean(TOKEN),
    },
    cache: {
      ttlMinutes: 30,
      refresh: "GitHub Actions scheduled deployment; no per-visitor GitHub API calls",
      note: "The site reads this normalized JSON. If a refresh fails, the previous successful file is retained.",
    },
    repository: {
      fullName: repo.full_name,
      defaultBranch: repo.default_branch,
      private: Boolean(repo.private),
      visibility: repo.visibility,
      stars: repo.stargazers_count ?? 0,
      forks: repo.forks_count ?? 0,
      watchers: repo.subscribers_count ?? 0,
      sizeKb: repo.size ?? 0,
      createdAt: repo.created_at,
      pushedAt: repo.pushed_at,
      updatedAt: repo.updated_at,
      license: repo.license?.spdx_id ?? null,
      url: repo.html_url,
      watchersNote: "Watchers are repository subscribers, not active or unique users.",
    },
    issues: { ...issues, complete: issuesPage.complete },
    pullRequests: { ...pullRequests, complete: pullsPage.complete },
    contributors: { ...contributors, complete: contributorsPage.complete },
    commits: {
      latest: latestCommit,
      recent: recentCommits.slice(0, 8),
      last7Days: countForDays(windowCommits, now, 7),
      last30Days: countForDays(windowCommits, now, 30),
      last90Days: countForDays(windowCommits, now, 90),
      weeks: bucketCommits(windowCommits, now, 12),
      windowStart: since90,
      complete: windowCommitsPage.complete,
    },
    releases: {
      ...releaseSummary,
      complete: releasesPage.complete,
    },
    downloads: {
      ...releaseSummary.downloads,
      aniosTotal: releaseSummary.downloads.byProduct.anios.total,
      legacyTotal: releaseSummary.downloads.byProduct.legacy.total,
      otherTotal: releaseSummary.downloads.byProduct.other.total,
    },
    quality: {
      issuesComplete: issuesPage.complete,
      pullRequestsComplete: pullsPage.complete,
      contributorsComplete: contributorsPage.complete,
      commitsComplete: windowCommitsPage.complete,
      releasesComplete: releasesPage.complete,
    },
  };

  return validateStats(data);
}

function readCached() {
  if (!fs.existsSync(OUTPUT)) return null;
  try {
    return validateStats(JSON.parse(fs.readFileSync(OUTPUT, "utf8")));
  } catch {
    return null;
  }
}

function writeAtomically(data) {
  fs.mkdirSync(path.dirname(OUTPUT), { recursive: true });
  const temporary = `${OUTPUT}.tmp`;
  fs.writeFileSync(temporary, `${JSON.stringify(data, null, 2)}\n`, "utf8");
  validateStats(JSON.parse(fs.readFileSync(temporary, "utf8")));
  fs.renameSync(temporary, OUTPUT);
}

async function main() {
  try {
    const data = await fetchStats();
    writeAtomically(data);
    const downloads = data.downloads.total;
    console.log(
      `✓ GitHub stats written: ${data.repository.stars} stars, ${data.repository.forks} forks, ` +
        `${data.contributors.total} contributors, ${data.releases.published} releases, ` +
        `${downloads} release-asset downloads, generated ${data.generatedAt}`,
    );
  } catch (error) {
    const cached = readCached();
    if (ALLOW_CACHED && cached) {
      console.warn(`! GitHub stats refresh failed: ${error.message}`);
      console.warn(`! Keeping the previous cache from ${cached.generatedAt}; the dashboard will label it as cached.`);
      return;
    }
    console.error(`✗ GitHub stats refresh failed: ${error.message}`);
    if (error.details) console.error(error.details);
    process.exitCode = 1;
  }
}

main();
