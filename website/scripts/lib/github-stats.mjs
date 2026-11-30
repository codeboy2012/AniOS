/**
 * Pure normalization helpers for the GitHub statistics cache.
 *
 * These functions deliberately never invent values. Unknown or incomplete
 * collections are marked with `complete: false` instead of being presented as
 * exact totals.
 */

const DAY_MS = 86_400_000;

export function classifyAsset(name = "") {
  const lower = name.toLowerCase();
  if (lower.endsWith(".ipa")) {
    return {
      platform: "ios",
      product: lower.startsWith("anios-") ? "anios" : lower.startsWith("ani-") ? "legacy" : "other",
    };
  }
  if (lower.endsWith(".dmg")) {
    return { platform: "macos", product: "anios" };
  }
  if (lower.endsWith(".apk")) {
    return { platform: "android", product: "legacy" };
  }
  if (lower.endsWith(".zip") && lower.includes("xcarchive")) {
    return { platform: "tvos", product: "legacy" };
  }
  return { platform: "other", product: "other" };
}

export function summarizeIssues(items) {
  const issues = items.filter((item) => !item.pull_request);
  const open = issues.filter((item) => item.state === "open").length;
  const closed = issues.filter((item) => item.state === "closed").length;
  return {
    open,
    closed,
    total: issues.length,
    recent: issues
      .slice()
      .sort((a, b) => new Date(b.updated_at) - new Date(a.updated_at))
      .slice(0, 5)
      .map((issue) => ({
        number: issue.number,
        title: issue.title,
        state: issue.state,
        createdAt: issue.created_at,
        closedAt: issue.closed_at,
        url: issue.html_url,
        author: issue.user?.login ?? null,
      })),
  };
}

export function summarizePullRequests(items) {
  const merged = items.filter((item) => Boolean(item.merged_at)).length;
  const closedUnmerged = items.filter((item) => item.state === "closed" && !item.merged_at).length;
  const open = items.filter((item) => item.state === "open").length;
  const closed = merged + closedUnmerged;
  return {
    open,
    merged,
    closedUnmerged,
    closed,
    total: open + closed,
    recent: items
      .slice()
      .sort((a, b) => new Date(b.updated_at) - new Date(a.updated_at))
      .slice(0, 5)
      .map((pull) => ({
        number: pull.number,
        title: pull.title,
        state: pull.state,
        merged: Boolean(pull.merged_at),
        createdAt: pull.created_at,
        mergedAt: pull.merged_at,
        closedAt: pull.closed_at,
        url: pull.html_url,
        author: pull.user?.login ?? null,
      })),
  };
}

export function summarizeReleases(releases) {
  const published = releases
    .filter((release) => !release.draft)
    .sort((a, b) => new Date(b.published_at ?? b.created_at) - new Date(a.published_at ?? a.created_at));

  const items = published.map((release) => {
    const assets = (release.assets ?? []).map((asset) => {
      const kind = classifyAsset(asset.name);
      return {
        name: asset.name,
        size: asset.size ?? null,
        downloads: Number.isFinite(asset.download_count) ? asset.download_count : null,
        platform: kind.platform,
        product: kind.product,
      };
    });
    const total = assets.reduce((sum, asset) => sum + (asset.downloads ?? 0), 0);
    return {
      tag: release.tag_name,
      name: release.name ?? release.tag_name,
      channel: release.prerelease ? "beta" : "stable",
      prerelease: Boolean(release.prerelease),
      publishedAt: release.published_at ?? release.created_at,
      url: release.html_url,
      totalDownloads: total,
      assets,
    };
  });

  const stable = items.filter((item) => !item.prerelease);
  const beta = items.filter((item) => item.prerelease);
  const totalDownloads = items.reduce((sum, item) => sum + item.totalDownloads, 0);
  const stableDownloads = stable.reduce((sum, item) => sum + item.totalDownloads, 0);
  const prereleaseDownloads = beta.reduce((sum, item) => sum + item.totalDownloads, 0);

  const emptyProduct = () => ({ total: 0, ios: 0, macos: 0, android: 0, tvos: 0, other: 0 });
  const byProduct = { anios: emptyProduct(), legacy: emptyProduct(), other: emptyProduct() };
  const byPlatform = { ios: 0, macos: 0, android: 0, tvos: 0, other: 0 };
  for (const release of items) {
    for (const asset of release.assets) {
      const count = asset.downloads ?? 0;
      byPlatform[asset.platform] += count;
      if (byProduct[asset.product]) {
        byProduct[asset.product].total += count;
        byProduct[asset.product][asset.platform] += count;
      }
    }
  }

  const chronological = items
    .slice()
    .sort((a, b) => new Date(a.publishedAt) - new Date(b.publishedAt));
  let averageDaysBetween = null;
  if (chronological.length >= 2) {
    const span = new Date(chronological.at(-1).publishedAt) - new Date(chronological[0].publishedAt);
    averageDaysBetween = Math.round((span / DAY_MS / (chronological.length - 1)) * 10) / 10;
  }

  const latestStable = stable[0] ?? null;
  const latestPrerelease = beta[0] ?? null;
  return {
    published: items.length,
    latestStable,
    latestPrerelease,
    averageDaysBetween,
    frequencyNote: averageDaysBetween === null
      ? "Fewer than two published releases; an average interval would be misleading."
      : `${chronological.length} published releases; average interval between first and latest publication.`,
    items,
    downloads: {
      total: totalDownloads,
      stable: stableDownloads,
      prerelease: prereleaseDownloads,
      byProduct,
      byPlatform,
      aniosAvailable: byProduct.anios.total > 0 || items.some((item) => item.assets.some((asset) => asset.product === "anios")),
      note: "GitHub release asset download_count values are cumulative download events, not unique users or verified installations. Legacy v1.2 assets are included in the total and labelled separately from AniOS 2.x.",
    },
  };
}

