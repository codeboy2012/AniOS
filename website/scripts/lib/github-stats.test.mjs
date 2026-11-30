import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import {
  bucketCommits,
  classifyAsset,
  countCommits,
  recentContributors,
  summarizeIssues,
  summarizePullRequests,
  summarizeReleases,
  validateStats,
} from "./github-stats.mjs";

test("classifies AniOS and legacy release assets without conflating them", () => {
  assert.deepEqual(classifyAsset("AniOS-2.0-unsigned.ipa"), { platform: "ios", product: "anios" });
  assert.deepEqual(classifyAsset("AniOS-2.0.dmg"), { platform: "macos", product: "anios" });
  assert.deepEqual(classifyAsset("Ani-1.2-ios-unsigned.ipa"), { platform: "ios", product: "legacy" });
  assert.deepEqual(classifyAsset("Ani-1.2-android-release-unsigned.apk"), {
    platform: "android",
    product: "legacy",
  });
  assert.deepEqual(classifyAsset("AniTV-1.2-tvos-unsigned.xcarchive.zip"), {
    platform: "tvos",
    product: "legacy",
  });
  assert.deepEqual(classifyAsset("notes.txt"), { platform: "other", product: "other" });
});

test("issues exclude pull requests and count only genuine issues", () => {
  const issues = summarizeIssues([
    { number: 1, title: "Issue", state: "open", updated_at: "2026-01-02T00:00:00Z" },
    { number: 2, title: "Closed", state: "closed", updated_at: "2026-01-01T00:00:00Z" },
    { number: 3, title: "PR", state: "open", pull_request: {}, updated_at: "2026-01-03T00:00:00Z" },
  ]);
  assert.equal(issues.open, 1);
  assert.equal(issues.closed, 1);
  assert.equal(issues.total, 2);
  assert.deepEqual(issues.recent.map((issue) => issue.number), [1, 2]);
});

test("pull requests distinguish open, merged and closed-unmerged", () => {
  const pulls = summarizePullRequests([
    { number: 1, title: "Open", state: "open", merged_at: null, updated_at: "2026-01-03T00:00:00Z" },
    { number: 2, title: "Merged", state: "closed", merged_at: "2026-01-02T00:00:00Z", updated_at: "2026-01-02T00:00:00Z" },
    { number: 3, title: "Declined", state: "closed", merged_at: null, updated_at: "2026-01-01T00:00:00Z" },
  ]);
  assert.equal(pulls.open, 1);
  assert.equal(pulls.merged, 1);
  assert.equal(pulls.closedUnmerged, 1);
  assert.equal(pulls.closed, 2);
  assert.equal(pulls.total, 3);
});

test("releases separate channels, products and platform downloads", () => {
  const summary = summarizeReleases([
    {
      tag_name: "v2.1",
      name: "Beta",
      prerelease: true,
      draft: false,
      published_at: "2026-02-01T00:00:00Z",
      assets: [{ name: "AniOS-2.1-unsigned.ipa", download_count: 3, size: 10 }],
    },
    {
      tag_name: "v2.0",
      name: "Stable",
      prerelease: false,
      draft: false,
      published_at: "2026-01-01T00:00:00Z",
      assets: [
        { name: "AniOS-2.0-unsigned.ipa", download_count: 5, size: 10 },
        { name: "AniOS-2.0.dmg", download_count: 2, size: 10 },
      ],
    },
    {
      tag_name: "v1.2",
      name: "Legacy",
      prerelease: false,
      draft: false,
      published_at: "2025-12-01T00:00:00Z",
      assets: [
        { name: "Ani-1.2-ios-unsigned.ipa", download_count: 1, size: 10 },
        { name: "Ani-1.2-android-release-unsigned.apk", download_count: 4, size: 10 },
        { name: "AniTV-1.2-tvos-unsigned.xcarchive.zip", download_count: 2, size: 10 },
      ],
    },
    {
      tag_name: "draft",
      name: "Draft",
      prerelease: false,
      draft: true,
      published_at: "2026-03-01T00:00:00Z",
      assets: [{ name: "AniOS-3.0.ipa", download_count: 100, size: 10 }],
    },
  ]);

  assert.equal(summary.published, 3);
  assert.equal(summary.latestStable.tag, "v2.0");
  assert.equal(summary.latestPrerelease.tag, "v2.1");
  assert.equal(summary.downloads.total, 17);
  assert.equal(summary.downloads.stable, 14);
  assert.equal(summary.downloads.prerelease, 3);
  assert.equal(summary.downloads.byProduct.anios.total, 10);
  assert.equal(summary.downloads.byProduct.legacy.total, 7);
  assert.equal(summary.downloads.byPlatform.ios, 9);
  assert.equal(summary.downloads.byPlatform.macos, 2);
  assert.equal(summary.downloads.byPlatform.android, 4);
  assert.equal(summary.downloads.byPlatform.tvos, 2);
  assert.equal(summary.averageDaysBetween, 31);
});

test("commit counts and weekly buckets use the supplied window", () => {
  const now = new Date("2026-11-26T20:00:00Z");
  const commits = [
    { date: "2026-11-26T02:53:51Z" },
    { date: "2026-11-25T02:53:51Z" },
    { date: "2026-10-07T02:53:51Z" },
    { date: "2026-10-09T02:53:51Z" },
  ];
  assert.equal(countCommits(commits, now, 7), 2);
  assert.equal(countCommits(commits, now, 30), 2);
  assert.equal(countCommits(commits, now, 90), 4);
  const weeks = bucketCommits(commits, now, 12);
  assert.equal(weeks.length, 12);
  assert.equal(weeks.at(-1).count, 2);
  assert.equal(weeks.find((week) => week.start === "2026-10-05").count, 2);
});

test("recent contributor activity is based on commits, not invented contributors", () => {
  const activity = recentContributors(
    [
      { author: { login: "a" } },
      { author: { login: "a" } },
      { author: { login: "b" } },
      { author: { login: null } },
    ],
    [
      { login: "a", contributions: 20 },
      { login: "b", contributions: 5 },
    ],
  );
  assert.equal(activity.total, 2);
  assert.equal(activity.recent[0].login, "a");
  assert.equal(activity.recent[0].commitsLast90Days, 2);
  assert.equal(activity.recent[1].login, "b");
});

test("checked-in cache validates and rejects inconsistent totals", () => {
  const cache = JSON.parse(
    fs.readFileSync(new URL("../../public/stats.json", import.meta.url), "utf8"),
  );
  assert.doesNotThrow(() => validateStats(cache));
  assert.throws(
    () => validateStats({ ...cache, pullRequests: { ...cache.pullRequests, closed: 2 } }),
    /Closed pull requests must equal/,
  );
});