export function countCommits(commits, now, days) {
  const cutoff = new Date(now).getTime() - days * DAY_MS;
  return commits.filter((commit) => new Date(commit.date).getTime() >= cutoff).length;
}

export function startOfUtcWeek(date) {
  const value = new Date(date);
  const day = value.getUTCDay();
  const offset = day === 0 ? 6 : day - 1; // Monday start
  value.setUTCHours(0, 0, 0, 0);
  value.setUTCDate(value.getUTCDate() - offset);
  return value;
}

export function bucketCommits(commits, now, weeks = 12) {
  const currentWeek = startOfUtcWeek(now);
  const buckets = [];
  for (let index = weeks - 1; index >= 0; index -= 1) {
    const start = new Date(currentWeek);
    start.setUTCDate(start.getUTCDate() - index * 7);
    const end = new Date(start);
    end.setUTCDate(end.getUTCDate() + 7);
    buckets.push({
      start: start.toISOString().slice(0, 10),
      label: new Intl.DateTimeFormat("en", {
        month: "short",
        day: "numeric",
        timeZone: "UTC",
      }).format(start),
      count: commits.filter((commit) => {
        const time = new Date(commit.date).getTime();
        return time >= start.getTime() && time < end.getTime();
      }).length,
    });
  }
  return buckets;
}

export function recentContributors(commits, contributors) {
  const counts = new Map();
  for (const commit of commits) {
    const login = commit.author?.login;
    if (!login) continue;
    counts.set(login, (counts.get(login) ?? 0) + 1);
  }
  const known = new Map(contributors.map((contributor) => [contributor.login, contributor.contributions]));
  return {
    total: contributors.length,
    recent: [...counts.entries()]
      .sort((a, b) => b[1] - a[1])
      .slice(0, 6)
      .map(([login, commitsLast90Days]) => ({
        login,
        commitsLast90Days,
        contributions: known.get(login) ?? null,
      })),
  };
}

export function validateStats(data) {
  if (!data || typeof data !== "object") throw new Error("Stats must be an object");
  if (!data.generatedAt || Number.isNaN(Date.parse(data.generatedAt))) {
    throw new Error("Stats generatedAt must be a valid timestamp");
  }
  if (!data.source?.repository || data.source.repository !== "codeboy2012/Ani.pm") {
    throw new Error("Stats source repository is missing or unexpected");
  }
  if (!data.repository?.defaultBranch) throw new Error("Repository default branch is missing");
  for (const key of ["stars", "forks", "watchers", "sizeKb"]) {
    if (!Number.isFinite(data.repository[key]) || data.repository[key] < 0) {
      throw new Error(`Repository ${key} must be a non-negative number`);
    }
  }
  for (const key of ["open", "closed", "total"]) {
    if (!Number.isInteger(data.issues[key]) || data.issues[key] < 0) {
      throw new Error(`Issue ${key} must be a non-negative integer`);
    }
  }
  for (const key of ["open", "merged", "closedUnmerged", "closed", "total"]) {
    if (!Number.isInteger(data.pullRequests[key]) || data.pullRequests[key] < 0) {
      throw new Error(`Pull request ${key} must be a non-negative integer`);
    }
  }
  if (data.pullRequests.closed !== data.pullRequests.merged + data.pullRequests.closedUnmerged) {
    throw new Error("Closed pull requests must equal merged plus closed-unmerged");
  }
  if (data.downloads.total < 0 || data.releases.published < 0) {
    throw new Error("Release and download totals must be non-negative");
  }
  return data;
}
